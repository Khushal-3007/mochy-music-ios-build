import SwiftUI

struct RecordingIpodView: View {
    @EnvironmentObject private var player: Player
    @EnvironmentObject private var playbackClock: PlaybackClock
    @EnvironmentObject private var library: Library

    let track: Track
    let safeArea: EdgeInsets
    let openStyles: () -> Void
    let openOptions: () -> Void
    let openLyrics: () -> Void
    let openQueue: () -> Void
    let close: () -> Void

    @State private var scrub: Double?
    @State private var lastWheelAngle: Double?
    @State private var scrubOccurrence: UUID?
    @State private var invalidated = false
    @GestureState private var dragging = false

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let wheelSize = min(width * 0.72, 278)

            ZStack {
                LinearGradient(
                    colors: [
                        Color(red: 0.93, green: 0.93, blue: 0.94),
                        Color(red: 0.85, green: 0.85, blue: 0.87),
                        Color(red: 0.78, green: 0.78, blue: 0.80)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .ignoresSafeArea()

                VStack(spacing: 0) {
                    HStack {
                        Button(action: openOptions) {
                            Image(systemName: "ellipsis").frame(width: 44, height: 44)
                        }
                        .accessibilityLabel("Playback options")
                        Spacer()
                        Button(action: close) {
                            Image(systemName: "chevron.down")
                                .frame(width: 44, height: 44)
                        }
                        .accessibilityLabel("Close player")
                        Spacer()
                        Button(action: openQueue) {
                            Image(systemName: "list.bullet").frame(width: 44, height: 44)
                        }
                        .accessibilityLabel("Queue")
                    }
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Color(white: 0.25))
                    .buttonStyle(.plain)
                    .padding(.top, max(16, safeArea.top + 8))

                    ipodScreen(width: width - 38)
                        .padding(.top, 16)

                    Spacer(minLength: 24)

                    clickWheel(size: wheelSize)
                        .padding(.bottom, max(34, safeArea.bottom + 24))
                }
                .padding(.horizontal, 19)
            }
        }
        .ignoresSafeArea()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("rebuild-ipod-page")
        .onChange(of: player.currentOccurrenceID) { _, _ in
            if dragging { invalidated = true }
            resetScrub()
        }
        .onChange(of: dragging) { _, active in
            if !active {
                resetScrub()
                invalidated = false
            }
        }
    }

    private func ipodScreen(width: CGFloat) -> some View {
        let duration = PlaybackDuration.valid(player.duration)
        let current = scrub ?? playbackClock.position
        let progress = duration.map { min(max(current / $0, 0), 1) } ?? 0
        let remaining = duration.map { max(0, $0 - current) }

        return VStack(spacing: 0) {
            // Classic iPod top status bar
            HStack {
                Text("Now Playing")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Color(white: 0.14))
                Spacer()
                HStack(spacing: 6) {
                    Image(systemName: player.playing ? "play.fill" : "pause.fill")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(Color(red: 0.22, green: 0.56, blue: 0.96))
                    Button {
                        library.change { $0.like(track) }
                    } label: {
                        Image(systemName: library.data.liked.contains(track.id) ? "heart.fill" : "heart")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Color(white: 0.20))
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(library.data.liked.contains(track.id) ? "Unlike" : "Like")
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 44)
            .background(
                LinearGradient(
                    colors: [Color(white: 0.95), Color(white: 0.82)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .overlay(alignment: .bottom) {
                Rectangle().fill(Color(white: 0.68)).frame(height: 1)
            }

            // Main content area: 3D tilted cover art + reflection on left, metadata on right
            HStack(spacing: 14) {
                VStack(spacing: 0) {
                    RecordingArt(url: track.artwork, fileName: track.filename, pixels: 480, fallbackTitle: track.title, track: track)
                        .frame(width: 118, height: 118)
                        .clipShape(.rect(cornerRadius: 2))
                        .shadow(color: .black.opacity(0.22), radius: 6, y: 4)
                        .rotation3DEffect(.degrees(16), axis: (x: 0, y: 1, z: 0), perspective: 0.55)

                    // Subtle mirror reflection
                    RecordingArt(url: track.artwork, fileName: track.filename, pixels: 240, fallbackTitle: track.title, track: track)
                        .frame(width: 118, height: 26)
                        .scaleEffect(y: -1)
                        .clipped()
                        .opacity(0.22)
                        .mask(
                            LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                        )
                        .rotation3DEffect(.degrees(16), axis: (x: 0, y: 1, z: 0), perspective: 0.55)
                }
                .padding(.leading, 14)

                VStack(alignment: .leading, spacing: 3) {
                    Text(track.title)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Color(white: 0.08))
                        .lineLimit(2)
                    Text(track.artist)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Color(white: 0.42))
                        .lineLimit(1)
                    if let album = track.album, !album.isEmpty {
                        Text(album)
                            .font(.system(size: 11, weight: .regular))
                            .foregroundStyle(Color(white: 0.50))
                            .lineLimit(1)
                    }
                }
                .padding(.trailing, 12)
                Spacer(minLength: 0)
            }
            .padding(.top, 18)

            Spacer(minLength: 10)

            // Glossy progress bar
            HStack(spacing: 10) {
                Text(clock(current))
                    .font(.system(size: 11, weight: .bold).monospacedDigit())
                    .foregroundStyle(Color(white: 0.14))

                GeometryReader { bar in
                    let barWidth = max(1, bar.size.width)
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 3)
                            .fill(
                                LinearGradient(
                                    colors: [Color(white: 0.82), Color(white: 0.94)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                            .frame(height: 11)
                            .overlay {
                                RoundedRectangle(cornerRadius: 3)
                                    .strokeBorder(Color(white: 0.68), lineWidth: 0.75)
                            }
                        RoundedRectangle(cornerRadius: 3)
                            .fill(
                                LinearGradient(
                                    colors: [
                                        Color(red: 0.52, green: 0.78, blue: 1.0),
                                        Color(red: 0.24, green: 0.56, blue: 0.95)
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                            .frame(width: barWidth * progress, height: 11)
                    }
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0).updating($dragging) { _, state, _ in
                        state = true
                    }.onChanged { value in
                        guard let duration, beginScrub() else { return }
                        let fraction = min(max(value.location.x / barWidth, 0), 1)
                        scrub = fraction * duration
                    }.onEnded { _ in
                        commitScrub()
                    })
                }
                .frame(height: 44)
                .accessibilityLabel("Playback position")
                .accessibilityIdentifier("rebuild-ipod-seek")
                .accessibilityValue(duration.map { clock(current) + " of " + clock($0) } ?? "Duration unavailable")
                .accessibilityAdjustableAction { direction in
                    guard duration != nil else { return }
                    switch direction {
                    case .increment: player.seek(playbackClock.position + 5)
                    case .decrement: player.seek(playbackClock.position - 5)
                    @unknown default: break
                    }
                }

                Text(remaining.map { "-" + clock($0) } ?? "—")
                    .font(.system(size: 11, weight: .bold).monospacedDigit())
                    .foregroundStyle(Color(white: 0.14))
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 12)
        }
        .frame(width: width, height: 248)
        .background(Color.white)
        .clipShape(.rect(cornerRadius: 10))
        .overlay {
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(Color(white: 0.24), lineWidth: 2.5)
        }
        .shadow(color: .black.opacity(0.14), radius: 10, y: 4)
    }

    private func clickWheel(size: CGFloat) -> some View {
        ZStack {
            Circle()
                .fill(Color(white: 0.98))
                .frame(width: size, height: size)
                .shadow(color: .black.opacity(0.10), radius: 12, y: 4)
                .overlay {
                    Circle().strokeBorder(Color(white: 0.84), lineWidth: 1)
                }
                .gesture(
                    DragGesture(minimumDistance: 12).updating($dragging) { _, state, _ in
                        state = true
                    }.onChanged { value in
                        guard let duration = PlaybackDuration.valid(player.duration), beginScrub() else { return }
                        let center = CGPoint(x: size / 2, y: size / 2)
                        let dx = value.location.x - center.x
                        let dy = value.location.y - center.y
                        let radius = hypot(dx, dy)
                        guard radius >= size * 0.18 else {
                            lastWheelAngle = nil
                            return
                        }
                        let angle = atan2(dy, dx)
                        if let prev = lastWheelAngle {
                            var delta = angle - prev
                            if delta > .pi { delta -= 2 * .pi }
                            if delta < -.pi { delta += 2 * .pi }
                            let base = scrub ?? playbackClock.position
                            scrub = min(max(base + (delta / (2 * .pi)) * 40.0, 0), duration)
                        }
                        lastWheelAngle = angle
                    }.onEnded { _ in
                        commitScrub()
                    }
                )

            // MENU (top)
            Button(action: openStyles) {
                Text("MENU")
                    .font(.system(size: 13, weight: .bold))
                    .tracking(0.8)
                    .foregroundStyle(Color(white: 0.56))
                    .padding(14)
            }
            .buttonStyle(.plain)
            .frame(maxHeight: .infinity, alignment: .top)
            .padding(.top, 10)
            .accessibilityLabel("Styles")

            // Play / Pause (bottom)
            Button { player.toggle() } label: {
                HStack(spacing: 3) {
                    Image(systemName: "play.fill")
                    Image(systemName: "pause.fill")
                }
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Color(white: 0.56))
                .padding(14)
            }
            .buttonStyle(.plain)
            .frame(maxHeight: .infinity, alignment: .bottom)
            .padding(.bottom, 10)
            .accessibilityLabel(player.wantsPlay ? "Pause" : "Play")

            // Previous (left)
            Button { player.previous() } label: {
                Image(systemName: "backward.end.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Color(white: 0.56))
                    .padding(14)
            }
            .buttonStyle(.plain)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 12)
            .accessibilityLabel("Previous track")

            // Next (right)
            Button { player.next() } label: {
                Image(systemName: "forward.end.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Color(white: 0.56))
                    .padding(14)
            }
            .buttonStyle(.plain)
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.trailing, 12)
            .accessibilityLabel("Next track")

            // Center select button (opens lyrics)
            Button(action: openLyrics) {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [Color(white: 0.88), Color(white: 0.80)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: size * 0.35, height: size * 0.35)
                    .overlay {
                        Circle().strokeBorder(Color(white: 0.74), lineWidth: 1)
                    }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Lyrics")
        }
        .frame(width: size, height: size)
    }

    private func beginScrub() -> Bool {
        guard !invalidated, let occurrence = player.currentOccurrenceID else { return false }
        if scrubOccurrence == nil { scrubOccurrence = occurrence }
        return scrubOccurrence == occurrence
    }

    private func commitScrub() {
        if !invalidated, let scrub, let occurrence = scrubOccurrence,
           occurrence == player.currentOccurrenceID, PlaybackDuration.valid(player.duration) != nil {
            player.seek(scrub)
        }
        resetScrub()
    }

    private func resetScrub() {
        scrub = nil
        scrubOccurrence = nil
        lastWheelAngle = nil
    }

    private func clock(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0, seconds < Double(Int32.max) else { return "00:00" }
        let value = Int(seconds)
        return String(format: "%02d:%02d", value / 60, value % 60)
    }
}
