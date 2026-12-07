import SwiftUI

/// The synced-lyrics page, matching the Android lyrics geometry, bilingual readings, edge-to-edge
/// backdrop, stacked trailing action controls, and bottom next-song deck.
struct RecordingLyricsPage: View {
    @EnvironmentObject private var player: Player
    @EnvironmentObject private var library: Library
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("recording.lyrics.romanizeAsMain") private var romanizeAsMain = true

    let track: Track
    let lyrics: Lyrics
    let raw: String
    let loading: Bool
    let timingOffset: Double
    var safeArea: EdgeInsets = EdgeInsets()
    let cover: Namespace.ID
    let back: () -> Void
    let options: () -> Void
    let openQueue: () -> Void

    @State private var scrub: Double?
    @State private var controlsHidden = false

    private enum LineState: Equatable {
        case active, upcoming, past, resting

        // restingAlphaOf in Android LyricsGlowLine.kt
        var alpha: Double {
            switch self {
            case .active: 1
            case .upcoming: 0.50
            case .past: 0.24
            case .resting: 0.38
            }
        }

        // restingScaleOf in Android LyricsGlowLine.kt
        var scale: CGFloat {
            switch self {
            case .active: 1.04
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
            ZStack(alignment: .bottom) {
                content
                // the recording darkens the lower half so the sung lines never run under the
                // controls; the scrim sits between them and the lyrics, not over the controls
                LinearGradient(stops: [
                    .init(color: .clear, location: 0),
                    .init(color: .black.opacity(0.34), location: 0.42),
                    .init(color: .black.opacity(0.72), location: 0.62),
                    .init(color: .black.opacity(0.86), location: 1),
                ], startPoint: .top, endPoint: .bottom)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                controls
                    .opacity(controlsHidden ? 0 : 1)
                    .offset(y: controlsHidden ? 72 : 0)
                    .allowsHitTesting(!controlsHidden)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityIdentifier("rebuild-lyrics-page")
    }

    // MARK: header

    private var header: some View {
        HStack(spacing: 16) {
            Button(action: back) {
                RecordingArt(url: track.artwork, fileName: track.filename, pixels: 220)
                    .frame(width: 56, height: 56)
                    .clipShape(.rect(cornerRadius: 10))
                    .matchedGeometryEffect(id: "lyricsHeaderArt", in: cover)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Back to cover")

            VStack(alignment: .leading, spacing: 3) {
                Text(track.title)
                    .font(.system(size: 16, weight: .bold))
                    .tracking(-0.3)
                    .lineLimit(1)
                    .accessibilityIdentifier("rebuild-lyrics-title")
                if !track.artist.isEmpty {
                    Text(track.artist)
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.68))
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 32)
        .padding(.top, 8)
        .padding(.bottom, 10)
    }

    // MARK: lyrics

    @ViewBuilder private var content: some View {
        if loading {
            VStack {
                Spacer()
                ProgressView("Loading lyrics").tint(.white)
                Spacer()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if lyrics.lines.isEmpty {
            ScrollView {
                Text(raw.nonEmpty ?? "No lyrics available")
                    .font(.system(size: 26, weight: .bold))
                    .padding(.horizontal, 32)
                    .padding(.top, 30)
                    .padding(.bottom, 220)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            list
        }
    }

    private var list: some View {
        ScrollViewReader { reader in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 18) {
                    if active == nil {
                        HStack(spacing: 7) {
                            ForEach(0..<3) { dot in
                                Circle().fill(.white.opacity(0.37 + Double(dot) * 0.17))
                                    .frame(width: 7, height: 7)
                            }
                        }
                        .padding(.top, 6)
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
                .padding(.horizontal, 32)
                .padding(.top, 36)
                .padding(.bottom, controlsHidden ? max(84, safeArea.bottom + 54) : 250)
            }
            .scrollIndicators(.hidden)
            .mask {
                LinearGradient(stops: [
                    .init(color: .clear, location: 0),
                    .init(color: .black, location: 0.05),
                    .init(color: .black, location: controlsHidden ? 0.84 : 0.60),
                    .init(color: .clear, location: 1),
                ], startPoint: .top, endPoint: .bottom)
            }
            .overlay(alignment: .trailing) { indicator }
            .contentShape(Rectangle())
            .onTapGesture { toggleImmersive() }
            .onChange(of: active, initial: true) { _, id in
                guard let id else { return }
                withAnimation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.91)) {
                    reader.scrollTo(id, anchor: UnitPoint(x: 0.5, y: 0.14))
                }
            }
        }
    }

    private func row(_ line: LyricLine) -> some View {
        let appearance = look(of: line)
        let display = shownText(for: line.text)
        return VStack(alignment: .leading, spacing: 3) {
            Text(display.primary)
                .font(.system(size: line.background ? 20 : 29, weight: appearance.state == .active ? .heavy : .bold))
                .tracking(-0.6)
                .foregroundStyle(.white.opacity(appearance.state.alpha))
                .lineSpacing(1)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            if let subLine = display.subLine {
                Text(subLine)
                    .font(.system(size: 15, weight: .regular))
                    .foregroundStyle(.white.opacity(appearance.state.alpha * 0.65))
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .blur(radius: reduceMotion ? 0 : appearance.blur)
        .frame(maxWidth: .infinity, alignment: .leading)
        .scaleEffect(appearance.state.scale, anchor: .leading)
        .padding(.top, 12)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.6), value: active)
        .accessibilityElement(children: .combine)
    }

    private func shownText(for rawLine: String) -> (primary: String, subLine: String?) {
        guard let romanized = HindiRomanizer.romanizeIfDevanagari(rawLine),
              romanized != rawLine else {
            return (rawLine, nil)
        }
        return romanizeAsMain ? (romanized, rawLine) : (rawLine, romanized)
    }

    /// lineLook in Android LyricsScreen.kt: 5px / 12px blur at ~3x Android density maps to ~1.8pt / 3.6pt.
    private func look(of line: LyricLine) -> (state: LineState, blur: CGFloat) {
        guard let active else {
            return line.id == 0 ? (.upcoming, 1.8) : (.resting, 3.6)
        }
        if line.id == active { return (.active, 0) }
        if line.id == active + 1 { return (.upcoming, 1.8) }
        if line.id < active { return (.past, line.id == active - 1 ? 1.8 : 3.6) }
        return (.resting, 3.6)
    }

    private var indicator: some View {
        GeometryReader { proxy in
            let rows = CGFloat(max(1, lyrics.lines.count))
            let progress = min(1, max(0, (CGFloat((active ?? 0) + 1)) / rows))
            let height = proxy.size.height
            let thumb = min(76, max(28, height / rows * 2))
            Capsule()
                .fill(.white.opacity(0.32))
                .frame(width: 3, height: thumb)
                .offset(y: (height - thumb) * progress)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .frame(width: 3)
        .padding(.trailing, 5)
        .padding(.top, 8)
        .padding(.bottom, controlsHidden ? 24 : 240)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    // MARK: controls

    private var controls: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer(minLength: 0)
                VStack(spacing: 7) {
                    circle("chevron.up", label: "Playback options", active: false, action: options)
                    circle(liked ? "heart.fill" : "heart", label: "Like", active: liked, action: toggleLike)
                }
            }
            .padding(.horizontal, 24)

            seekLine.padding(.horizontal, 24).padding(.top, 14)
            transport.padding(.top, 32)

            if let next = upNext {
                nextCard(next).padding(.top, 32)
            } else {
                Spacer().frame(height: max(18, safeArea.bottom + 8))
            }
        }
        .foregroundStyle(.white)
    }

    private var upNext: Track? {
        guard let index = player.index, player.queue.indices.contains(index + 1) else { return nil }
        return player.queue[index + 1]
    }

    private func nextCard(_ next: Track) -> some View {
        let shape = RoundedRectangle(cornerRadius: 20)
        return Button(action: openQueue) {
            HStack(spacing: 10) {
                RecordingArt(url: next.artwork, fileName: next.filename, pixels: 160)
                    .frame(width: 28, height: 28)
                    .clipShape(.rect(cornerRadius: 8))
                VStack(alignment: .leading, spacing: 1) {
                    Text("Next Song")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.white.opacity(0.54))
                    Text(next.artist.isEmpty ? next.title : next.title + " - " + next.artist)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.92))
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .padding(.top, 9)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .frame(height: 52, alignment: .top)
            .background(.white.opacity(0.04), in: shape)
            .overlay { shape.strokeBorder(.white.opacity(0.09), lineWidth: 1.1) }
            .padding(.horizontal, 20)
            .padding(.bottom, max(12, safeArea.bottom - 10))
        }
        .buttonStyle(.plain)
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

    private func circle(_ icon: String, label: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white.opacity(active ? 1 : 0.88))
                .frame(width: 34, height: 34)
                .background(.white.opacity(active ? 0.30 : 0.15), in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func toggleLike() {
        library.change { $0.like(track) }
    }

    private func toggleImmersive() {
        withAnimation(reduceMotion ? nil : .timingCurve(0.4, 0, 0.2, 1, duration: 0.42)) {
            controlsHidden.toggle()
        }
    }

    private func clock(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0, seconds < Double(Int32.max) else { return "0:00" }
        let value = Int(seconds)
        return String(format: "%d:%02d", value / 60, value % 60)
    }
}

/// Port of DEVANAGARI_ROMAJI_MAP and romanizeHindi from Android LyricsUtils.kt.
private enum HindiRomanizer {
    private static let map: [String: String] = [
        "अ": "a", "आ": "aa", "इ": "i", "ई": "ee", "उ": "u", "ऊ": "oo",
        "ऋ": "ri", "ए": "e", "ऐ": "ai", "ओ": "o", "औ": "au",
        "क": "k", "ख": "kh", "ग": "g", "घ": "gh", "ङ": "ng",
        "च": "ch", "छ": "chh", "ज": "j", "झ": "jh", "ञ": "ny",
        "ट": "t", "ठ": "th", "ड": "d", "ढ": "dh", "ण": "n",
        "त": "t", "थ": "th", "द": "d", "ध": "dh", "न": "n",
        "प": "p", "फ": "ph", "ब": "b", "भ": "bh", "म": "m",
        "य": "y", "र": "r", "ल": "l", "व": "v",
        "श": "sh", "ष": "sh", "स": "s", "ह": "h",
        "क्ष": "ksh", "त्र": "tr", "ज्ञ": "gy", "श्र": "shr",
        "ा": "aa", "ि": "i", "ी": "ee", "ु": "u", "ू": "oo",
        "ृ": "ri", "े": "e", "ै": "ai", "ो": "o", "ौ": "au",
        "ं": "n", "ः": "h", "ँ": "n", "़": "", "्": "",
        "०": "0", "१": "1", "२": "2", "३": "3", "४": "4",
        "५": "5", "६": "6", "७": "7", "८": "8", "९": "9",
        "ॐ": "Om", "ऽ": "",
        "क़": "q", "ख़": "kh", "ग़": "g", "ज़": "z", "ड़": "r", "ढ़": "rh", "फ़": "f", "य़": "y",
        "क\u{093C}": "q", "ख\u{093C}": "kh", "ग\u{093C}": "g", "ज\u{093C}": "z",
        "ड\u{093C}": "r", "ढ\u{093C}": "rh", "फ\u{093C}": "f", "य\u{093C}": "y",
    ]

    static func romanizeIfDevanagari(_ text: String) -> String? {
        guard text.unicodeScalars.contains(where: { (0x0900...0x097F).contains($0.value) }) else {
            return nil
        }
        let scalars = Array(text.unicodeScalars)
        var result = ""
        result.reserveCapacity(scalars.count * 2)
        var index = 0
        while index < scalars.count {
            if index + 1 < scalars.count {
                let two = String(scalars[index]) + String(scalars[index + 1])
                if let mapped = map[two] {
                    result += mapped
                    index += 2
                    continue
                }
            }
            let one = String(scalars[index])
            result += map[one] ?? one
            index += 1
        }
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
