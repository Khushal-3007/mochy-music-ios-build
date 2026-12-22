import AVFoundation
import AudioToolbox
import MediaPlayer
import UIKit

/// Playback time changes independently of track, queue and transport state.
@MainActor
final class PlaybackClock: ObservableObject {
    @Published fileprivate(set) var position: Double = 0
}

@MainActor
final class Player: ObservableObject {
    enum RepeatMode: String, CaseIterable { case off, all, one }

    struct QueueOccurrence: Identifiable {
        let id: UUID
        let index: Int
        let track: Track
    }

    @Published private(set) var queue: [Track] = []
    private var queueOccurrenceIDs: [UUID] = []
    @Published private(set) var index: Int?
    let playbackClock = PlaybackClock()
    private(set) var position: Double {
        get { playbackClock.position }
        set {
            if playbackClock.position != newValue { playbackClock.position = newValue }
        }
    }
    @Published private(set) var duration: Double = 0
    @Published private(set) var recordingID: String?
    @Published private(set) var streamCodec: String?
    @Published private(set) var playing = false
    @Published private(set) var interrupted = false
    @Published private(set) var loading = false
    @Published private(set) var sleepTimer = SleepTimerState()
    @Published var error: String?
    @Published var autoplay = true {
        didSet { UserDefaults.standard.set(autoplay, forKey: "autoplay"); updateRemoteCommandAvailability() }
    }
    @Published var shuffle = false {
        didSet { UserDefaults.standard.set(shuffle, forKey: "shuffle"); updateRemoteCommandAvailability() }
    }
    @Published var repeatMode = RepeatMode.off {
        didSet { UserDefaults.standard.set(repeatMode.rawValue, forKey: "repeatMode"); updateRemoteCommandAvailability() }
    }
    static let supportedSpeeds: [Float] = [0.75, 1, 1.25, 1.5, 2]
    @Published var speed: Float = 1 {
        didSet {
            if !Self.supportedSpeeds.contains(speed) { speed = 1 }
            UserDefaults.standard.set(speed, forKey: "playbackSpeed")
            if playing && wantsPlay && !interrupted && engine.currentItem != nil { engine.rate = speed }
            updateNowPlaying()
        }
    }

    var track: Track? { index.flatMap { queue.indices.contains($0) ? queue[$0] : nil } }
    var queueOccurrences: [QueueOccurrence] {
        zip(queue.indices, zip(queueOccurrenceIDs, queue)).map { offset, entry in
            QueueOccurrence(id: entry.0, index: offset, track: entry.1)
        }
    }
    var currentOccurrenceID: UUID? { index.flatMap { queueOccurrenceIDs.indices.contains($0) ? queueOccurrenceIDs[$0] : nil } }
    var waitingForPlayback: Bool { wantsPlay && !playing && !interrupted }
    var transportStatus: String {
        if interrupted && wantsPlay { return "Playback interrupted" }
        if waitingForPlayback { return loading ? "Preparing audio" : "Waiting for audio" }
        return playing ? "Playing" : "Paused"
    }
    let engine = AVPlayer()
    private let library: Library
    private var request: Task<Void, Never>?
    private var startupWatch: Task<Void, Never>?
    private var radioTask: Task<Void, Never>?
    private var stationSeed: Track?
    private var stationFromLink = false
    private var stationCursor: RadioCursor?
    private var advanceAfterRadio = false
    private var failedSources: Set<URL> = []
    private var currentSource: URL?
    private var automaticStart = false
    private var radioFailures = 0
    private var artworkTask: Task<Void, Never>?
    private var sleepTask: Task<Void, Never>?
    private var artwork: UIImage?
    private var generation = UUID()
    private var status: NSKeyValueObservation?
    private var itemDuration: NSKeyValueObservation?
    private var timeControl: NSKeyValueObservation?
    private var timeObserver: Any?
    private var playbackEnd: Double?
    private var handledEnd = false
    private var pendingSeek: UUID?
    private var notices: [NSObjectProtocol] = []
    @Published private(set) var wantsPlay = false
    private var currentPlayID: UUID?
    private var currentPlaySeconds = 0.0
    private var lastCheckpoint = 0.0
    private var uncommittedListeningTime = 0.0
    private var shuffledBack: [Int] = []

    init(library: Library) {
        self.library = library
        autoplay = UserDefaults.standard.object(forKey: "autoplay") as? Bool ?? true
        shuffle = UserDefaults.standard.bool(forKey: "shuffle")
        repeatMode = UserDefaults.standard.string(forKey: "repeatMode").flatMap(RepeatMode.init(rawValue:)) ?? .off
        let savedSpeed = UserDefaults.standard.float(forKey: "playbackSpeed")
        speed = Self.supportedSpeeds.contains(savedSpeed) ? savedSpeed : 1
        restoreStoredQueue()
        engine.allowsExternalPlayback = true
        engine.actionAtItemEnd = .pause
        timeControl = engine.observe(\.timeControlStatus, options: [.new]) { [weak self] _, _ in
            Task { @MainActor in
                guard let self else { return }
                self.playing = self.engine.timeControlStatus == .playing
                if self.playing {
                    self.loading = false
                    if self.wantsPlay && !self.interrupted && self.engine.rate != self.speed { self.engine.rate = self.speed }
                }
                self.updateNowPlaying()
            }
        }
        timeObserver = engine.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.066, preferredTimescale: 600), queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.clock(self.engine.currentTime())
            }
        }
        observeNotices()
        installRemoteCommands()
        updateNowPlaying()
    }

    func start(_ track: Track, in tracks: [Track] = []) {
        stationSeed = nil
        stationFromLink = false
        stationCursor = nil
        radioFailures = 0
        queue = tracks.isEmpty ? [track] : tracks
        if let first = queue.firstIndex(where: { $0.id == track.id }) { index = first }
        else { queue.insert(track, at: 0); index = 0 }
        queueOccurrenceIDs = queue.map { _ in UUID() }
        shuffledBack = []
        loadCurrent()
    }

    func startRadio(_ track: Track, fromLink: Bool = false) {
        start(track)
        stationSeed = track
        stationFromLink = fromLink
        checkpoint()
        requestRadio(advance: false)
    }

    func append(_ track: Track, next: Bool = false) {
        let insertion = next ? index.map { $0 + 1 } ?? queue.count : queue.count
        queueOccurrenceIDs.insert(UUID(), at: insertion)
        queue.insert(track, at: insertion)
        shuffledBack = shuffledBack.map { $0 >= insertion ? $0 + 1 : $0 }
        if index == nil { index = 0; position = 0 }
        checkpoint()
    }

    private func rearrangeQueue(_ ordered: [Int]) {
        let oldIDs = queueOccurrenceIDs
        let oldTracks = queue
        let newOffsets = Dictionary(uniqueKeysWithValues: ordered.enumerated().map { ($0.element, $0.offset) })
        shuffledBack = shuffledBack.compactMap { newOffsets[$0] }
        queueOccurrenceIDs = ordered.map { oldIDs[$0] }
        queue = ordered.map { oldTracks[$0] }
        index = index.flatMap { newOffsets[$0] }
    }

    func move(at offsets: IndexSet, to destination: Int) {
        let source = offsets.filter { queue.indices.contains($0) }.sorted()
        guard !source.isEmpty, (0...queue.count).contains(destination) else { return }
        var ordered = queue.indices.filter { !source.contains($0) }
        let insertion = destination - source.filter { $0 < destination }.count
        guard (0...ordered.count).contains(insertion) else { return }
        ordered.insert(contentsOf: source, at: insertion)
        rearrangeQueue(ordered)
        checkpoint()
    }

    func remove(at offsets: IndexSet) {
        let valid = offsets.filter { queue.indices.contains($0) }
        guard !valid.isEmpty else { return }
        let selected = index
        let removedCurrent = selected.map { valid.contains($0) } ?? false
        let shouldPlay = wantsPlay
        let ordered = queue.indices.filter { !valid.contains($0) }
        rearrangeQueue(ordered)
        if queue.isEmpty {
            index = nil
            loadCurrent(autoPlay: false)
        } else if removedCurrent, let selected {
            let successor = ordered.firstIndex(where: { $0 > selected }) ?? queue.count - 1
            index = successor
            loadCurrent(autoPlay: shouldPlay)
        } else {
            checkpoint()
        }
    }

    func select(occurrenceID: UUID) {
        guard let index = queueOccurrenceIDs.firstIndex(of: occurrenceID) else { return }
        select(index)
    }

    func remove(occurrenceID: UUID) {
        guard let index = queueOccurrenceIDs.firstIndex(of: occurrenceID) else { return }
        remove(at: IndexSet(integer: index))
    }

    func select(_ index: Int) {
        guard queue.indices.contains(index) else { return }
        if self.index == index { if !wantsPlay { resume() }; return }
        recordSkipIfNeeded()
        self.index = index
        shuffledBack = []
        loadCurrent()
    }

    func next(automatic: Bool = false) {
        guard let index else { return }
        if !automatic { recordSkipIfNeeded() }
        if automatic && repeatMode == .one { seek(0); resume(); return }
        if shuffle && queue.count > 1 {
            let pool = queue.indices.filter { $0 != index && !shuffledBack.contains($0) }
            if let next = pool.randomElement() {
                shuffledBack.append(index)
                self.index = next
                loadCurrent(automatic: automatic)
                return
            }
            if repeatMode == .all {
                shuffledBack = [index]
                self.index = queue.indices.filter { $0 != index }.randomElement()
                loadCurrent(automatic: automatic)
            } else if !requestRadio(advance: true), automatic { finishQueue() }
            return
        }
        if queue.indices.contains(index + 1) { self.index = index + 1; loadCurrent(automatic: automatic) }
        else if repeatMode == .all { self.index = 0; loadCurrent(automatic: automatic) }
        else if !requestRadio(advance: true), automatic { finishQueue() }
    }

    @discardableResult
    private func requestRadio(advance: Bool) -> Bool {
        guard (!advance || autoplay), let seed = track, seed.source != .local else { return false }
        if radioTask != nil {
            if advance { advanceAfterRadio = true; loading = true }
            return true
        }
        if stationSeed == nil || (advance && stationCursor == nil && queue.count > 1) {
            stationSeed = seed
            stationFromLink = false
        }
        guard let stationSeed else { return false }
        let cursor = stationCursor
        let fromLink = stationFromLink
        let token = generation
        advanceAfterRadio = advance
        if advance { loading = true }
        radioTask = Task {
            var nextCursor = cursor
            var nextTracks: [Track] = []
            for _ in 0..<3 {
                guard !Task.isCancelled else { return }
                guard let page = try? await Catalog.station(stationSeed, cursor: nextCursor, fromLink: fromLink) else { break }
                nextCursor = page.cursor
                nextTracks = stationSeed.source == .youtube
                    ? page.providerOrder(after: queue, excluding: library.data.hiddenTracks ?? [])
                    : ListeningTaste(library.data).station(page.tracks, after: queue, limit: 50)
                if !nextTracks.isEmpty || nextCursor == nil { break }
            }
            guard token == generation, !Task.isCancelled else { return }
            radioTask = nil
            stationCursor = nextCursor
            let advance = advanceAfterRadio
            advanceAfterRadio = false
            if !nextTracks.isEmpty {
                let nextIndex = queue.count
                queueOccurrenceIDs.append(contentsOf: nextTracks.map { _ in UUID() })
                queue.append(contentsOf: nextTracks)
                if advance {
                    index = nextIndex
                    loadCurrent(automatic: true)
                }
                else { checkpoint() }
            } else if advance {
                loading = false
                finishQueue()
            }
        }
        return true
    }

    private func finishQueue() {
        _ = sleepTimer.songTransition()
        seek(0)
        pause()
    }

    func previous() {
        guard let index else { return }
        if position > 3 { seek(0); return }
        if shuffle, let previous = shuffledBack.popLast() { self.index = previous; loadCurrent() }
        else if index > 0 { self.index = index - 1; loadCurrent() }
        else { seek(0) }
    }

    func toggle() { wantsPlay ? pause() : resume() }

    func pause() {
        startupWatch?.cancel()
        if advanceAfterRadio {
            advanceAfterRadio = false
            if engine.currentItem != nil { loading = false }
        }
        wantsPlay = false
        engine.pause()
        if engine.currentItem?.status == .readyToPlay { loading = false }
        playing = false
        updateNowPlaying()
        checkpoint()
    }

    func retryCurrent() {
        guard track != nil else { return }
        loadCurrent(startAt: position, autoPlay: false, songTransition: false)
    }

    func resume() {
        guard track != nil else { return }
        if interrupted || (loading && engine.currentItem == nil) {
            wantsPlay = true
            updateRemoteCommandAvailability()
            return
        }
        guard let item = engine.currentItem, item.status != .failed else {
            loadCurrent(startAt: position, songTransition: false)
            return
        }
        do {
            try activateAudio()
            if handledEnd, !advanceAfterRadio { handledEnd = false }
            wantsPlay = true
            engine.playImmediately(atRate: speed)
            updateRemoteCommandAvailability()
            watchForStartup()
        } catch { pause(); self.error = error.localizedDescription }
    }

    func seek(_ seconds: Double) {
        guard seconds.isFinite, track != nil else { return }
        position = min(max(0, seconds), duration > 0 ? duration : max(0, seconds))
        if let item = engine.currentItem {
            let operation = UUID()
            pendingSeek = operation
            let target = CMTime(seconds: position, preferredTimescale: 600)
            engine.seek(to: target, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] completed in
                Task { @MainActor in
                    guard let self, self.pendingSeek == operation, self.engine.currentItem === item else { return }
                    self.pendingSeek = nil
                    if completed { self.clock(self.engine.currentTime()) }
                }
            }
        }
        updateNowPlaying()
        checkpoint()
    }

    func setSleepTimer(seconds: TimeInterval) {
        sleepTimer.start(seconds: seconds, at: Date())
        scheduleSleepTimer()
    }

    func setSleepAtSongEnd(_ enabled: Bool) {
        if enabled { sleepTimer.endAfterSong() } else { sleepTimer.clear() }
        scheduleSleepTimer()
    }

    func toggleSleepTimerPause() {
        sleepTimer.togglePause(at: Date())
        scheduleSleepTimer()
    }

    func adjustSleepTimer(seconds: TimeInterval) {
        if sleepTimer.adjust(seconds: seconds, at: Date()) { pause() }
        scheduleSleepTimer()
    }

    func clearSleepTimer() {
        sleepTimer.clear()
        scheduleSleepTimer()
    }

    private func scheduleSleepTimer() {
        sleepTask?.cancel()
        sleepTask = nil
        guard let deadline = sleepTimer.deadline else { return }
        sleepTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(max(0, deadline.timeIntervalSinceNow))) } catch { return }
            guard let self, !Task.isCancelled, self.sleepTimer.deadline == deadline else { return }
            if self.sleepTimer.expire(at: Date()) { self.pause() }
            self.scheduleSleepTimer()
        }
    }

    func restoreRecoveredLibraryQueue() {
        guard queue.isEmpty, index == nil, library.isReadable else { return }
        restoreStoredQueue()
        updateNowPlaying()
    }

    private func restoreStoredQueue() {
        let restored = library.data.queue.enumerated().compactMap { offset, id in
            library.data.tracks[id].map { (offset, $0) }
        }
        queue = restored.map { $0.1 }
        queueOccurrenceIDs = queue.map { _ in UUID() }
        stationSeed = library.data.stationSeed.flatMap { library.data.tracks[$0] }
        stationFromLink = library.data.stationFromLink ?? false
        stationCursor = library.data.stationCursor
        if let savedIndex = library.data.currentIndex,
           let index = restored.firstIndex(where: { $0.0 == savedIndex }) {
            self.index = index
            duration = PlaybackDuration.valid(track?.duration) ?? 0
            let saved = library.data.position
            position = saved.isFinite ? max(0, saved) : 0
            if duration > 0 { position = min(position, duration) }
        }
    }

    func checkpoint() {
        updateRemoteCommandAvailability()
        guard library.isReadable else { return }
        lastCheckpoint = position
        let elapsed = uncommittedListeningTime
        let playID = currentPlayID
        let playSeconds = currentPlaySeconds
        let saved = library.change {
            for track in queue where $0.tracks[track.id] == nil { $0.tracks[track.id] = track }
            $0.queue = queue.map(\.id)
            $0.currentIndex = index
            $0.position = position.isFinite ? position : 0
            $0.stationSeed = stationSeed?.id
            $0.stationFromLink = stationFromLink ? true : nil
            $0.stationCursor = stationCursor
            if elapsed > 0 { $0.listeningSeconds = ($0.listeningSeconds ?? 0) + elapsed }
            if let playID, let eventIndex = $0.history.firstIndex(where: { $0.id == playID }) {
                $0.history[eventIndex].listeningSeconds = playSeconds
            }
        }
        if saved { uncommittedListeningTime = 0 }
    }

    private func activateAudio() throws {
        let audio = AVAudioSession.sharedInstance()
        try audio.setCategory(.playback, mode: .default)
        try audio.setActive(true)
    }

    private func loadCurrent(startAt: Double = 0, autoPlay: Bool = true, automatic: Bool = false,
                             songTransition: Bool = true) {
        let stopForSleep = songTransition && sleepTimer.songTransition()
        request?.cancel()
        startupWatch?.cancel()
        radioTask?.cancel()
        radioTask = nil
        advanceAfterRadio = false
        artworkTask?.cancel()
        generation = UUID()
        let token = generation
        status = nil
        itemDuration = nil
        playbackEnd = nil
        handledEnd = false
        pendingSeek = nil
        recordingID = nil
        streamCodec = nil
        engine.pause()
        engine.replaceCurrentItem(with: nil)
        wantsPlay = autoPlay && !stopForSleep
        playing = false
        loading = false
        automaticStart = automatic
        currentSource = nil
        failedSources = []
        error = nil
        artwork = nil
        position = startAt
        duration = PlaybackDuration.valid(track?.duration) ?? 0
        checkpoint()
        currentPlayID = nil
        currentPlaySeconds = 0
        updateNowPlaying()
        guard let track else { wantsPlay = false; return }
        loading = true
        resolve(track, token: token)
        if let index, stationCursor != nil, queue.count - index <= 4, autoplay { requestRadio(advance: false) }
        if let local = track.filename.flatMap({ library.fileURL($0 + ".cover") }) {
            artwork = UIImage(contentsOfFile: local.path)
            updateNowPlaying()
        } else if let url = track.artwork {
            artworkTask = Task {
                guard let image = await ArtworkLoader.image(for: url, pixels: 900),
                      token == generation, !Task.isCancelled else { return }
                artwork = image
                updateNowPlaying()
            }
        }
    }

    private func resolve(_ track: Track, token: UUID) {
        request = Task {
            do {
                let media = try await library.playableMedia(track, excluding: failedSources)
                guard token == generation, !Task.isCancelled else { return }
                let url = media.url
                currentSource = url
                recordingID = media.recordingID
                let local = url.isFileURL
                let asset = AVURLAsset(url: url, options: local ? [AVURLAssetPreferPreciseDurationAndTimingKey: true] : nil)
                let item = AVPlayerItem(asset: asset)
                duration = PlaybackDuration.displayed(catalog: track.duration, provider: media.duration, item: nil, local: local)
                itemDuration = item.observe(\.duration, options: [.new]) { [weak self] item, _ in
                    Task { @MainActor in
                        guard let self, token == self.generation, self.engine.currentItem === item else { return }
                        self.refreshDuration(item, track: track, media: media)
                    }
                }
                status = item.observe(\.status, options: [.initial, .new]) { [weak self] item, _ in
                    Task { @MainActor in
                        guard let self, token == self.generation, self.engine.currentItem === item else { return }
                        if item.status == .readyToPlay {
                            if !self.wantsPlay { self.loading = false }
                            self.refreshDuration(item, track: track, media: media)
                            self.updateNowPlaying()
                            let codec = await self.audioCodec(for: asset)
                            guard token == self.generation, self.engine.currentItem === item else { return }
                            self.streamCodec = codec
                        } else if item.status == .failed {
                            self.retryStream(item.error ?? MusicError.noStream)
                        }
                    }
                }
                engine.replaceCurrentItem(with: item)
                if position > 0 {
                    await engine.seek(to: CMTime(seconds: position, preferredTimescale: 600))
                    guard token == generation, !Task.isCancelled else { return }
                }
                if wantsPlay && !interrupted {
                    try activateAudio()
                    engine.playImmediately(atRate: speed)
                    watchForStartup()
                }
            } catch {
                guard token == generation, !Task.isCancelled else { return }
                finishFailure(error)
            }
        }
    }

    private func refreshDuration(_ item: AVPlayerItem, track: Track, media: PlayableMedia) {
        let boundary = PlaybackDuration.endBoundary(catalog: track.duration, provider: media.duration,
                                                    item: item.duration.seconds, local: media.url.isFileURL)
        if playbackEnd != boundary {
            playbackEnd = boundary
            item.forwardPlaybackEndTime = boundary.map { CMTime(seconds: $0, preferredTimescale: 600) } ?? .invalid
        }
        let value = PlaybackDuration.displayed(catalog: track.duration, provider: media.duration,
                                              item: item.duration.seconds, local: media.url.isFileURL)
        guard duration != value else { return }
        duration = value
        updateNowPlaying()
    }

    private func audioCodec(for asset: AVURLAsset) async -> String? {
        guard let track = try? await asset.loadTracks(withMediaType: .audio).first,
              let description = try? await track.load(.formatDescriptions).first else { return nil }
        switch CMFormatDescriptionGetMediaSubType(description) {
        case kAudioFormatMPEG4AAC, kAudioFormatMPEG4AAC_HE, kAudioFormatMPEG4AAC_HE_V2: return "AAC"
        case kAudioFormatOpus: return "OPUS"
        case kAudioFormatFLAC: return "FLAC"
        case kAudioFormatMPEGLayer3: return "MP3"
        case kAudioFormatAppleLossless: return "ALAC"
        case kAudioFormatLinearPCM: return "PCM"
        default: return nil
        }
    }

    private func retryStream(_ error: Error) {
        guard !interrupted else { return }
        guard let track, let source = currentSource, failedSources.count < 3,
              track.source != .local && track.source != .link else { finishFailure(error); return }
        currentSource = nil
        failedSources.insert(source)
        startupWatch?.cancel()
        request?.cancel()
        status = nil
        itemDuration = nil
        playbackEnd = nil
        handledEnd = false
        pendingSeek = nil
        recordingID = nil
        streamCodec = nil
        engine.replaceCurrentItem(with: nil)
        loading = true
        resolve(track, token: generation)
    }

    private func watchForStartup() {
        startupWatch?.cancel()
        guard !interrupted, let source = currentSource, source.isFileURL == false else { return }
        let token = generation
        let startedAt = position
        startupWatch = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(14)) } catch { return }
            guard let self, self.generation == token, self.currentSource == source, self.wantsPlay, !self.interrupted,
                  self.position < startedAt + 0.5 else { return }
            self.retryStream(MusicError.noStream)
        }
    }

    private func finishFailure(_ error: Error) {
        if automaticStart && wantsPlay && radioFailures < 3, let index, queue.indices.contains(index + 1) {
            radioFailures += 1
            self.index = index + 1
            loadCurrent(automatic: true)
        } else {
            fail(error)
        }
    }

    private func recordSkipIfNeeded() {
        guard let track, wantsPlay, position >= 1, position < 25,
              duration <= 0 || position < duration * 0.35 else { return }
        library.change {
            var skips = $0.skips ?? []
            skips.append(ListeningSkip(trackID: track.id, artist: track.artist, date: Date()))
            $0.skips = Array(skips.suffix(200))
        }
    }

    private func fail(_ error: Error) {
        startupWatch?.cancel()
        wantsPlay = false
        loading = false
        playing = false
        engine.pause()
        self.error = error.localizedDescription
        updateNowPlaying()
    }

    private func clock(_ time: CMTime) {
        guard let item = engine.currentItem, item.status == .readyToPlay, time.seconds.isFinite,
              !handledEnd, pendingSeek == nil else { return }
        let played = playbackEnd.map { min($0, time.seconds) } ?? time.seconds
        let delta = played - position
        if playing && delta > 0 && delta <= 1.6 {
            let elapsed = delta / max(0.5, Double(speed))
            uncommittedListeningTime += elapsed
            currentPlaySeconds += elapsed
        }
        position = max(0, played)
        if let deadline = sleepTimer.deadline, Date() >= deadline {
            _ = sleepTimer.expire(at: deadline)
            pause()
            scheduleSleepTimer()
        }
        if let track, playing, currentPlayID == nil, position > 1 {
            radioFailures = 0
            let event = Played(trackID: track.id, date: Date(), listeningSeconds: currentPlaySeconds)
            currentPlayID = event.id
            library.change {
                $0.tracks[track.id] = track
                $0.history.insert(event, at: 0)
                if $0.history.count > 5000 { $0.history.removeLast($0.history.count - 5000) }
            }
        }
        if abs(position - lastCheckpoint) >= 15 { checkpoint() }
        if let playbackEnd, time.seconds >= playbackEnd { finishItem(item) }
    }

    private func finishItem(_ item: AVPlayerItem) {
        guard engine.currentItem === item, wantsPlay, !handledEnd, pendingSeek == nil else { return }
        handledEnd = true
        startupWatch?.cancel()
        engine.pause()
        if repeatMode == .one {
            if sleepTimer.songTransition() { pause() }
            let token = generation
            position = 0
            Task {
                await engine.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero)
                guard generation == token, engine.currentItem === item else { return }
                handledEnd = false
                if wantsPlay { resume() }
                updateNowPlaying()
            }
        } else {
            next(automatic: true)
        }
    }

    private func updateNowPlaying() {
        updateRemoteCommandAvailability()
        guard let track else { MPNowPlayingInfoCenter.default().nowPlayingInfo = nil; return }
        var fields: [String: Any] = [MPMediaItemPropertyTitle: track.title,
                                     MPMediaItemPropertyArtist: track.artist,
                                     MPNowPlayingInfoPropertyElapsedPlaybackTime: position,
                                     MPNowPlayingInfoPropertyPlaybackRate: playing ? speed : 0,
                                     MPNowPlayingInfoPropertyDefaultPlaybackRate: speed]
        if duration > 0 { fields[MPMediaItemPropertyPlaybackDuration] = duration }
        if let album = track.album { fields[MPMediaItemPropertyAlbumTitle] = album }
        if let image = artwork {
            fields[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = fields
    }

    private func observeNotices() {
        let center = NotificationCenter.default
        notices.append(center.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: nil, queue: .main) { [weak self] notice in
            Task { @MainActor in
                guard let self, let item = notice.object as? AVPlayerItem else { return }
                self.finishItem(item)
            }
        })
        notices.append(center.addObserver(forName: .AVPlayerItemFailedToPlayToEndTime, object: nil, queue: .main) { [weak self] notice in
            Task { @MainActor in
                guard let self, notice.object as? AVPlayerItem === self.engine.currentItem else { return }
                self.retryStream(notice.userInfo?[AVPlayerItemFailedToPlayToEndTimeErrorKey] as? Error ?? MusicError.noStream)
            }
        })
        notices.append(center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] notice in
            Task { @MainActor in
                guard let self, let kind = notice.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt else { return }
                if kind == AVAudioSession.InterruptionType.began.rawValue {
                    self.interrupted = true
                    self.startupWatch?.cancel()
                    self.engine.pause()
                    self.playing = false
                    self.updateNowPlaying()
                    self.checkpoint()
                } else if kind == AVAudioSession.InterruptionType.ended.rawValue, self.interrupted {
                    self.interrupted = false
                    let options = notice.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
                    if AVAudioSession.InterruptionOptions(rawValue: options).contains(.shouldResume), self.wantsPlay {
                        self.resume()
                    } else {
                        self.pause()
                    }
                }
            }
        })
        notices.append(center.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] notice in
            Task { @MainActor in
                if notice.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue {
                    self?.pause()
                }
            }
        })
    }

    private enum RemoteAction {
        case play, pause, toggle, next, previous, seek(Double)
    }

    private var canRemotePlay: Bool { track != nil && !wantsPlay && !interrupted }
    private var canRemotePause: Bool { track != nil && wantsPlay }
    private var canRemoteSeek: Bool { track != nil && PlaybackDuration.valid(duration) != nil }

    private var canRemoteNext: Bool {
        guard let index, let track, !interrupted else { return false }
        if shuffle && queue.count > 1 {
            if queue.indices.contains(where: { $0 != index && !shuffledBack.contains($0) }) { return true }
        } else if queue.indices.contains(index + 1) {
            return true
        }
        return repeatMode == .all || (autoplay && track.source != .local)
    }

    private func updateRemoteCommandAvailability() {
        let commands = MPRemoteCommandCenter.shared()
        commands.playCommand.isEnabled = canRemotePlay
        commands.pauseCommand.isEnabled = canRemotePause
        commands.togglePlayPauseCommand.isEnabled = canRemotePause || canRemotePlay
        commands.nextTrackCommand.isEnabled = canRemoteNext
        commands.previousTrackCommand.isEnabled = track != nil && !interrupted
        commands.changePlaybackPositionCommand.isEnabled = canRemoteSeek
    }

    private func performRemote(_ action: RemoteAction) -> MPRemoteCommandHandlerStatus {
        guard track != nil else { return .noSuchContent }
        switch action {
        case .play:
            guard canRemotePlay else { return .commandFailed }
            resume()
            return wantsPlay ? .success : .commandFailed
        case .pause:
            guard canRemotePause else { return .commandFailed }
            pause()
        case .toggle:
            guard canRemotePause || canRemotePlay else { return .commandFailed }
            let previousIntent = wantsPlay
            toggle()
            return wantsPlay != previousIntent ? .success : .commandFailed
        case .next:
            guard canRemoteNext else { return .noSuchContent }
            next()
        case .previous:
            guard !interrupted else { return .commandFailed }
            previous()
        case .seek(let seconds):
            guard canRemoteSeek, seconds.isFinite, seconds >= 0, seconds <= duration else { return .commandFailed }
            seek(seconds)
        }
        return .success
    }

    private nonisolated func performRemoteOnMain(_ action: RemoteAction) -> MPRemoteCommandHandlerStatus {
        // Remote handlers return a status synchronously, while playback state belongs to MainActor.
        if Thread.isMainThread {
            return MainActor.assumeIsolated { performRemote(action) }
        }
        return DispatchQueue.main.sync {
            MainActor.assumeIsolated { performRemote(action) }
        }
    }

    private func installRemoteCommands() {
        let commands = MPRemoteCommandCenter.shared()
        commands.playCommand.addTarget { [weak self] _ in self?.performRemoteOnMain(.play) ?? .noSuchContent }
        commands.pauseCommand.addTarget { [weak self] _ in self?.performRemoteOnMain(.pause) ?? .noSuchContent }
        commands.togglePlayPauseCommand.addTarget { [weak self] _ in self?.performRemoteOnMain(.toggle) ?? .noSuchContent }
        commands.nextTrackCommand.addTarget { [weak self] _ in self?.performRemoteOnMain(.next) ?? .noSuchContent }
        commands.previousTrackCommand.addTarget { [weak self] _ in self?.performRemoteOnMain(.previous) ?? .noSuchContent }
        commands.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let event = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            return self?.performRemoteOnMain(.seek(event.positionTime)) ?? .noSuchContent
        }
    }
}
