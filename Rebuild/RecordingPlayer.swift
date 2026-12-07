import SwiftUI

struct RecordingPlayer: View {
    private enum Style: String, CaseIterable { case flagship = "Flagship", turntable = "Turntable", cover = "Cover" }
    @EnvironmentObject private var player: Player
    @EnvironmentObject private var library: Library
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("recording.player.layout") private var style = Style.flagship
    @State private var showingLyrics = false
    @State private var showingOptions = false
    @State private var showingQueue = false
    @State private var showingStyles = false
    @State private var showingTimer = false
    @State private var timingOffset: Double = 0
    @State private var lyricText = ""
    @State private var readingLyrics = true
    @State private var sheetDrag: CGFloat = 0
    @State private var scrub: Double?
    @State private var heart = false
    let track: Track
    let coverMotion: Namespace.ID
    let close: () -> Void

    var body: some View {
        GeometryReader { viewport in
            let width = viewport.size.width
            let height = viewport.size.height
            ZStack {
                playerBackdrop
                VStack(spacing: 0) {
                    if showingLyrics || style != .flagship { grabber }
                    if showingLyrics {
                        lyricsLayout
                    } else {
                        if style == .flagship {
                            cover(width: width, height: min(width * 1.30, height * 0.59))
                                .overlay(alignment: .top) { grabber }
                        } else {
                            cover(width: width, height: min(width * 1.15, height * 0.56))
                        }
                        trackInfo
                        seekLine
                        Spacer(minLength: 14)
                        transport
                        Spacer(minLength: 14)
                        HStack {
                            Button("Lyrics", systemImage: "text.alignleft") { toLyrics(true) }
                            Spacer()
                            Button("Queue", systemImage: "list.bullet") { showingQueue = true }
                        }
                        .font(.system(size: 14, weight: .semibold))
                        .buttonStyle(.plain).padding(.horizontal, 24).padding(.bottom, 15)
                    }
                }
                if showingOptions { options }
                if heart {
                    Image(systemName: "heart.fill")
                        .font(.system(size: 68, weight: .bold)).foregroundStyle(.pink)
                        .shadow(color: .pink, radius: 20)
                        .transition(.scale.combined(with: .opacity))
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipShape(.rect(cornerRadius: sheetDrag > 0 ? 28 : 0))
            .offset(y: max(0, sheetDrag))
            .simultaneousGesture(DragGesture(minimumDistance: 32).onChanged { value in
                if !showingLyrics, value.startLocation.y <= 100, value.translation.height > 0,
                   abs(value.translation.height) > abs(value.translation.width) { sheetDrag = value.translation.height }
            }.onEnded { value in
                if sheetDrag > 100 || (sheetDrag > 30 && value.predictedEndTranslation.height > 180) { close() }
                withAnimation(reduceMotion ? nil : .spring(response: 0.36, dampingFraction: 0.78)) { sheetDrag = 0 }
            })
        }
        .frame(maxHeight: .infinity)
        .background(Color.black)
        .task(id: track.id) {
            timingOffset = library.data.lyricOffsets?[track.id] ?? 0
            lyricText = library.data.lyrics[track.id] ?? ""
            readingLyrics = lyricText.isEmpty
            guard lyricText.isEmpty, track.source != .local else { readingLyrics = false; return }
            let result = await Catalog.lyrics(for: track)
            guard !Task.isCancelled else { return }
            if let result {
                lyricText = result.text
                library.storeLyrics(result.text, source: result.source, attribution: result.attribution, trackID: track.id)
            }
            readingLyrics = false
        }
        .sheet(isPresented: $showingQueue) { queue }
        .sheet(isPresented: $showingStyles) { stylePicker }
        .sheet(isPresented: $showingTimer) { timer }
    }

    private var grabber: some View {
        Button {
            if showingLyrics { toLyrics(false) } else { close() }
        } label: {
            Capsule().fill(.white.opacity(0.54)).frame(width: 88, height: 4)
                .frame(maxWidth: .infinity).frame(height: 28).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel("Close player")
    }

    private var playerBackdrop: some View {
        RecordingArt(url: track.artwork, fileName: track.filename, pixels: 320)
            .scaleEffect(1.25).blur(radius: 45)
            .overlay {
                LinearGradient(colors: [.black.opacity(0.12), .black.opacity(0.30), .black.opacity(0.45)],
                               startPoint: .top, endPoint: .bottom)
            }
            .ignoresSafeArea()
    }

    private func cover(width: CGFloat, height: CGFloat) -> some View {
        ZStack {
            if style == .turntable {
                ZStack(alignment: .topTrailing) {
                    TimelineView(.animation(paused: !player.playing || reduceMotion)) { _ in
                        let angle = reduceMotion ? 0 : (player.position.truncatingRemainder(dividingBy: 1.8) / 1.8) * 360
                        let size = min(width * 0.84, height * 0.89)
                        ZStack {
                            Circle().fill(Color(white: 0.045))
                            ForEach(0..<13) { ring in
                                Circle().strokeBorder(.white.opacity(0.05), lineWidth: 1)
                                    .padding(CGFloat(7 + ring * 4))
                            }
                            RecordingArt(url: track.artwork, fileName: track.filename, pixels: 700)
                                .frame(width: size * 0.59, height: size * 0.59).clipShape(Circle())
                            Circle().fill(.black).frame(width: 6, height: 6)
                        }
                        .frame(width: size, height: size).rotationEffect(.degrees(angle))
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                    }
                    Capsule().fill(.linearGradient(colors: [.white, .gray], startPoint: .leading, endPoint: .trailing))
                        .frame(width: 5, height: height * 0.52)
                        .rotationEffect(.degrees(24), anchor: .top)
                        .padding(.trailing, 36).padding(.top, 14)
                        .allowsHitTesting(false)
                }.padding(.leading, 12)
            } else {
                RecordingArt(url: track.artwork, fileName: track.filename, pixels: 1300)
                    .matchedGeometryEffect(id: "currentCover", in: coverMotion)
                    .frame(width: width, height: height)
                    .clipShape(.rect(bottomLeadingRadius: style == .cover ? 55 : 0, bottomTrailingRadius: style == .cover ? 55 : 0))
                    .mask {
                        LinearGradient(stops: [.init(color: .black, location: 0.78), .init(color: .clear, location: 1)],
                                       startPoint: .top, endPoint: .bottom)
                    }
            }
        }
        .frame(width: width, height: height)
        .onLongPressGesture { showingStyles = true }
        .gesture(DragGesture(minimumDistance: 24).onEnded { value in
            guard abs(value.translation.width) > abs(value.translation.height) else {
                if value.translation.height < -40 { toLyrics(true) }
                return
            }
            if value.translation.width < -35 { player.next() }
            else if value.translation.width > 35 { player.previous() }
        })
        .accessibilityIdentifier("rebuild-player-cover")
    }

    private var trackInfo: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Text(track.title).font(.system(size: 20, weight: .bold)).tracking(-0.9).lineLimit(1)
                        .accessibilityIdentifier("rebuild-track-title")
                    if let codec = player.streamCodec {
                        Text(codec).font(.system(size: 8, weight: .semibold))
                            .padding(.horizontal, 4).padding(.vertical, 2)
                            .overlay { Capsule().strokeBorder(.white.opacity(0.5)) }
                    }
                }
                Text(track.artist).font(.system(size: 13)).foregroundStyle(.white.opacity(0.71)).lineLimit(1)
            }
            Spacer(minLength: 0)
            circle(library.data.liked.contains(track.id) ? "heart.fill" : "heart", label: "Like", action: toggleLike)
            circle("chevron.up", label: "Playback options") { showingOptions = true }
        }.padding(.horizontal, 23).padding(.vertical, 8)
    }

    private var seekLine: some View {
        VStack(spacing: 3) {
            if style == .flagship { flagshipSeek } else { Slider(value: Binding(get: { scrub ?? min(player.position, max(1, player.duration)) },
                                  set: { scrub = $0 }),
                   in: 0...max(1, player.duration)) { editing in
                if !editing, let scrub {
                    player.seek(scrub)
                    self.scrub = nil
                }
            }
            .accessibilityLabel("Playback position")
            .tint(.white) }
            HStack {
                Text(clock(scrub ?? player.position))
                Spacer()
                Text(clock(player.duration))
            }.font(.system(size: 11, weight: .medium).monospacedDigit())
                .foregroundStyle(.white.opacity(0.72))
        }.padding(.horizontal, 23)
    }

    private var flagshipSeek: some View {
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
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: player.seek(player.position + 5)
            case .decrement: player.seek(player.position - 5)
            @unknown default: break
            }
        }
    }

    private var transport: some View {
        HStack(spacing: 48) {
            Button { player.previous() } label: { Image(systemName: "backward.fill") }.accessibilityLabel("Previous track")
            Button { player.toggle() } label: { Image(systemName: player.playing ? "pause.fill" : "play.fill") }
                .accessibilityLabel(player.playing ? "Pause" : "Play")
                .accessibilityIdentifier("rebuild-player-transport")
            Button { player.next() } label: { Image(systemName: "forward.fill") }.accessibilityLabel("Next track")
        }
        .font(.system(size: 39, weight: .black))
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private var lyricsLayout: some View {
        HStack(spacing: 14) {
            Button { toLyrics(false) } label: {
                HStack(spacing: 14) {
                    RecordingArt(url: track.artwork, fileName: track.filename, pixels: 230)
                        .frame(width: 54, height: 54).clipShape(.rect(cornerRadius: 10))
                    VStack(alignment: .leading, spacing: 5) {
                        Text(track.title).font(.system(size: 16, weight: .bold)).lineLimit(1)
                        Text(track.artist).font(.system(size: 12)).foregroundStyle(.white.opacity(0.67)).lineLimit(1)
                    }
                }
            }.buttonStyle(.plain).accessibilityLabel("Back to cover")
            Spacer()
            Menu {
                Button("Lyrics earlier by 0.25 s") { adjustLyrics(-0.25) }
                Button("Lyrics later by 0.25 s") { adjustLyrics(0.25) }
                Button("Reset timing") { adjustLyrics(-timingOffset) }
            } label: { Image(systemName: "ellipsis").frame(width: 32, height: 32) }
                .foregroundStyle(.white.opacity(0.50))
                .accessibilityLabel("Lyrics options")
        }.padding(.horizontal, 28)
         .padding(.bottom, 20)
        if readingLyrics {
            Spacer()
            ProgressView("Loading lyrics")
            Spacer()
        } else {
            let lyrics = Lyrics(lyricText)
            if lyrics.lines.isEmpty {
                ScrollView {
                    Text(lyricText.nonEmpty ?? "No lyrics available")
                        .font(.system(size: 24, weight: .bold)).padding(25)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }.frame(maxHeight: .infinity)
            } else {
                RecordingTimedLyrics(lyrics: lyrics, time: max(0, player.position - timingOffset)) { time in
                    player.seek(time + timingOffset)
                }
            }
        }
        VStack(spacing: 14) {
            seekLine
            transport
        }
        .foregroundStyle(.white)
        .opacity(0.43)
        .padding(.bottom, 18)
    }

    private var options: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.48).ignoresSafeArea().onTapGesture { showingOptions = false }
            VStack(alignment: .leading, spacing: 9) {
                option(player.shuffle ? "Shuffle on" : "Shuffle", icon: "shuffle") { player.shuffle.toggle() }
                option("Styles", icon: "rectangle.stack") { showingStyles = true }
                option("Sleep timer", icon: "moon") { showingTimer = true }
                option("Repeat: " + player.repeatMode.rawValue, icon: "repeat") {
                    switch player.repeatMode {
                    case .off: player.repeatMode = .all
                    case .all: player.repeatMode = .one
                    case .one: player.repeatMode = .off
                    }
                }
            }.padding(18).frame(maxWidth: 550).background(.regularMaterial, in: .rect(cornerRadius: 23))
                .padding(.horizontal, 20).padding(.bottom, 10)
        }
        VStack(spacing: 14) {
            seekLine
            transport
        }
        .foregroundStyle(.white)
        .opacity(0.43)
        .padding(.bottom, 18)
    }

    private func option(_ text: String, icon: String, action: @escaping () -> Void) -> some View {
        Button {
            showingOptions = false
            action()
        } label: {
            Label(text, systemImage: icon).frame(maxWidth: .infinity, alignment: .leading).padding(12)
                .background(.white.opacity(0.09), in: .rect(cornerRadius: 13))
        }.buttonStyle(.plain)
    }

    private var queue: some View {
        NavigationStack {
            List {
                ForEach(Array(player.queue.enumerated()), id: \.offset) { index, item in
                    Button { player.select(index) } label: {
                        HStack {
                            RecordingTrackLabel(track: item)
                            if player.index == index { Image(systemName: "speaker.wave.2.fill") }
                        }
                    }.buttonStyle(.plain)
                    .swipeActions { Button("Remove", role: .destructive) { player.remove(at: IndexSet(integer: index)) } }
                }
            }.navigationTitle("Queue")
                .toolbar { Button("Done") { showingQueue = false } }
        }.presentationDetents([.medium, .large])
    }

    private var stylePicker: some View {
        NavigationStack {
            ScrollView(.horizontal) {
                HStack(spacing: 13) {
                    ForEach(Style.allCases, id: \.self) { choice in
                        Button {
                            style = choice
                            showingStyles = false
                        } label: {
                            VStack(spacing: 13) {
                                Image(systemName: choice == .turntable ? "record.circle.fill" : "music.note")
                                    .font(.system(size: 60)).frame(width: 190, height: 190)
                                    .background(.black.opacity(0.18), in: .rect(cornerRadius: 20))
                                Text(choice.rawValue).font(.headline)
                                Text(style == choice ? "Selected" : "Set").font(.subheadline)
                            }.padding(13).recordingPanel()
                        }.buttonStyle(.plain)
                    }
                }.padding(20)
            }.navigationTitle("Styles")
                .toolbar { Button("Done") { showingStyles = false } }
        }.presentationDetents([.medium, .large])
    }

    private var timer: some View {
        NavigationStack {
            List {
                ForEach([5, 15, 30, 60], id: \.self) { minutes in
                    Button("\(minutes) minutes") {
                        player.setSleepTimer(seconds: Double(minutes * 60))
                        showingTimer = false
                    }
                }
                Button("End of song") { player.setSleepAtSongEnd(true); showingTimer = false }
                Button("Cancel timer", role: .destructive) { player.clearSleepTimer(); showingTimer = false }
            }.navigationTitle("Sleep timer")
                .toolbar { Button("Done") { showingTimer = false } }
        }.presentationDetents([.medium, .large])
    }

    private func circle(_ icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 13, weight: .semibold))
                .frame(width: 38, height: 38).background(.white.opacity(0.11), in: Circle())
        }.buttonStyle(.plain).accessibilityLabel(label)
    }

    private func toggleLike() {
        let adding = !library.data.liked.contains(track.id)
        library.change { $0.like(track) }
        guard adding, !reduceMotion else { return }
        withAnimation(.spring(response: 0.37, dampingFraction: 0.46)) { heart = true }
        Task {
            try? await Task.sleep(for: .milliseconds(620))
            withAnimation(.easeOut(duration: 0.25)) { heart = false }
        }
        VStack(spacing: 14) {
            seekLine
            transport
        }
        .foregroundStyle(.white)
        .opacity(0.43)
        .padding(.bottom, 18)
    }

    private func toLyrics(_ active: Bool) {
        withAnimation(reduceMotion ? nil : .spring(response: 0.48, dampingFraction: 0.84)) { showingLyrics = active }
    }

    private func adjustLyrics(_ amount: Double) {
        timingOffset += amount
        library.change {
            var adjustments = $0.lyricOffsets ?? [:]
            adjustments[track.id] = timingOffset
            $0.lyricOffsets = adjustments
        }
        VStack(spacing: 14) {
            seekLine
            transport
        }
        .foregroundStyle(.white)
        .opacity(0.43)
        .padding(.bottom, 18)
    }

    private func clock(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0, seconds < Double(Int32.max) else { return "0:00" }
        let value = Int(seconds)
        return String(format: "%d:%02d", value / 60, value % 60)
    }
}

struct RecordingTimedLyrics: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let lyrics: Lyrics
    let time: Double
    let seek: (Double) -> Void

    var body: some View {
        let active = lyrics.activeIndex(at: time)
        ScrollViewReader { reader in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 30) {
                    if active == nil {
                        HStack(spacing: 7) {
                            ForEach(0..<3) { dot in
                                Circle().fill(.white.opacity(0.37 + Double(dot) * 0.17)).frame(width: 7, height: 7)
                            }
                        }.accessibilityLabel("Instrumental introduction")
                    }
                    ForEach(lyrics.lines) { line in
                        Button { seek(line.seconds) } label: {
                            lineText(line, current: active == line.id)
                                .font(.system(size: line.background ? 20 : 29, weight: .bold)).tracking(-1.07)
                                .blur(radius: active == line.id ? 0 : 1.1)
                                .multilineTextAlignment(.leading)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .buttonStyle(.plain)
                        .id(line.id)
                    }
                }.padding(.horizontal, 28).padding(.top, 64).padding(.bottom, 95)
            }
            .scrollIndicators(.hidden)
            .mask { LinearGradient(stops: [.init(color: .white, location: 0.71), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom) }
            .onChange(of: active, initial: true) { _, id in
                if let id {
                    withAnimation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.91)) {
                        reader.scrollTo(id, anchor: UnitPoint(x: 0.5, y: 0.31))
                    }
                }
            }
        }
        VStack(spacing: 14) {
            seekLine
            transport
        }
        .foregroundStyle(.white)
        .opacity(0.43)
        .padding(.bottom, 18)
    }

    private func lineText(_ line: LyricLine, current: Bool) -> Text {
        if current, !line.words.isEmpty {
            return line.words.reduce(Text("")) { text, word in
                text + Text(word.text).foregroundColor(.white.opacity(time >= word.start ? 1 : 0.46))
            }
        }
        return Text(line.text).foregroundColor(.white.opacity(current ? 1 : 0.29))
    }
}
