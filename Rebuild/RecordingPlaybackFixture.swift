#if DEBUG
import AVFoundation
import AudioToolbox
import Foundation

@MainActor
enum RecordingPlaybackFixture {
    static func startIfRequested(library: Library, player: Player) async {
        guard ProcessInfo.processInfo.environment["MOCHY_REBUILD_PLAYBACK_FIXTURE"] == "1",
              player.track?.title != "Fixture first" else { return }
        do {
            var first = try await createRecording("Fixture first", frequency: 220, library: library)
            let second = try await createRecording("Fixture next", frequency: 330, library: library)
            library.storeLyrics("[00:00.00]First synchronized line\n[00:02.00]Second synchronized line",
                                source: "Simulator fixture", attribution: nil, trackID: first.id)
            let references = try? await Catalog.find("Zinda Bhaag Milkha Bhaag Siddharth Mahadevan", filter: .songs)
            first.artwork = references?.compactMap(\.track).first(where: {
                $0.title.localizedCaseInsensitiveContains("Zinda") && $0.artwork != nil
            })?.artwork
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
