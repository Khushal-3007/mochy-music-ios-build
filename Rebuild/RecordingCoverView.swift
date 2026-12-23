import SwiftUI

private struct CoverArcShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: .zero)
        path.addLine(to: CGPoint(x: rect.maxX, y: 0))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.height * 0.72))
        path.addQuadCurve(
            to: CGPoint(x: 0, y: rect.height * 0.96),
            control: CGPoint(x: rect.width * 0.56, y: rect.height * 0.94)
        )
        path.closeSubpath()
        return path
    }
}

private struct CoverProgressCurve: Shape {
    var progress: Double

    func path(in rect: CGRect) -> Path {
        let start = CGPoint(x: 0, y: rect.height * 0.96)
        let control = CGPoint(x: rect.width * 0.56, y: rect.height * 0.94)
        let end = CGPoint(x: rect.maxX, y: rect.height * 0.72)

        var path = Path()
        let steps = 48
        let clamped = min(max(progress, 0), 1)
        let maxStep = Int(Double(steps) * clamped)

        for step in 0...maxStep {
            let t = Double(step) / Double(steps)
            let mt = 1.0 - t
            let x = mt * mt * start.x + 2 * mt * t * control.x + t * t * end.x
            let y = mt * mt * start.y + 2 * mt * t * control.y + t * t * end.y
            let pt = CGPoint(x: x, y: y)
            if step == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
        }
        return path
    }
}

struct RecordingCoverView: View {
    @EnvironmentObject private var player: Player
    @EnvironmentObject private var playbackClock: PlaybackClock
    @EnvironmentObject private var library: Library

    let track: Track
    let currentLyric: String?
    let nextLyric: String?
    let safeArea: EdgeInsets
    let openStyles: () -> Void
    let openOptions: () -> Void
    let openLyrics: () -> Void
    let openQueue: () -> Void
    let close: () -> Void

    @State private var scrub: Double?
    @State private var scrubOccurrence: UUID?
    @GestureState private var seeking = false
    @State private var invalidated = false

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let height = proxy.size.height
            let artHeight = height * 0.57
            let duration = PlaybackDuration.valid(player.duration)
            let progress = duration.map { min(max((scrub ?? playbackClock.position) / $0, 0), 1) } ?? 0
            let isLiked = library.data.liked.contains(track.id)

            ZStack(alignment: .top) {
                Color.black

                RecordingArt(url: track.artwork, fileName: track.filename, pixels: 320, fallbackTitle: track.title, track: track)
                    .frame(width: width, height: height)
                    .scaleEffect(1.3)
                    .blur(radius: 50)
                    .overlay {
                        LinearGradient(
                            colors: [.black.opacity(0.32), .black.opacity(0.68), .black.opacity(0.86)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    }

                // Curved cover artwork
                ZStack(alignment: .top) {
                    RecordingArt(url: track.artwork, fileName: track.filename, pixels: 1200, fallbackTitle: track.title, track: track)
                        .frame(width: width, height: artHeight)
                        .clipShape(CoverArcShape())
                        .onLongPressGesture { openStyles() }

                    // Curved progress track + active arc
                    CoverProgressCurve(progress: 1.0)
                        .stroke(.white.opacity(0.24), style: StrokeStyle(lineWidth: 4.5, lineCap: .round))
                        .frame(width: width, height: artHeight)

                    CoverProgressCurve(progress: progress)
                        .stroke(.white, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                        .frame(width: width, height: artHeight)
                        .allowsHitTesting(false)

                    CoverProgressCurve(progress: 1)
                        .stroke(.clear, style: StrokeStyle(lineWidth: 44))
                        .contentShape(CoverProgressCurve(progress: 1).path(in: CGRect(x: 0, y: 0, width: width, height: artHeight)).strokedPath(StrokeStyle(lineWidth: 44)))
                        .frame(width: width, height: artHeight)
                        .gesture(DragGesture(minimumDistance: 0).updating($seeking) { _, state, _ in
                            state = true
                        }.onChanged { value in
                            guard !invalidated, let duration, let occurrence = player.currentOccurrenceID else { return }
                            if scrubOccurrence == nil { scrubOccurrence = occurrence }
                            guard scrubOccurrence == occurrence else { return }
                            scrub = duration * min(max(value.location.x / max(width, 1), 0), 1)
                        }.onEnded { _ in
                            if !invalidated, let scrub, let occurrence = scrubOccurrence, occurrence == player.currentOccurrenceID { player.seek(scrub) }
                            scrub = nil
                            scrubOccurrence = nil
                        })
                        .accessibilityLabel("Playback position")
                        .accessibilityValue(duration.map { clock(scrub ?? playbackClock.position) + " of " + clock($0) } ?? "Duration unavailable")
                        .accessibilityIdentifier("rebuild-cover-seek")
                        .accessibilityAdjustableAction { direction in
                            guard duration != nil else { return }
                            switch direction {
                            case .increment: player.seek(playbackClock.position + 5)
                            case .decrement: player.seek(playbackClock.position - 5)
                            @unknown default: break
                            }
                        }

                    // Time labels at left and right ends of the curve
                    HStack {
                        Text(clock(scrub ?? playbackClock.position))
                            .offset(y: artHeight * 0.96 + 8)
                        Spacer()
                        Text(duration.map(clock) ?? "—")
                            .offset(y: artHeight * 0.72 + 8)
                    }
                    .font(.system(size: 11, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.75))
                    .padding(.horizontal, 18)
                    .allowsHitTesting(false)

                    // Top grabber & close chevron
                    VStack(spacing: 10) {
                        Capsule()
                            .fill(.white.opacity(0.65))
                            .frame(width: 72, height: 4)
                            .padding(.top, safeArea.top + 6)
                        HStack {
                            coverButton("square.stack", label: "Styles", action: openStyles)
                            coverButton("text.alignleft", label: "Lyrics", action: openLyrics)
                            coverButton("list.bullet", label: "Queue", action: openQueue)
                            coverButton("ellipsis", label: "Playback options", action: openOptions)
                            Spacer()
                            Button(action: close) {
                                Image(systemName: "chevron.down")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(.white)
                                    .frame(width: 32, height: 32)
                                    .background(.black.opacity(0.32), in: Circle())
                                    .frame(width: 44, height: 44)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            .accessibilityLabel("Close player")
                        }
                        .padding(.horizontal, 18)
                    }
                }

                // Bottom half: Lyrics + Track info + Vertical control stack
                VStack(spacing: 0) {
                    Spacer()
                        .frame(height: artHeight + 26)

                    VStack(alignment: .leading, spacing: 6) {
                        if let currentLyric, !currentLyric.isEmpty {
                            Text(currentLyric)
                                .font(.system(size: 24, weight: .bold))
                                .foregroundStyle(.white)
                                .lineLimit(2)
                        }
                        if let nextLyric, !nextLyric.isEmpty {
                            Text(nextLyric)
                                .font(.system(size: 20, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.42))
                                .lineLimit(2)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 26)
                    .onTapGesture { openLyrics() }

                    Spacer()

                    HStack(alignment: .bottom, spacing: 16) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(track.artist)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(.white.opacity(0.64))
                                .lineLimit(1)
                            Text(track.title)
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)

                        // Vertical 4-button stack
                        VStack(spacing: 10) {
                            coverButton(isLiked ? "heart.fill" : "heart", label: isLiked ? "Unlike" : "Like", tint: isLiked ? .pink : .white) {
                                library.change { $0.like(track) }
                            }
                            coverButton("backward.fill", label: "Previous track") { player.previous() }
                            coverButton(player.wantsPlay ? "pause.fill" : "play.fill", label: player.wantsPlay ? "Pause" : "Play") { player.toggle() }
                            coverButton("forward.fill", label: "Next track") { player.next() }
                        }
                    }
                    .padding(.horizontal, 22)
                    .padding(.bottom, max(24, safeArea.bottom + 14))
                }
            }
        }
        .ignoresSafeArea()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("rebuild-cover-page")
        .onChange(of: player.currentOccurrenceID) { _, _ in
            if seeking { invalidated = true }
            scrub = nil
            scrubOccurrence = nil
        }
        .onChange(of: seeking) { _, active in
            if !active {
                scrub = nil
                scrubOccurrence = nil
                invalidated = false
            }
        }
    }

    private func coverButton(_ icon: String, label: String, tint: Color = .white, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 42, height: 42)
                .background(.white.opacity(0.14), in: Circle())
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func clock(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0, seconds < Double(Int32.max) else { return "0:00" }
        let value = Int(seconds)
        return String(format: "%d:%02d", value / 60, value % 60)
    }
}
