#if DEBUG
import AVFoundation
import AudioToolbox
import Foundation

@MainActor
enum RecordingPlaybackFixture {
    static func startIfRequested(library: Library, player: Player) async {
        let environment = ProcessInfo.processInfo.environment
        guard environment["MOCHY_REBUILD_PLAYBACK_FIXTURE"] == "1" || environment["MOCHY_LYRICS_REVIEW"] == "1",
              player.track?.title != "Fixture first" else { return }
        do {
            var first = try await createRecording("Fixture first", frequency: 220, library: library)
            let second = try await createRecording("Fixture next", frequency: 330, library: library)
            let references = try? await Catalog.find("Zinda Bhaag Milkha Bhaag Siddharth Mahadevan", filter: .songs)
            let reference = references?.compactMap(\.track).first(where: {
                $0.title.localizedCaseInsensitiveContains("Zinda")
            })
            first.artwork = reference?.artwork
            // Take the provider's own lyrics for the recording's song when they resolve; the two
            // fixture lines keep the layout test deterministic when the provider is unreachable.
            if environment["MOCHY_LYRICS_REVIEW"] == "1", let reference,
               let match = await Catalog.lyrics(for: reference) {
                library.storeLyrics(match.text, source: match.source, attribution: match.attribution, trackID: first.id)
            } else {
                library.storeLyrics("[00:00.00]First synchronized line\n[00:02.00]Second synchronized line",
                                    source: "Simulator fixture", attribution: nil, trackID: first.id)
            }
            player.start(first, in: [first, second])
        } catch {
            player.error = error.localizedDescription
        }
    }

    private static func createRecording(_ title: String, frequency: Double, library: Library) async throws -> Track {
        if let existing = library.data.tracks.values.first(where: {
            $0.title == title && $0.source == .local && library.fileURL($0.filename) != nil
        }) { return existing }

        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appending(path: title + ".wav")
        defer { try? FileManager.default.removeItem(at: directory) }

        let sampleRate = 16_000.0
        let frames = AVAudioFrameCount(28 * sampleRate)
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames),
              let samples = buffer.floatChannelData?[0] else { throw MusicError.invalidData }

        buffer.frameLength = frames
        for frame in 0..<Int(frames) {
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
            try output.write(from: buffer)
        }
        try await library.importDocument(url)
        guard let id = library.data.saved.first, let track = library.data.tracks[id] else { throw MusicError.invalidData }
        return track
    }
}
#endif
