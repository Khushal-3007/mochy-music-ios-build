import SwiftUI

struct RecordingPlayer: View {
    @EnvironmentObject private var player: Player
    @EnvironmentObject private var playbackClock: PlaybackClock
    @EnvironmentObject private var library: Library
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var turntableReview = ProcessInfo.processInfo.environment["MOCHY_TURNTABLE_REVIEW"] == "1"
    @State private var fullViewReview = ProcessInfo.processInfo.environment["MOCHY_FULLVIEW_REVIEW"] == "1"
    @State private var ipodReview = ProcessInfo.processInfo.environment["MOCHY_IPOD_REVIEW"] == "1"
    @State private var bedsideReview = ProcessInfo.processInfo.environment["MOCHY_BEDSIDE_REVIEW"] == "1"
    @State private var coverReview = ProcessInfo.processInfo.environment["MOCHY_COVER_REVIEW"] == "1"
    @AppStorage("recording.player.layout") private var style = RecordingPlayerStyle.flagship
    @AppStorage("recording.lyrics.romanizeAsMain") private var romanizeAsMain = true
    @State private var showingLyrics = ProcessInfo.processInfo.environment["MOCHY_LYRICS_REVIEW"] == "1"
    @State private var showingOptions = false
    @State private var showingQueue = false
    @State private var showingStyles = ProcessInfo.processInfo.environment["MOCHY_STYLES_REVIEW"] == "1"
    @State private var showingTimer = false
    @State private var timingOffset: Double = 0
    @State private var lyricText = ""
    @State private var lyrics = Lyrics("")
    @State private var readingLyrics = true
    @State private var lyricTrackID: String?
    @State private var lyricRevision = 0
    @State private var lookupToken = UUID()

    private struct LyricRequest: Hashable {
        let trackID: String
        let revision: Int
    }
    private var lyricRequest: LyricRequest { LyricRequest(trackID: track.id, revision: lyricRevision) }
    @State private var sheetDrag: CGFloat = 0
    @State private var removalOccurrence: UUID?
    @State private var heart = false
    let track: Track
    var safeArea: EdgeInsets = EdgeInsets()
    let coverMotion: Namespace.ID
    let close: () -> Void

    var body: some View {
        GeometryReader { viewport in
            let width = viewport.size.width
            let height = viewport.size.height
            ZStack {
                playerBackdrop
                VStack(spacing: 0) {
                    if showingLyrics {
                        grabber.padding(.top, safeArea.top + 4)
                        lyricsPage
                    } else if fullViewReview || style == .fullView {
                        RecordingFullView(
                            track: track,
                            currentLyric: activeLyricText,
                            safeArea: safeArea,
                            openOptions: { showingOptions = true },
                            openLyrics: { toLyrics(true) },
                            openQueue: { showingQueue = true },
                            openStyles: { showingStyles = true },
                            close: close
                        )
                    } else if ipodReview || style == .ipod {
                        RecordingIpodView(
                            track: track,
                            safeArea: safeArea,
                            openStyles: { showingStyles = true },
                            openOptions: { showingOptions = true },
                            openLyrics: { toLyrics(true) },
                            openQueue: { showingQueue = true },
                            close: close
                        )
                    } else if bedsideReview || style == .bedside {
                        RecordingBedsideView(
                            track: track,
                            safeArea: safeArea,
                            openStyles: { showingStyles = true },
                            openOptions: { showingOptions = true },
                            openLyrics: { toLyrics(true) },
                            openQueue: { showingQueue = true },
                            close: close
                        )
                        .overlay(alignment: .top) { grabber.padding(.top, safeArea.top + 4) }
                    } else if coverReview || style == .cover {
                        RecordingCoverView(
                            track: track,
                            currentLyric: activeLyricText,
                            nextLyric: nextLyricText,
                            safeArea: safeArea,
                            openStyles: { showingStyles = true },
                            openOptions: { showingOptions = true },
                            openLyrics: { toLyrics(true) },
                            openQueue: { showingQueue = true },
                            close: close
                        )
                    } else if turntableReview || style == .turntable {
                        RecordingTurntableView(
                            track: track,
                            currentLyric: activeLyricText,
                            safeArea: safeArea,
                            openOptions: { showingOptions = true },
                            openLyrics: { toLyrics(true) },
                            openQueue: { showingQueue = true },
                            openStyles: { showingStyles = true },
                            close: close
                        )
                        .overlay(alignment: .top) { grabber.padding(.top, safeArea.top + 4) }
                    } else {
                        if style == .flagship {
                            cover(width: width, height: min(width * 1.30 + safeArea.top, height * 0.62))
                                .overlay(alignment: .top) { grabber.padding(.top, safeArea.top + 4) }
                        } else {
                            grabber.padding(.top, safeArea.top + 4)
                            cover(width: width, height: min(width * 1.15, height * 0.56))
                        }
                        trackInfo
                        seekLine
                        Spacer(minLength: 14)
                        transport
                        Spacer(minLength: 14)
                        HStack {
                            Button("Lyrics", systemImage: "text.alignleft") { toLyrics(true) }.frame(minHeight: 44)
                            Spacer()
                            Button("Queue", systemImage: "list.bullet") { showingQueue = true }.frame(minHeight: 44)
                        }
                        .font(.system(size: 14, weight: .semibold))
                        .buttonStyle(.plain)
                        .padding(.horizontal, 24)
                        .padding(.bottom, max(15, safeArea.bottom + 8))
                    }
                }
                if showingOptions { options }
                if showingStyles {
                    RecordingStyleSelector(
                        track: track,
                        currentLyric: activeLyricText,
                        safeArea: safeArea,
                        currentStyle: style,
                        onSelect: { chosen in
                            style = chosen
                            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.22)) {
                                showingStyles = false
                            }
                        },
                        onClose: {
                            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.22)) {
                                showingStyles = false
                            }
                        }
                    )
                    .transition(.opacity)
                    .zIndex(3)
                }
                if heart {
                    Image(systemName: "heart.fill")
                        .font(.system(size: 68, weight: .bold)).foregroundStyle(.pink)
                        .shadow(color: .pink, radius: 20)
                        .transition(.scale.combined(with: .opacity))
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipShape(.rect(cornerRadius: sheetDrag > 0 ? 28 : 0))
            .offset(y: max(0, sheetDrag))
            .simultaneousGesture(DragGesture(minimumDistance: 32).onChanged { value in
                if !showingLyrics, !showingStyles, !showingOptions, style == .flagship, value.startLocation.y <= 100, value.translation.height > 0,
                   abs(value.translation.height) > abs(value.translation.width) { sheetDrag = value.translation.height }
            }.onEnded { value in
                if sheetDrag > 100 || (sheetDrag > 30 && value.predictedEndTranslation.height > 180) { close() }
                withAnimation(reduceMotion ? nil : .spring(response: 0.36, dampingFraction: 0.78)) { sheetDrag = 0 }
            })
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: lyricRequest) { await loadLyrics() }
        .onChange(of: library.data.lyrics[track.id]) { _, updated in
            guard lyricTrackID == track.id, player.track?.id == track.id,
                  let updated, updated != lyricText else { return }
            lyricText = updated
            lyrics = Lyrics(updated)
            readingLyrics = false
        }
        .sheet(isPresented: $showingQueue) { queue }
        .sheet(isPresented: $showingTimer) { timer }
    }

    private func loadLyrics() async {
        let requested = track
        let request = lyricRequest
        let token = UUID()
        lookupToken = token
        lyricTrackID = requested.id
        let savedOffset = library.data.lyricOffsets?[requested.id] ?? 0
        timingOffset = savedOffset.isFinite ? savedOffset : 0
        lyricText = library.data.lyrics[requested.id] ?? ""
        lyrics = Lyrics(lyricText)
        lyricText = lyricText.nonEmpty ?? ""
        readingLyrics = lyricText.isEmpty
        guard lyricText.isEmpty, requested.source != .local else {
            readingLyrics = false
            return
        }

        // The shared catalog request may continue for another view after our UI
        // times out. This watchdog only changes the active lookup presentation.
        let watchdog = Task { @MainActor in
            do { try await Task.sleep(for: .seconds(20)) } catch { return }
            guard lookupToken == token, lyricRequest == request, player.track?.id == requested.id else { return }
            readingLyrics = false
        }
        defer { watchdog.cancel() }
        let result = await Catalog.lyrics(for: requested, requestID: request.revision > 0 ? token : nil)
        guard !Task.isCancelled, lookupToken == token, lyricRequest == request,
              player.track?.id == requested.id else { return }
        if let result, let text = result.text.nonEmpty, lyricText.isEmpty {
            lyricText = text
            lyrics = Lyrics(text)
            library.storeLyrics(text, source: result.source, attribution: result.attribution, trackID: requested.id)
        }
        readingLyrics = false
    }

    private var grabber: some View {
        Button {
            if showingLyrics { toLyrics(false) } else { close() }
        } label: {
            Capsule().fill(.white.opacity(0.54)).frame(width: 88, height: 4)
                .frame(maxWidth: .infinity).frame(height: 28).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel("Close player")
    }

    private var playerBackdrop: some View {
        ZStack {
            Color.black
            RecordingArt(url: track.artwork, fileName: track.filename, pixels: 320, fallbackTitle: track.title, track: track)
            .scaleEffect(1.25).blur(radius: 45).saturation(1.15)
            .overlay {
                LinearGradient(colors: [.black.opacity(0.10), .black.opacity(0.26), .black.opacity(0.42)],
                               startPoint: .top, endPoint: .bottom)
            }
        }
        .ignoresSafeArea()
    }

    private func cover(width: CGFloat, height: CGFloat) -> some View {
        ZStack {
            if style == .turntable {
                ZStack(alignment: .topTrailing) {
                    TimelineView(.animation(paused: !player.playing || reduceMotion)) { _ in
                        let angle = reduceMotion ? 0 : (playbackClock.position.truncatingRemainder(dividingBy: 1.8) / 1.8) * 360
                        let size = min(width * 0.84, height * 0.89)
                        ZStack {
                            Circle().fill(Color(white: 0.045))
                            ForEach(0..<13) { ring in
                                Circle().strokeBorder(.white.opacity(0.05), lineWidth: 1)
                                    .padding(CGFloat(7 + ring * 4))
                            }
                            RecordingArt(url: track.artwork, fileName: track.filename, pixels: 700, fallbackTitle: track.title, track: track)
                                .frame(width: size * 0.59, height: size * 0.59).clipShape(Circle())
                            Circle().fill(.black).frame(width: 6, height: 6)
                        }
                        .frame(width: size, height: size).rotationEffect(.degrees(angle))
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                    }
                    Capsule().fill(.linearGradient(colors: [.white, .gray], startPoint: .leading, endPoint: .trailing))
                        .frame(width: 5, height: height * 0.52)
                        .rotationEffect(.degrees(24), anchor: .top)
                        .padding(.trailing, 36).padding(.top, 14)
                        .allowsHitTesting(false)
                }.padding(.leading, 12)
            } else {
                RecordingArt(url: track.artwork, fileName: track.filename, pixels: 1300, fallbackTitle: track.title, track: track)
                    .matchedGeometryEffect(id: "currentCover-" + track.id, in: coverMotion)
                    .frame(width: width, height: height)
                    .clipShape(.rect(bottomLeadingRadius: style == .cover ? 55 : 0, bottomTrailingRadius: style == .cover ? 55 : 0))
                    .mask {
                        LinearGradient(stops: [.init(color: .black, location: 0.78), .init(color: .clear, location: 1)],
                                       startPoint: .top, endPoint: .bottom)
                    }
            }
        }
        .frame(width: width, height: height)
        .onLongPressGesture { showingStyles = true }
        .gesture(DragGesture(minimumDistance: 24).onEnded { value in
            guard abs(value.translation.width) > abs(value.translation.height) else {
                if value.translation.height < -40 { toLyrics(true) }
                return
            }
            if value.translation.width < -35 { player.next() }
            else if value.translation.width > 35 { player.previous() }
        })
        .accessibilityIdentifier("rebuild-player-cover")
    }

    private var trackInfo: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Text(track.title).font(.system(size: 20, weight: .bold)).tracking(-0.9).lineLimit(1)
                        .accessibilityIdentifier("rebuild-track-title")
                    if let codec = player.streamCodec {
                        Text(codec).font(.system(size: 8, weight: .semibold))
                            .padding(.horizontal, 4).padding(.vertical, 2)
                            .overlay { Capsule().strokeBorder(.white.opacity(0.5)) }
                    }
                }
                Text(track.artist).font(.system(size: 13)).foregroundStyle(.white.opacity(0.71)).lineLimit(1)
            }
            Spacer(minLength: 0)
            circle(library.data.liked.contains(track.id) ? "heart.fill" : "heart", label: library.data.liked.contains(track.id) ? "Unlike" : "Like", action: toggleLike)
            circle("chevron.up", label: "Playback options") { showingOptions = true }
        }.padding(.horizontal, 23).padding(.vertical, 8)
    }

    private var seekLine: some View {
        RecordingSeekLine(barIdentifier: "rebuild-flagship-seek", elapsedIdentifier: "rebuild-player-elapsed")
            .padding(.horizontal, 23)
    }

    private var transport: some View {
        HStack(spacing: 43) {
            Button { player.previous() } label: {
                Image(systemName: "backward.fill").frame(minWidth: 44, minHeight: 44)
            }.accessibilityLabel("Previous track")
            Button { player.toggle() } label: {
                MusicXTransportImage().frame(minWidth: 54, minHeight: 54)
            }
            .accessibilityLabel(player.wantsPlay ? "Pause" : "Play")
            .accessibilityValue(player.transportStatus)
            .accessibilityIdentifier("rebuild-player-transport")
            Button { player.next() } label: {
                Image(systemName: "forward.fill").frame(minWidth: 44, minHeight: 44)
            }.accessibilityLabel("Next track")
        }
        .font(.system(size: 39, weight: .black))
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
    }

    private var activeLyricText: String? {
        guard lyricTrackID == track.id else { return nil }
        let time = playbackClock.position - timingOffset
        guard let idx = lyrics.activeIndex(at: time), lyrics.lines.indices.contains(idx) else { return nil }
        return lyrics.lines[idx].text
    }

    private var nextLyricText: String? {
        guard lyricTrackID == track.id else { return nil }
        let time = playbackClock.position - timingOffset
        guard let idx = lyrics.activeIndex(at: time), lyrics.lines.indices.contains(idx + 1) else { return nil }
        return lyrics.lines[idx + 1].text
    }

    @ViewBuilder private var lyricsPage: some View {
        RecordingLyricsPage(track: track, lyrics: lyricTrackID == track.id ? lyrics : Lyrics(""),
                            raw: lyricTrackID == track.id ? lyricText : "",
                            loading: lyricTrackID != track.id || readingLyrics,
                            timingOffset: lyricTrackID == track.id ? timingOffset : 0,
                            retry: { lyricRevision += 1 },
                            safeArea: safeArea,
                            cover: coverMotion, back: { toLyrics(false) },
                            options: { showingOptions = true },
                            openQueue: { showingQueue = true })
    }

    private var options: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.48).ignoresSafeArea().onTapGesture { showingOptions = false }
            ScrollView {
                VStack(alignment: .leading, spacing: 9) {
                    HStack {
                        Text("Playback options").font(.headline)
                        Spacer()
                        Button("Done") { showingOptions = false }
                            .frame(minHeight: 44)
                    }
                option(player.shuffle ? "Shuffle on" : "Shuffle", icon: "shuffle") { player.shuffle.toggle() }
                option("Queue", icon: "list.bullet") { showingQueue = true }
                option("Styles", icon: "rectangle.stack") { showingStyles = true }
                if showingLyrics {
                    option(romanizeAsMain ? "Romanized lyrics on top" : "Original lyrics on top", icon: "character.book.closed") {
                        romanizeAsMain.toggle()
                    }
                    Text(String(format: "Lyrics offset %+.2f s", timingOffset))
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("musicx-lyric-offset")
                    option("Lyrics earlier by 0.25 s", icon: "minus.circle", closes: false) { setLyricsOffset(timingOffset - 0.25) }
                    option("Lyrics later by 0.25 s", icon: "plus.circle", closes: false) { setLyricsOffset(timingOffset + 0.25) }
                    option("Reset lyrics offset", icon: "arrow.counterclockwise", closes: false) { setLyricsOffset(0) }
                }
                option("Sleep timer", icon: "moon") { showingTimer = true }
                option("Repeat: " + player.repeatMode.rawValue, icon: "repeat") {
                    switch player.repeatMode {
                    case .off: player.repeatMode = .all
                    case .all: player.repeatMode = .one
                    case .one: player.repeatMode = .off
                    }
                }
                }.padding(18).frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(maxWidth: 550, maxHeight: showingLyrics ? 535 : 405)
            .background(.regularMaterial, in: .rect(cornerRadius: 23))
            .padding(.horizontal, 20).padding(.bottom, max(10, safeArea.bottom))
        }
    }

    private func option(_ text: String, icon: String, closes: Bool = true, action: @escaping () -> Void) -> some View {
        Button {
            if closes { showingOptions = false }
            action()
        } label: {
            Label(text, systemImage: icon).frame(maxWidth: .infinity, alignment: .leading).padding(12)
                .background(.white.opacity(0.09), in: .rect(cornerRadius: 13))
        }.buttonStyle(.plain)
    }

    private var queue: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 20) {
                        Button { player.shuffle.toggle() } label: {
                            Label(player.shuffle ? "Shuffle on" : "Shuffle off", systemImage: "shuffle")
                                .foregroundStyle(player.shuffle ? Color.indigo : Color.primary)
                        }.buttonStyle(.borderless)
                            .accessibilityIdentifier("musicx-queue-shuffle")
                            .accessibilityAddTraits(player.shuffle ? .isSelected : [])
                        Spacer(minLength: 12)
                        Button {
                            switch player.repeatMode {
                            case .off: player.repeatMode = .all
                            case .all: player.repeatMode = .one
                            case .one: player.repeatMode = .off
                            }
                        } label: {
                            Label("Repeat " + player.repeatMode.rawValue, systemImage: player.repeatMode == .one ? "repeat.1" : "repeat")
                                .foregroundStyle(player.repeatMode == .off ? Color.primary : Color.indigo)
                        }.buttonStyle(.borderless).accessibilityIdentifier("musicx-queue-repeat")
                    }.font(.subheadline.weight(.semibold)).frame(minHeight: 44)
                }
                let entries = player.queueOccurrences
                if let current = player.index, let playing = entries.first(where: { $0.index == current }) {
                    Section("Now playing") {
                        queueRow(playing, current: true)
                    }
                    Section(player.shuffle ? "Queue order · shuffle on" : "Playing next") {
                        let upcoming = entries.filter { $0.index > current }
                        if upcoming.isEmpty { Text("No upcoming songs. Add songs from your library.").foregroundStyle(.secondary) }
                        ForEach(upcoming) { entry in
                            queueRow(entry, current: false)
                        }.onMove { offsets, destination in
                            let start = current + 1
                            player.move(at: IndexSet(offsets.map { $0 + start }), to: destination + start)
                        }
                    }
                    if current > 0 {
                        Section("Earlier in queue") {
                            ForEach(entries.filter { $0.index < current }) { entry in
                                queueRow(entry, current: false)
                            }
                        }
                    }
                } else if entries.isEmpty {
                    ContentUnavailableView("Empty queue", systemImage: "music.note.list")
                } else {
                    Section("Queue") {
                        ForEach(entries) { queueRow($0, current: false) }
                            .onMove { player.move(at: $0, to: $1) }
                    }
                }
            }
            .navigationTitle("Queue")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { EditButton() }
                ToolbarItem(placement: .confirmationAction) { Button("Done") { showingQueue = false } }
            }
            .confirmationDialog("Remove the current song?", isPresented: Binding(
                get: { removalOccurrence != nil },
                set: { if !$0 { removalOccurrence = nil } }
            ), titleVisibility: .visible, presenting: removalOccurrence) { occurrence in
                Button("Remove current song", role: .destructive) {
                    player.remove(occurrenceID: occurrence)
                }
                Button("Cancel", role: .cancel) {}
            } message: { _ in Text("Playback will move to the next available song if this song is still playing.") }
        }.presentationDetents([.large])
    }

    private func queueRow(_ entry: Player.QueueOccurrence, current: Bool) -> some View {
        Button { player.select(occurrenceID: entry.id) } label: {
            HStack {
                RecordingTrackLabel(track: entry.track)
                if current {
                    Image(systemName: player.playing ? "speaker.wave.2.fill" : "pause.circle.fill")
                        .accessibilityLabel(player.playing ? "Playing" : "Paused")
                }
            }
        }.buttonStyle(.plain)
        .accessibilityIdentifier("musicx-queue-row-\(entry.index)")
        .accessibilityAddTraits(current ? .isSelected : [])
        .swipeActions(allowsFullSwipe: !current) {
            Button("Remove", role: .destructive) {
                if player.currentOccurrenceID == entry.id { removalOccurrence = entry.id }
                else { player.remove(occurrenceID: entry.id) }
            }
        }
    }

    private var timer: some View {
        NavigationStack {
            List {
                Section {
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        VStack(alignment: .leading, spacing: 8) {
                            switch player.sleepTimer.phase {
                            case .idle:
                                Label("Timer off", systemImage: "moon")
                                    .font(.headline)
                                Text("Choose when playback should stop.")
                                    .foregroundStyle(.secondary)
                            case .endOfSong:
                                Label("Stops after this song", systemImage: "moon.fill")
                                    .font(.headline)
                            case .running, .paused:
                                let remaining = Int(player.sleepTimer.remaining(at: context.date).rounded(.up))
                                Text(String(format: "%02d:%02d:%02d", remaining / 3600, remaining / 60 % 60, remaining % 60))
                                    .font(.system(.largeTitle, design: .rounded).monospacedDigit().weight(.semibold))
                                    .contentTransition(.numericText())
                                    .accessibilityIdentifier("musicx-sleep-countdown")
                                Text(player.sleepTimer.deadline == nil ? "Timer paused" : "Playback stops when timer ends")
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 8)
                        .accessibilityIdentifier("musicx-sleep-status")
                    }
                    if player.sleepTimer.isCounting {
                        Button(player.sleepTimer.deadline == nil ? "Resume timer" : "Pause timer") {
                            player.toggleSleepTimerPause()
                        }
                        .accessibilityIdentifier("musicx-sleep-pause")
                        Button("Add 5 minutes", systemImage: "plus.circle") { player.adjustSleepTimer(seconds: 300) }
                    }
                    if player.sleepTimer.phase != .idle {
                        Button("Cancel timer", role: .destructive) { player.clearSleepTimer() }
                            .accessibilityIdentifier("musicx-sleep-cancel")
                    }
                }
                Section("Set timer") {
                    ForEach([5, 15, 30, 60], id: \.self) { minutes in
                        Button("\(minutes) minutes") {
                            player.setSleepTimer(seconds: Double(minutes * 60))
                        }
                        .accessibilityIdentifier("musicx-sleep-preset-\(minutes)")
                    }
                    Button("End of song", systemImage: "music.note") { player.setSleepAtSongEnd(true) }
                }
            }
            .navigationTitle("Sleep timer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { showingTimer = false } }
        }
        .presentationDetents([.large])
    }

    private func circle(_ icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 13, weight: .semibold))
                .frame(width: 38, height: 38).background(.white.opacity(0.11), in: Circle())
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(label)
    }

    private func toggleLike() {
        let adding = !library.data.liked.contains(track.id)
        library.change { $0.like(track) }
        guard adding, !reduceMotion else { return }
        withAnimation(.spring(response: 0.37, dampingFraction: 0.46)) { heart = true }
        Task {
            try? await Task.sleep(for: .milliseconds(620))
            withAnimation(.easeOut(duration: 0.25)) { heart = false }
        }
    }

    private func toLyrics(_ active: Bool) {
        withAnimation(reduceMotion ? nil : .spring(response: 0.48, dampingFraction: 0.84)) { showingLyrics = active }
    }

    private func setLyricsOffset(_ value: Double) {
        guard value.isFinite, player.track?.id == track.id else { return }
        if library.change({
            var adjustments = $0.lyricOffsets ?? [:]
            adjustments[track.id] = value == 0 ? nil : value
            $0.lyricOffsets = adjustments
        }) { timingOffset = value }
    }

    private func clock(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0, seconds < Double(Int32.max) else { return "0:00" }
        let value = Int(seconds)
        return String(format: "%d:%02d", value / 60, value % 60)
    }
}
