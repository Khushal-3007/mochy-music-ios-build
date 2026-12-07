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
        let lyricsReview = environment["MOCHY_LYRICS_REVIEW"] == "1"
        let playbackFixture = environment["MOCHY_REBUILD_PLAYBACK_FIXTURE"] == "1"
        guard lyricsReview || playbackFixture else { return }
        if lyricsReview, player.track?.title == "Zinda" { return }
        if !lyricsReview, player.track?.title == "Fixture first" { return }

        do {
            let artwork = await referenceArtwork()

            if lyricsReview {
                var first = try await createRecording("Zinda", frequency: 220, durationSeconds: 28, sampleRate: 16_000, library: library)
                first.title = "Zinda"
                first.artist = "Shankar Ehsaan Loy, Siddharth Mahadevan"
                first.duration = 210
                first.artwork = artwork

                var second = try await createRecording("Bhaag Milkha Bhaag (Rock Version)", frequency: 330, durationSeconds: 28, sampleRate: 16_000, library: library)
                second.title = "Bhaag Milkha Bhaag (Rock Version)"
                second.artist = "Shankar - Ehsaan - Loy"
                second.duration = 210
                second.artwork = artwork

                library.storeLyrics(zindaLRC, source: "Synced lyrics", attribution: nil, trackID: first.id)
                player.start(first, in: [first, second])
                // the item needs a moment before a seek sticks
                try? await Task.sleep(for: .seconds(2))
                player.seek(13.0)
            } else {
                var first = try await createRecording("Fixture first", frequency: 220, durationSeconds: 28, sampleRate: 16_000, library: library)
                let second = try await createRecording("Fixture next", frequency: 330, durationSeconds: 28, sampleRate: 16_000, library: library)
                first.artwork = artwork
                library.storeLyrics("[00:00.00]First synchronized line\n[00:02.00]Second synchronized line",
                                    source: "Simulator fixture", attribution: nil, trackID: first.id)
                player.start(first, in: [first, second])
            }
        } catch {
            player.error = error.localizedDescription
        }
    }

    /// The catalog lookup is bounded: an unresolved request used to hold the whole fixture, so the
    /// review app sat on an empty screen until the test gave up waiting for it.
    private static func referenceArtwork() async -> URL? {
        await withTaskGroup(of: URL?.self) { group in
            group.addTask {
                guard let found = try? await Catalog.find("Zinda Bhaag Milkha Bhaag Siddharth Mahadevan",
                                                           filter: .songs) else { return nil }
                let tracks = found.compactMap(\.track)
                return (tracks.first { $0.title.localizedCaseInsensitiveContains("Zinda") && $0.artwork != nil }
                        ?? tracks.first { $0.artwork != nil })?.artwork
            }
            group.addTask {
                try? await Task.sleep(for: .seconds(6))
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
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
