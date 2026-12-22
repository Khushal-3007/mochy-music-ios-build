import SwiftUI

/// The synced-lyrics page, matching the Android lyrics geometry, bilingual readings, edge-to-edge
/// backdrop, stacked trailing action controls, and bottom next-song deck.
struct RecordingLyricsPage: View {
    @EnvironmentObject private var player: Player
    @EnvironmentObject private var playbackClock: PlaybackClock
    @EnvironmentObject private var library: Library
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @AppStorage("recording.lyrics.romanizeAsMain") private var romanizeAsMain = true

    let track: Track
    let lyrics: Lyrics
    let raw: String
    let loading: Bool
    let timingOffset: Double
    let retry: () -> Void
    var safeArea: EdgeInsets = EdgeInsets()
    let cover: Namespace.ID
    let back: () -> Void
    let options: () -> Void
    let openQueue: () -> Void

    @State private var controlsHidden = false
    @State private var following = true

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

    private var time: Double { playbackClock.position - timingOffset }
    private var active: Int? { lyrics.activeIndex(at: time) }
    private var liked: Bool { library.data.liked.contains(track.id) }

    var body: some View {
        VStack(spacing: 0) {
            header
            ZStack(alignment: .bottom) {
                content
                controls
                    .opacity(controlsHidden ? 0 : 1)
                    .offset(y: controlsHidden ? 72 : 0)
                    .allowsHitTesting(!controlsHidden)
                    .accessibilityHidden(controlsHidden)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityIdentifier("rebuild-lyrics-page")
        .onChange(of: player.currentOccurrenceID) { _, _ in following = true }
    }

    // MARK: header

    private var header: some View {
        HStack(spacing: 16) {
            Button(action: back) {
                RecordingArt(url: track.artwork, fileName: track.filename, pixels: 220, fallbackTitle: track.title, track: track)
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
                        .font(.system(size: 13))
                        .foregroundStyle(.white.opacity(0.68))
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            Button(action: toggleImmersive) {
                Image(systemName: controlsHidden ? "chevron.up" : "chevron.down")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.76))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }.buttonStyle(.plain)
                .accessibilityLabel(controlsHidden ? "Show playback controls" : "Hide playback controls")
                .accessibilityIdentifier("musicx-lyrics-immersive")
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
                VStack(alignment: .leading, spacing: 12) {
                    if let text = raw.nonEmpty {
                        Text("Unsynced lyrics").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        Text(text).font(.system(size: 26, weight: .bold))
                    } else {
                        Text("No lyrics available").font(.system(size: 26, weight: .bold))
                        if track.source != .local {
                            Button("Retry lyrics", systemImage: "arrow.clockwise", action: retry)
                                .font(.subheadline.weight(.semibold))
                                .frame(minHeight: 44)
                                .buttonStyle(.bordered)
                        }
                    }
                }
                .padding(.horizontal, 32)
                .padding(.top, 30)
                .padding(.bottom, controlsHidden ? 84 : 272)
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
                VStack(spacing: 0) {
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
                        .id("musicx-lyrics-intro")
                    }
                    ForEach(lyrics.lines) { line in
                        Button {
                            guard let target = seekTarget(for: line), player.track?.id == track.id else { return }
                            following = true
                            player.seek(target)
                        } label: {
                            row(line).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(PlaybackDuration.valid(player.duration) == nil)
                        .accessibilityAddTraits(line.id == active ? .isSelected : [])
                        .accessibilityHint(seekTarget(for: line).map { "Seek to " + clock($0) } ?? "Duration unavailable")
                        .accessibilityIdentifier("musicx-lyric-line-\(line.id)")
                        .id(line.id)
                    }
                }
                .padding(.horizontal, 32)
                .padding(.top, 36)
                Color.clear.frame(height: controlsHidden ? max(84, safeArea.bottom + 54) : 250)
                    .contentShape(Rectangle())
                    .onTapGesture(perform: toggleImmersive)
                    .accessibilityHidden(true)
                }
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
            .simultaneousGesture(DragGesture(minimumDistance: 12).onChanged { value in
                if abs(value.translation.height) > abs(value.translation.width) { following = false }
            })
            .overlay(alignment: .topTrailing) {
                if !following {
                    Button {
                        following = true
                    } label: {
                        Label("Follow playback", systemImage: "scope")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 12).frame(height: 44)
                            .background(.regularMaterial, in: Capsule())
                    }.buttonStyle(.plain)
                        .padding(.trailing, 24).padding(.top, 5)
                        .accessibilityIdentifier("musicx-lyrics-follow")
                }
            }
            .onChange(of: active, initial: true) { _, _ in
                if following { follow(reader) }
            }
            .onChange(of: following) { _, value in
                if value { follow(reader) }
            }
            .onChange(of: player.currentOccurrenceID) { _, _ in
                if following { follow(reader) }
            }
        }
    }

    private func seekTarget(for line: LyricLine) -> Double? {
        guard let duration = PlaybackDuration.valid(player.duration),
              (line.seconds + timingOffset).isFinite else { return nil }
        return min(duration, max(0, line.seconds + timingOffset))
    }

    private func follow(_ reader: ScrollViewProxy) {
        withAnimation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.91)) {
            if let active { reader.scrollTo(active, anchor: UnitPoint(x: 0.5, y: 0.14)) }
            else { reader.scrollTo("musicx-lyrics-intro", anchor: .top) }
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
        .blur(radius: reduceMotion || contrast == .increased ? 0 : appearance.blur)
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
                    circle(liked ? "heart.fill" : "heart", label: liked ? "Unlike" : "Like", active: liked, action: toggleLike)
                }
            }
            .padding(.horizontal, 24)

            seekLine.padding(.horizontal, 24).padding(.top, 3)
            transport.padding(.top, 21)
            nextCard.padding(.top, 32)
        }
        .foregroundStyle(.white)
    }

    private var nextPresentation: (heading: String, detail: String, track: Track?) {
        if player.repeatMode == .one {
            return ("On repeat", track.title, track)
        }
        if player.shuffle && player.queue.count > 1 {
            return ("Shuffle is on", "Open queue to choose a song", nil)
        }
        let next: Track?
        if let index = player.index, player.queue.indices.contains(index + 1) {
            next = player.queue[index + 1]
        } else if player.repeatMode == .all {
            next = player.queue.first
        } else {
            next = nil
        }
        if let next {
            return ("Next Song", next.artist.isEmpty ? next.title : next.title + " - " + next.artist, next)
        }
        if player.autoplay && track.source != .local {
            return ("Autoplay is on", "A song will be selected if available", nil)
        }
        return ("End of queue", "Open queue", nil)
    }

    private var nextCard: some View {
        let next = nextPresentation
        let shape = RoundedRectangle(cornerRadius: 20)
        return Button(action: openQueue) {
            HStack(spacing: 10) {
                if let item = next.track {
                    RecordingArt(url: item.artwork, fileName: item.filename, pixels: 160, fallbackTitle: item.title, track: item)
                        .frame(width: 28, height: 28)
                        .clipShape(.rect(cornerRadius: 8))
                } else {
                    Image(systemName: "music.note.list").frame(width: 28, height: 28)
                        .foregroundStyle(.white.opacity(0.68))
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(next.heading)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.white.opacity(0.54))
                    Text(next.detail)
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
        .accessibilityLabel(next.heading + ", " + next.detail)
        .accessibilityHint("Open queue")
        .accessibilityIdentifier("musicx-lyrics-next-card")
    }

    private var seekLine: some View {
        RecordingSeekLine(barIdentifier: "musicx-lyrics-seek", elapsedIdentifier: "musicx-lyrics-elapsed", spacing: 5)
    }

    private var transport: some View {
        HStack(spacing: 48) {
            Button { player.previous() } label: {
                Image(systemName: "backward.fill").frame(minWidth: 44, minHeight: 44)
            }
            .accessibilityLabel("Previous track")
            Button { player.toggle() } label: {
                MusicXTransportImage().frame(minWidth: 54, minHeight: 44)
            }
            .accessibilityLabel(player.wantsPlay ? "Pause" : "Play")
            .accessibilityValue(player.transportStatus)
            .accessibilityIdentifier("rebuild-lyrics-transport")
            Button { player.next() } label: {
                Image(systemName: "forward.fill").frame(minWidth: 44, minHeight: 44)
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
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(active ? .isSelected : [])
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
