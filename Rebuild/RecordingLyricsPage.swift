import SwiftUI

/// The synced-lyrics page, set to the Android lyrics page's own geometry and type: a 60pt header
/// cover inset 36pt, 32pt type on a 40pt line, bold while waiting and extra bold while sung, the
/// 1.06 zoom on the sung line, 0.50 / 0.24 / 0.38 resting alphas and the 0 / 5 / 12pt blur by
/// distance from the sung line.
struct RecordingLyricsPage: View {
    @EnvironmentObject private var player: Player
    @EnvironmentObject private var library: Library
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let track: Track
    let lyrics: Lyrics
    let raw: String
    let loading: Bool
    let timingOffset: Double
    let cover: Namespace.ID
    let back: () -> Void
    let options: () -> Void

    @State private var scrub: Double?

    private enum LineState: Equatable {
        case active, upcoming, past, resting

        // restingAlphaOf in the Android lyrics line
        var alpha: Double {
            switch self {
            case .active: 1
            case .upcoming: 0.50
            case .past: 0.24
            case .resting: 0.38
            }
        }

        // restingScaleOf, softened so the page settles the same way
        var scale: CGFloat {
            switch self {
            case .active: 1.06
            case .upcoming: 0.98
            case .past: 0.93
            case .resting: 0.95
            }
        }
    }

    private var time: Double { max(0, player.position - timingOffset) }
    private var active: Int? { lyrics.activeIndex(at: time) }
    private var liked: Bool { library.data.liked.contains(track.id) }

    var body: some View {
        VStack(spacing: 0) {
            header
            content
            controls
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityIdentifier("rebuild-lyrics-page")
    }

    // MARK: header

    private var header: some View {
        HStack(spacing: 18) {
            Button(action: back) {
                RecordingArt(url: track.artwork, fileName: track.filename, pixels: 200)
                    .frame(width: 60, height: 60)
                    .clipShape(.rect(cornerRadius: 10))
                    .matchedGeometryEffect(id: "lyricsHeaderArt", in: cover)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Back to cover")

            VStack(alignment: .leading, spacing: 3) {
                Text(track.title)
                    .font(.system(size: 16, weight: .bold))
                    .tracking(-0.5)
                    .lineLimit(1)
                    .accessibilityIdentifier("rebuild-lyrics-title")
                Text(track.artist)
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.60))
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 36)
        .padding(.top, 6)
        .padding(.bottom, 10)
    }

    // MARK: lyrics

    @ViewBuilder private var content: some View {
        if loading {
            Spacer()
            ProgressView("Loading lyrics").tint(.white)
            Spacer()
        } else if lyrics.lines.isEmpty {
            ScrollView {
                Text(raw.nonEmpty ?? "No lyrics available")
                    .font(.system(size: 26, weight: .bold))
                    .padding(.horizontal, 44)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        } else {
            list
        }
    }

    private var list: some View {
        ScrollViewReader { reader in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 16) {
                    if active == nil {
                        HStack(spacing: 7) {
                            ForEach(0..<3) { dot in
                                Circle().fill(.white.opacity(0.37 + Double(dot) * 0.17))
                                    .frame(width: 7, height: 7)
                            }
                        }
                        .padding(.top, 16)
                        .accessibilityLabel("Instrumental introduction")
                    }
                    ForEach(lyrics.lines) { line in
                        Button {
                            player.seek(line.seconds + timingOffset)
                        } label: {
                            row(line)
                        }
                        .buttonStyle(.plain)
                        .id(line.id)
                    }
                }
                .padding(.horizontal, 44)
                .padding(.top, 10)
                .padding(.bottom, 60)
            }
            .scrollIndicators(.hidden)
            .mask {
                LinearGradient(stops: [
                    .init(color: .clear, location: 0),
                    .init(color: .black, location: 0.06),
                    .init(color: .black, location: 0.84),
                    .init(color: .clear, location: 1),
                ], startPoint: .top, endPoint: .bottom)
            }
            .overlay(alignment: .trailing) { indicator }
            .onChange(of: active, initial: true) { _, id in
                guard let id else { return }
                withAnimation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.91)) {
                    reader.scrollTo(id, anchor: UnitPoint(x: 0.5, y: 0.20))
                }
            }
        }
    }

    private func row(_ line: LyricLine) -> some View {
        let appearance = look(of: line)
        return VStack(alignment: .leading, spacing: 3) {
            Text(line.text)
                .font(.system(size: 32, weight: appearance.state == .active ? .heavy : .bold))
                .foregroundStyle(.white.opacity(appearance.state.alpha))
                .blur(radius: reduceMotion ? 0 : appearance.blur)
                .lineSpacing(2)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .scaleEffect(appearance.state.scale, anchor: .leading)
        .padding(.top, 16)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.6), value: active)
        .accessibilityElement(children: .combine)
    }

    /// lineLook in the Android lyrics page: the sung line, the line right after it, the lines
    /// already sung and the lines still to come, each with its own blur stage.
    private func look(of line: LyricLine) -> (state: LineState, blur: CGFloat) {
        guard let active else { return (.resting, 12) }
        if line.id == active { return (.active, 0) }
        if line.id == active + 1 { return (.upcoming, 5) }
        if line.id < active { return (.past, line.id == active - 1 ? 5 : 12) }
        return (.resting, 12)
    }

    private var indicator: some View {
        GeometryReader { proxy in
            let rows = CGFloat(max(1, lyrics.lines.count))
            let progress = min(1, max(0, (CGFloat((active ?? 0) + 1)) / rows))
            let height = proxy.size.height
            let thumb = max(30, height / rows * 2)
            Capsule()
                .fill(.white.opacity(0.30))
                .frame(width: 3, height: thumb)
                .offset(y: (height - thumb) * progress)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .frame(width: 3)
        .padding(.trailing, 6)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    // MARK: controls

    private var controls: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Spacer(minLength: 0)
                circle("chevron.up", label: "Playback options", action: options)
                circle(liked ? "heart.fill" : "heart", label: "Like", action: toggleLike)
            }
            .padding(.horizontal, 28)

            seekLine.padding(.horizontal, 28).padding(.top, 14)
            transport.padding(.top, 46)

            if let next = upNext {
                nextCard(next).padding(.top, 10)
            }
        }
        .foregroundStyle(.white)
        .padding(.bottom, 26)
    }

    private var upNext: Track? {
        guard let index = player.index, player.queue.indices.contains(index + 1) else { return nil }
        return player.queue[index + 1]
    }

    private func nextCard(_ next: Track) -> some View {
        HStack(spacing: 10) {
            RecordingArt(url: next.artwork, fileName: next.filename, pixels: 160)
                .frame(width: 36, height: 36)
                .clipShape(.rect(cornerRadius: 7))
            VStack(alignment: .leading, spacing: 1) {
                Text("Next Song")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.white.opacity(0.50))
                Text(next.artist.isEmpty ? next.title : next.title + " - " + next.artist)
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .frame(height: 58)
        .background(.white.opacity(0.07), in: .rect(cornerRadius: 18))
        .padding(.horizontal, 18)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Next song, " + next.title)
    }

    private var seekLine: some View {
        VStack(spacing: 5) {
            GeometryReader { bar in
                let duration = max(1, player.duration)
                let fraction = min(1, max(0, (scrub ?? player.position) / duration))
                let width = max(1, bar.size.width - 7)
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.23)).frame(height: 5)
                    Capsule().fill(.white.opacity(0.73)).frame(width: width * fraction + 4, height: 5)
                    Circle().fill(.white).frame(width: 7, height: 7).offset(x: width * fraction)
                }
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                    scrub = duration * min(1, max(0, value.location.x / width))
                }.onEnded { _ in
                    if let scrub { player.seek(scrub) }
                    scrub = nil
                })
            }
            .frame(height: 22)
            .accessibilityLabel("Playback position")

            HStack {
                Text(clock(scrub ?? player.position))
                Spacer()
                Text(clock(player.duration))
            }
            .font(.system(size: 11, weight: .medium).monospacedDigit())
            .foregroundStyle(.white.opacity(0.72))
        }
    }

    private var transport: some View {
        HStack(spacing: 48) {
            Button { player.previous() } label: {
                Image(systemName: "backward.fill")
            }
            .accessibilityLabel("Previous track")
            Button { player.toggle() } label: {
                Image(systemName: player.playing ? "pause.fill" : "play.fill")
            }
            .accessibilityLabel(player.playing ? "Pause" : "Play")
            .accessibilityIdentifier("rebuild-lyrics-transport")
            Button { player.next() } label: {
                Image(systemName: "forward.fill")
            }
            .accessibilityLabel("Next track")
        }
        .font(.system(size: 39, weight: .black))
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
    }

    private func circle(_ icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .frame(width: 38, height: 38)
                .background(.white.opacity(0.11), in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func toggleLike() {
        library.change { $0.like(track) }
    }

    private func clock(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0, seconds < Double(Int32.max) else { return "0:00" }
        let value = Int(seconds)
        return String(format: "%d:%02d", value / 60, value % 60)
    }
}
