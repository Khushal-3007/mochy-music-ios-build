#if DEBUG
import AVFoundation
import AudioToolbox
import Foundation

@MainActor
enum RecordingPlaybackFixture {
    private static let zindaLRC = """
    [00:12.50]ज़िन्दा हैं तो प्याला पुरा भर ले
    [00:20.00]कंचा फूटे चूरा कांच कर ले
    [00:25.00]ज़िन्दगी का ये घड़ा ले
    [00:29.50]एक सांस में चढ़ा ले
    [00:34.00]हिचकियों में क्या है मरना
    [00:39.00]ज़िन्दा हैं तो प्याला पुरा भर ले
    """

    static func startIfRequested(library: Library, player: Player) async {
        let environment = ProcessInfo.processInfo.environment
        if environment["MUSICX_LYRICS_TEST"] == "1" {
            await startLyricsFixture(library: library, player: player)
            return
        }
        let lyricsReview = environment["MOCHY_LYRICS_REVIEW"] == "1" || environment["MOCHY_TURNTABLE_REVIEW"] == "1" || environment["MOCHY_STYLES_REVIEW"] == "1" || environment["MOCHY_FULLVIEW_REVIEW"] == "1" || environment["MOCHY_IPOD_REVIEW"] == "1" || environment["MOCHY_BEDSIDE_REVIEW"] == "1" || environment["MOCHY_COVER_REVIEW"] == "1"
        let playbackFixture = environment["MOCHY_REBUILD_PLAYBACK_FIXTURE"] == "1"
        guard lyricsReview || playbackFixture else { return }
        if lyricsReview, player.track?.title == "Zinda" { return }
        if !lyricsReview, player.track?.title == "Fixture first" { return }

        do {
            let references = try? await Catalog.find("Zinda Bhaag Milkha Bhaag Siddharth Mahadevan", filter: .songs)
            let reference = references?.compactMap(\.track).first(where: {
                $0.title.localizedCaseInsensitiveContains("Zinda") && $0.artwork != nil
            }) ?? references?.compactMap(\.track).first(where: { $0.artwork != nil })

            if lyricsReview {
                var first = try await createRecording("Zinda", frequency: 220, durationSeconds: 28, sampleRate: 16_000, library: library)
                first.title = "Zinda"
                first.artist = "Shankar Ehsaan Loy, Siddharth Mahadevan"
                first.duration = 210
                first.artwork = reference?.artwork

                var second = try await createRecording("Bhaag Milkha Bhaag (Rock Version)", frequency: 330, durationSeconds: 28, sampleRate: 16_000, library: library)
                second.title = "Bhaag Milkha Bhaag (Rock Version)"
                second.artist = "Shankar - Ehsaan - Loy"
                second.duration = 210
                second.artwork = reference?.artwork

                library.storeLyrics(zindaLRC, source: "Synced lyrics", attribution: nil, trackID: first.id)
                player.start(first, in: [first, second])
                player.seek(13.0)
            } else {
                var first = try await createRecording("Fixture first", frequency: 220, durationSeconds: 28, sampleRate: 16_000, library: library)
                let second = try await createRecording("Fixture next", frequency: 330, durationSeconds: 28, sampleRate: 16_000, library: library)
                first.artwork = reference?.artwork
                library.storeLyrics("[00:00.00]First synchronized line\n[00:02.00]Second synchronized line",
                                    source: "Simulator fixture", attribution: nil, trackID: first.id)
                player.start(first, in: [first, second])
            }
        } catch {
            player.error = error.localizedDescription
        }
    }

    /// Deliberately local audio and cached test text. No provider or real-song
    /// synchronization claims are made by this fixture.
    private static func startLyricsFixture(library: Library, player: Player) async {
        do {
            let timed = try await createRecording("Music X lyric fixture", frequency: 220, durationSeconds: 60, sampleRate: 16_000, library: library)
            let plain = try await createRecording("Music X plain lyric fixture", frequency: 270, durationSeconds: 28, sampleRate: 16_000, library: library)
            let unavailable = try await createRecording("Music X unavailable lyric fixture", frequency: 310, durationSeconds: 28, sampleRate: 16_000, library: library)
            let text = """
            [00:00.00]Start together
            [00:04.00]A second line
            [00:08.00]ज़िन्दा हैं
            [00:12.00]Repeat this line
            [00:16.00]Repeat this line
            [00:20.00]Farther down the page
            [00:24.00]Another timed line
            [00:28.00]The middle of the recording
            [00:32.00]Keep reading here
            [00:36.00]Near the next passage
            [00:40.00]Continue together
            [00:44.00]The last test line
            """
            library.storeLyrics(text, source: "Simulator fixture", attribution: nil, trackID: timed.id)
            library.storeLyrics("Plain lyrics are readable.\nThis text has no timestamps.", source: "Simulator fixture", attribution: nil, trackID: plain.id)
            player.shuffle = false
            player.repeatMode = .off
            player.start(timed, in: [timed, plain, unavailable])
            player.pause()
        } catch {
            player.error = error.localizedDescription
        }
    }

    static func homeTracks(library: Library) async throws -> [Track] {
        var tracks: [Track] = []
        for number in 1...6 {
            try Task.checkCancellation()
            let track = try await createRecording("Home audio \(number)", frequency: Double(200 + number * 50),
                                                  durationSeconds: ProcessInfo.processInfo.environment["MUSICX_RESTORE_TEST"] == "1" ? 120 : 28, sampleRate: 16_000, library: library)
            tracks.append(track)
        }
        return tracks
    }

    private static func createRecording(_ title: String, frequency: Double, durationSeconds: Double,
                                        sampleRate: Double, library: Library) async throws -> Track {
        if let existing = library.data.tracks.values.first(where: {
            $0.title == title && $0.source == .local && library.fileURL($0.filename) != nil
        }) { return existing }

        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appending(path: title + ".wav")
        defer { try? FileManager.default.removeItem(at: directory) }

        let chunkFrames = AVAudioFrameCount(sampleRate)
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: chunkFrames),
              let samples = buffer.floatChannelData?[0] else { throw MusicError.invalidData }

        buffer.frameLength = chunkFrames
        for frame in 0..<Int(chunkFrames) {
            samples[frame] = Float(sin(2 * .pi * frequency * Double(frame) / sampleRate) * 0.035)
        }

        do {
            let output = try AVAudioFile(forWriting: url, settings: [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVSampleRateKey: sampleRate,
                AVNumberOfChannelsKey: 1,
                AVLinearPCMBitDepthKey: 16,
                AVLinearPCMIsFloatKey: false,
            ])
            for _ in 0..<max(1, Int(durationSeconds)) { try output.write(from: buffer) }
        }
        try await library.importDocument(url)
        guard let id = library.data.saved.first, let track = library.data.tracks[id] else { throw MusicError.invalidData }
        return track
    }
}
#endif
