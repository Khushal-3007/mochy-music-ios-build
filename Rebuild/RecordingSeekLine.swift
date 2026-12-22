import SwiftUI

/// Shared timeline for Now Playing and the lyrics transport.
struct RecordingSeekLine: View {
    @EnvironmentObject private var player: Player
    @EnvironmentObject private var playbackClock: PlaybackClock
    let barIdentifier: String
    let elapsedIdentifier: String
    var spacing: CGFloat = 3
    @State private var scrub: Double?
    @State private var scrubOccurrence: UUID?
    @State private var scrubInvalidated = false
    @GestureState private var draggingSeek = false

    var body: some View {
        VStack(spacing: spacing) {
            flagshipSeek
            HStack {
                Text(clock(scrub ?? playbackClock.position)).accessibilityIdentifier(elapsedIdentifier)
                Spacer()
                Text(PlaybackDuration.valid(player.duration).map(clock) ?? "—")
            }.font(.system(size: 11, weight: .medium).monospacedDigit())
                .foregroundStyle(.white.opacity(0.72))
        }
        .onChange(of: player.currentOccurrenceID) { _, _ in
            if draggingSeek { scrubInvalidated = true }
            scrub = nil
            scrubOccurrence = nil
        }
        .onChange(of: draggingSeek) { _, active in
            if !active {
                scrub = nil
                scrubOccurrence = nil
                scrubInvalidated = false
            }
        }
    }

    private var flagshipSeek: some View {
        GeometryReader { bar in
            let duration = PlaybackDuration.valid(player.duration)
            let fraction = duration.map { min(1, max(0, (scrub ?? playbackClock.position) / $0)) } ?? 0
            let width = max(1, bar.size.width - 7)
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.23)).frame(height: 5)
                if duration != nil {
                    Capsule().fill(.white.opacity(0.73)).frame(width: width * fraction + 4, height: 5)
                    Circle().fill(.white).frame(width: 7, height: 7).offset(x: width * fraction)
                } else if player.waitingForPlayback {
                    ProgressView().tint(.white).scaleEffect(0.65)
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).updating($draggingSeek) { _, state, _ in
                state = true
            }.onChanged { value in
                guard !scrubInvalidated, let duration, let occurrence = player.currentOccurrenceID else { return }
                if scrubOccurrence == nil { scrubOccurrence = occurrence }
                guard scrubOccurrence == occurrence else { return }
                scrub = duration * min(1, max(0, value.location.x / width))
            }.onEnded { _ in
                if !scrubInvalidated, let scrub, let occurrence = scrubOccurrence, occurrence == player.currentOccurrenceID,
                   PlaybackDuration.valid(player.duration) != nil { player.seek(scrub) }
                scrub = nil
                scrubOccurrence = nil
                scrubInvalidated = false
            })
        }
        .frame(height: 44)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Playback position")
        .accessibilityValue(PlaybackDuration.valid(player.duration).map { clock(scrub ?? playbackClock.position) + " of " + clock($0) } ?? "Duration unavailable")
        .accessibilityIdentifier(barIdentifier)
        .accessibilityAdjustableAction { direction in
            guard PlaybackDuration.valid(player.duration) != nil else { return }
            switch direction {
            case .increment: player.seek(playbackClock.position + 5)
            case .decrement: player.seek(playbackClock.position - 5)
            @unknown default: break
            }
        }
    }

    private func clock(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0, seconds < Double(Int32.max) else { return "0:00" }
        let value = Int(seconds)
        return String(format: "%d:%02d", value / 60, value % 60)
    }
}
