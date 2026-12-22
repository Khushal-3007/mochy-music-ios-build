import SwiftUI

private let ink = Color(red: 0.16, green: 0.14, blue: 0.43)

struct VeloraMix: Identifiable {
    let id: String
    let title: String
    let tracks: [Track]
    var cover: URL? = nil
    var remote: CatalogCollection? = nil
    var art: URL? { cover ?? tracks.first?.artwork }
}

@MainActor final class VeloraFeed: ObservableObject {
    @Published var picks: [VeloraMix] = []
    @Published var busy = false
    @Published var failure: String?
    @Published var selection: VeloraMix?
    private var resolved: [String: [Track]] = [:]
    private let cacheKey = "mochy.discovery.catalog.v1"

    init() {
        if let data = UserDefaults.standard.data(forKey: cacheKey),
           let shelves = try? JSONDecoder().decode([CatalogShelf].self, from: data) {
            picks = Self.mixes(from: shelves)
        }
    }

    private static func mixes(from shelves: [CatalogShelf]) -> [VeloraMix] {
        var seen = Set<String>()
        var result: [VeloraMix] = []
        for shelf in shelves {
            let songs = shelf.entries.compactMap(\.track)
            if !songs.isEmpty {
                result.append(VeloraMix(id: "shelf-\(shelf.id)", title: shelf.title, tracks: songs))
            }
            for case let .collection(collection) in shelf.entries
                where collection.filter != .artists && seen.insert(collection.id).inserted {
                result.append(VeloraMix(id: collection.id, title: collection.title, tracks: [],
                                        cover: collection.artwork, remote: collection))
            }
        }
        return result
    }

    func tracks(for mix: VeloraMix) async throws -> [Track] {
        guard let remote = mix.remote else { return mix.tracks }
        if let cached = resolved[mix.id] { return cached }
        let page = try await Catalog.browsePage(remote)
        try Task.checkCancellation()
        var seen = Set<String>()
        let songs = (page.entries + page.sections.flatMap(\.entries)).compactMap(\.track)
            .filter { seen.insert($0.id).inserted }
        if !songs.isEmpty { resolved[mix.id] = songs }
        return songs
    }

    func load(_ library: Library) async {
        guard !busy else { return }
        busy = true
        failure = nil
        defer { busy = false }
        do {
            #if DEBUG
            if ProcessInfo.processInfo.environment["VELORA_TEST"] == "1" {
                picks = []
                let tracks = try await RecordingPlaybackFixture.homeTracks(library: library)
                picks = tracks.indices.map { i in
                    VeloraMix(id: tracks[i].id, title: tracks[i].title, tracks: Array(tracks[i...] + tracks[..<i]))
                }
                return
            }
            #endif
            var shelves = (try? await Catalog.discovery(explore: false)) ?? []
            if shelves.isEmpty { shelves = try await Catalog.discovery(explore: true) }
            let result = Self.mixes(from: shelves)
            if result.isEmpty { throw MusicError.noStream }
            guard !Task.isCancelled else { return }
            resolved = resolved.filter { key, _ in result.contains { $0.id == key } }
            picks = result
            if let data = try? JSONEncoder().encode(shelves) {
                UserDefaults.standard.set(data, forKey: cacheKey)
            }
        } catch {
            if !Task.isCancelled { failure = error.localizedDescription }
        }
    }
}

private struct VeloraCover: View {
    let song: Track?
    let cover: URL?
    let title: String

    var body: some View {
        RecordingArt(url: cover, fileName: song?.filename, pixels: 800, fallbackTitle: title, track: song)
    }
}

private struct Sleeve: View {
    var mix: VeloraMix
    var body: some View {
        VeloraCover(song: mix.tracks.first, cover: mix.art, title: mix.title)
    }
}

private struct Masthead: View {
    let back: Bool
    let leading: () -> Void
    let trailing: () -> Void
    var body: some View {
        ZStack {
            Text("Music X").font(.system(size: 30, weight: .heavy, design: .rounded))
                .tracking(-2).foregroundStyle(ink)
            HStack {
                icon(back ? "arrow.left" : "person.crop.circle.fill", back ? "Back" : "Profile", leading)
                Spacer()
                icon(back ? "sparkles" : "rectangle.stack", back ? "Shuffle" : "Browse mixes", trailing)
            }
        }.padding(.horizontal, 16).padding(.vertical, 8)
    }
    private func icon(_ symbol: String, _ name: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 21)).frame(width: 46, height: 46)
                .background(Color(white: 0.965), in: Circle())

        }.accessibilityLabel(name)
    }
}

struct VeloraHome: View {
    @EnvironmentObject var feed: VeloraFeed
    @EnvironmentObject var library: Library
    @EnvironmentObject var player: Player
    @State private var starting: String?
    @State private var playTask: Task<Void, Never>?
    let profile: () -> Void
    let browseLibrary: () -> Void
    let browseSearch: () -> Void
    let open: (VeloraMix) -> Void
    @State private var releases = false
    private var mixes: [VeloraMix] {
        let local = library.data.playlists.map { list in
            VeloraMix(id: list.id.uuidString, title: list.name, tracks: list.tracks.compactMap { library.data.tracks[$0] })
        }
        let saved = library.data.saved.compactMap { library.data.tracks[$0] }
        let savedMix = saved.isEmpty ? [] : [VeloraMix(id: "saved", title: "Saved songs", tracks: saved)]
        return feed.picks + savedMix + local
    }
    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width
            let items = mixes
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Masthead(back: false, leading: profile) { releases = true }
                    if items.isEmpty {
                        if feed.busy {
                            loadingCards(width: w)
                        } else {
                            ContentUnavailableView {
                                Label(feed.failure == nil ? "Discover music" : "Music unavailable", systemImage: "music.note")
                            } description: {
                                Text(feed.failure == nil ? "Refresh to discover mixes, or find music in Search." : "Check your connection and try again. Your library is still available.")
                            } actions: {
                                VStack(spacing: 12) {
                                    Button("Retry") { Task { await feed.load(library) } }
                                        .buttonStyle(.borderedProminent)
                                    HStack {
                                        Button("Library", action: browseLibrary)
                                        Button("Search", action: browseSearch)
                                    }.buttonStyle(.bordered)
                                }
                                .tint(ink)
                            }
                        }
                    } else {
                        if let failure = feed.failure {
                            Button { Task { await feed.load(library) } } label: {
                                Label("Showing saved discovery. Retry refresh", systemImage: "arrow.clockwise").font(.footnote)
                            }.padding(.horizontal, 16).accessibilityHint(failure)
                        }
                        rail(Array(items.prefix(3)), width: w * 0.69, interactive: true) { mix in
                            featuredCard(mix, height: w * 0.375)
                        }
                        if items.count > 3 {
                            heading("Explore mixes")
                            rail(Array(items.dropFirst(3).prefix(10)), width: w * 0.45) { mix in
                                VStack(spacing: 4) {
                                    ZStack {
                                        Sleeve(mix: mix).frame(width: w * 0.28, height: w * 0.28).clipShape(Circle())
                                        ForEach(Array(mix.tracks.prefix(3).enumerated()), id: \.offset) { i, song in
                                            VeloraCover(song: song, cover: song.artwork, title: song.title).frame(width: 26, height: 26).clipShape(Circle())
                                                .shadow(radius: 4).offset(x: i == 0 ? -52 : 50, y: i == 0 ? 28 : CGFloat(i * 32 - 70))
                                        }
                                    }.padding(.top, 12)

                                    Text(mix.title).font(.headline)
                                    Text(mix.remote?.detail.nonEmpty ?? mix.tracks.first?.artist.nonEmpty ?? "\(mix.tracks.count) tracks").font(.caption2).foregroundStyle(.secondary)
                                }.lineLimit(2).padding(.horizontal, 10).padding(.bottom, 14).frame(maxWidth: .infinity)
                                    .background(Color(white: 0.975), in: .rect(cornerRadius: 30))
                                    .shadow(color: .black.opacity(0.08), radius: 10, y: 7)
                            }
                        }
                        if !library.data.history.isEmpty {
                            heading("Recently played")
                            let recent = library.data.history.reversed().compactMap { library.data.tracks[$0.trackID] }
                            let tracks = Array(recent.prefix(12))
                            ScrollView(.horizontal) {
                                HStack(spacing: 12) {
                                    ForEach(Array(tracks.enumerated()), id: \.offset) { _, track in
                                        Button { player.startRadio(track) } label: {
                                            VStack(alignment: .leading, spacing: 6) {
                                                VeloraCover(song: track, cover: track.artwork, title: track.title)
                                                    .frame(width: 104, height: 104).clipShape(.rect(cornerRadius: 14))
                                                Text(track.title).font(.caption.bold()).lineLimit(1).frame(width: 104, alignment: .leading)
                                            }
                                        }.buttonStyle(.plain)
                                    }
                                }.padding(.horizontal, 16)
                            }.scrollIndicators(.hidden)
                        }
                        if items.count > 13 {
                            heading("More to explore")
                            rail(Array(items.dropFirst(13)), width: w * 0.45) { mix in
                                Sleeve(mix: mix).frame(height: w * 0.55)
                                    .overlay(alignment: .topLeading) { Text(mix.remote?.filter == .albums ? "Album" : "Playlist").font(.caption2).padding(7).background(.thinMaterial, in: Capsule()).padding(10) }
                                    .clipShape(.rect(cornerRadius: 20))
                            }
                        }
                    }
                    RecordingBottomSpacer()
                }
            }.refreshable { await feed.load(library) }
        }
        .sheet(isPresented: $releases) {
            NavigationStack {
                List(feed.picks) { mix in Button(mix.title) { releases = false; open(mix) } }
                    .navigationTitle("Browse mixes").tint(ink)
            }
        }
    }
    private func featuredCard(_ mix: VeloraMix, height: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            ZStack(alignment: .bottomTrailing) {
                Button { open(mix) } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(mix.remote?.filter == .albums ? "Album" : "Featured mix")
                            .font(.caption).foregroundStyle(.secondary)
                        HStack {
                            Text(mix.title).font(.headline.weight(.bold)).tracking(-0.4).lineLimit(1)
                            Spacer(minLength: 4)
                            Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                        }
                        .frame(minHeight: 44)
                        Sleeve(mix: mix)
                            .frame(height: height)
                            .overlay(LinearGradient(colors: [.black.opacity(0.18), .clear, .black.opacity(0.72)],
                                                    startPoint: .top, endPoint: .bottom))
                            .overlay(alignment: .bottomLeading) {
                                Text(mix.remote?.detail.nonEmpty ?? mix.tracks.prefix(3).compactMap { $0.artist.nonEmpty }.joined(separator: " · ").nonEmpty ?? "\(mix.tracks.count) tracks")
                                    .font(.caption).lineLimit(2).foregroundStyle(.white)
                                    .padding(.leading, 13).padding(.trailing, 70).padding(.bottom, 13)
                            }
                            .clipShape(.rect(cornerRadius: 24))
                            .shadow(color: .black.opacity(0.23), radius: 13, y: 10)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(mix.title)
                .accessibilityHint("Open mix")
                .accessibilityIdentifier("velora-feature-" + mix.id)

                Button { start(mix) } label: {
                    Group {
                        if starting == mix.id { ProgressView().tint(ink) }
                        else { Image(systemName: "play.fill") }
                    }.foregroundStyle(ink)
                        .frame(width: 44, height: 44)
                        .background(Color.white, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Play " + mix.title)
                .padding(13)
            }
        }
    }

    private func loadingCards(width: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            ProgressView("Loading music")
                .font(.subheadline)
                .tint(ink)
                .padding(.horizontal, 16)
            VStack(alignment: .leading, spacing: 8) {
                RoundedRectangle(cornerRadius: 4).fill(.gray.opacity(0.12)).frame(width: 105, height: 13)
                RoundedRectangle(cornerRadius: 4).fill(.gray.opacity(0.15)).frame(width: 160, height: 23)
                RoundedRectangle(cornerRadius: 24).fill(.gray.opacity(0.11)).frame(width: width * 0.69, height: width * 0.375)
            }.padding(.horizontal, 16).accessibilityHidden(true)
            HStack(spacing: 9) {
                ForEach(0..<2) { _ in
                    RoundedRectangle(cornerRadius: 24).fill(.gray.opacity(0.10))
                        .frame(width: width * 0.45, height: width * 0.43)
                }
            }.padding(.horizontal, 16).accessibilityHidden(true)
        }.padding(.top, 8)
    }

    private func start(_ mix: VeloraMix) {
        playTask?.cancel()
        starting = mix.id
        playTask = Task {
            defer { if !Task.isCancelled { starting = nil } }
            do {
                let songs = try await feed.tracks(for: mix)
                try Task.checkCancellation()
                guard let first = songs.first else { throw MusicError.noStream }
                player.start(first, in: songs)
            } catch {
                if !Task.isCancelled { library.error = error.localizedDescription }
            }
        }
    }

    private func heading(_ text: String) -> some View {
        Text(text).font(.subheadline.weight(.semibold)).foregroundStyle(ink).padding(.leading, 16).padding(.top, 22).padding(.bottom, 13)
    }
    private func rail<Card: View>(_ items: [VeloraMix], width: CGFloat, interactive: Bool = false, @ViewBuilder card: @escaping (VeloraMix) -> Card) -> some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 9) {
                ForEach(items) { mix in
                    if interactive {
                        card(mix).frame(width: width)

                    } else {
                        Button { open(mix) } label: { card(mix).frame(width: width) }
                            .buttonStyle(.plain).accessibilityLabel(mix.title).accessibilityIdentifier("velora-mix-" + mix.id)
                    }
                }
            }.scrollTargetLayout().padding(.vertical, 6)
        }.contentMargins(.horizontal, 16).scrollTargetBehavior(CardProximitySnap(stride: width + 9)).scrollIndicators(.hidden)
    }
}

private struct CardProximitySnap: ScrollTargetBehavior {
    let stride: CGFloat
    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        guard context.axes.contains(.horizontal), stride > 0 else { return }
        let x = target.rect.minX
        let nearest = (x / stride).rounded() * stride
        let limit = max(0, context.contentSize.width - context.containerSize.width)
        if abs(nearest - x) <= 24 {
            target.rect.origin.x = min(limit, max(0, nearest))
        }
    }
}

struct VeloraDeck: View {
    @EnvironmentObject var feed: VeloraFeed
    @EnvironmentObject var player: Player
    @State private var songs: [Track] = []
    @State private var index = 0
    @State private var error: String?
    @State private var loading = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var cursor: Double = 0
    @State private var goal: Double = 0
    @State private var velocity: Double = 0
    @State private var settleTask: Task<Void, Never>?
    @State private var gestureResetTask: Task<Void, Never>?
    @State private var motionID = UUID()
    @State private var resolveID = UUID()
    @State private var settledIndex = 0
    @State private var dragOrigin: Double = 0
    @State private var previousX: Double = 0
    @State private var previousTime: Date?
    @State private var dragAxis: DragAxis?
    @GestureState private var gestureActive = false

    private enum DragAxis { case horizontal, vertical }
    let isActive: () -> Bool
    let back: () -> Void
    var mix: VeloraMix? { feed.selection ?? feed.picks.first }
    var chosen: Track? { songs.indices.contains(index) ? songs[index] : nil }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                Masthead(back: true, leading: back) {
                    if let song = songs.randomElement() { player.start(song, in: songs.shuffled()) }
                }
                if let mix {
                    Text("Mix: \(mix.title)").font(.subheadline.weight(.semibold))
                        .accessibilityIdentifier("musicx-deck-mix-title").foregroundStyle(ink)
                        .lineLimit(1).padding(.horizontal, 20).padding(.top, 4)
                }
                if loading || (mix == nil && feed.busy) { ProgressView().padding(60) }
                else if let chosen {
                    fan.padding(.top, 8)
                    Text(chosen.title).font(.title2.bold()).lineLimit(2).accessibilityIdentifier("musicx-deck-focused-track").padding(.horizontal).padding(.top, 8)
                    Text(chosen.artist).font(.subheadline).foregroundStyle(.secondary).padding(.vertical, 5)
                    Text("\(songs.count) tracks").font(.footnote).foregroundStyle(.secondary)
                    HStack(spacing: 0) {
                        Button { step(-1) } label: { Image(systemName: "backward.fill") }.accessibilityLabel("Previous cover")
                        Button {
                            if player.track?.id == chosen.id { player.toggle() } else { player.start(chosen, in: songs) }
                        } label: {
                            Image(systemName: player.track?.id == chosen.id && player.wantsPlay ? "pause.circle" : "play.circle").font(.title2).foregroundStyle(ink)
                        }.accessibilityIdentifier("deck-play")
                        Button { step(1) } label: { Image(systemName: "forward.fill") }.accessibilityLabel("Next cover")
                    }.buttonStyle(DeckButton()).background(Color(white: 0.95), in: Capsule())
                        .shadow(color: .black.opacity(0.12), radius: 6, y: 5).padding(.vertical, 24)
                    ScrollView(.horizontal) {
                        LazyHStack(spacing: 8) {
                            ForEach(songs.indices, id: \.self) { i in
                                Button { settle(at: nearestSlot(for: i), playIfActive: false); player.start(songs[i], in: songs) } label: {
                                    VeloraCover(song: songs[i], cover: songs[i].artwork, title: songs[i].title)
                                        .frame(width: 149, height: 225)
                                        .overlay(alignment: .bottomLeading) {
                                            Text(songs[i].title).font(.caption.bold()).foregroundStyle(.white)
                                                .lineLimit(2).padding(10).frame(maxWidth: .infinity, alignment: .leading)
                                                .background(LinearGradient(colors: [.clear, .black.opacity(0.83)], startPoint: .top, endPoint: .bottom))
                                        }
                                        .clipShape(.rect(cornerRadius: 21))
                                }.accessibilityLabel(songs[i].title)
                            }
                        }.padding(.horizontal, 16)
                    }.scrollIndicators(.hidden)
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Tracks").font(.title2.bold()).foregroundStyle(ink).padding(.vertical, 8)
                        ForEach(songs) { song in
                            RecordingTrackRow(track: song, context: songs)
                        }
                    }.padding(.horizontal, 20).padding(.top, 22)
                } else {
                    ContentUnavailableView("No tracks", systemImage: "music.note", description: Text(error ?? "Choose a playlist on Home."))
                    if error != nil { Button("Retry") { Task { await resolve() } } }
                }
                RecordingBottomSpacer()
            }
        }
        .task(id: mix?.id) { await resolve() }
        .onChange(of: player.track?.id) { _, id in
            if let i = songs.firstIndex(where: { $0.id == id }), i != wrapped(Int(goal.rounded())) {
                if isActive() { settle(at: nearestSlot(for: i), playIfActive: false) }
                else { resetPosition(to: i) }
            }
        }
        .onChange(of: isActive()) { _, active in
            if !active && (settleTask != nil || dragAxis != nil) { reconcilePosition() }
        }
        .onChange(of: gestureActive) { _, active in
            if active {
                gestureResetTask?.cancel()
            } else {
                // A cancelled gesture should restore the previous committed selection.
                let token = motionID
                gestureResetTask?.cancel()
                gestureResetTask = Task { @MainActor in
                    do { try await Task.sleep(for: .milliseconds(32)) } catch { return }
                    guard token == motionID, !gestureActive, dragAxis != nil else { return }
                    reconcilePosition()
                }
            }
        }
        .onDisappear { reconcilePosition() }
    }

    // The same interpolation, velocity filter and critical damping used by
    // Untag (ios/Web/Studio/studio.js, carousel). Artwork and playback stay native.
    private var fan: some View {
        GeometryReader { proxy in
            let fit = max(0.01, min(1, Double(proxy.size.width) / 350))
            let center = Int(cursor.rounded())
            let base = Int(floor(cursor))
            let fraction = cursor - floor(cursor)
            let blend = min(1, max(0, (fraction - 0.34) / 0.32))
            let slots = Array((center - 3)...(center + 3))
                .sorted { abs(Double($0) - cursor) < abs(Double($1) - cursor) }
                .prefix(min(7, songs.count))
            ZStack {
                ForEach(Array(slots), id: \.self) { slot in
                    let delta = Double(slot) - cursor
                    fanCard(slot: slot, fit: fit)
                        .opacity(min(1, max(0, 3 - abs(delta))))
                        .zIndex(slot == (fraction >= 0.66 ? base + 1 : base) ? 40 : (30 - 8 * abs(delta)).rounded())
                        .contentShape(Rectangle())
                        .allowsHitTesting(abs(delta) <= 2.5)
                        .onTapGesture {
                            guard isActive(), dragAxis == nil else { return }
                            if abs(Double(slot) - cursor) > 0.15 {
                                settle(at: Double(slot), playIfActive: true)
                            } else if let chosen {
                                if player.track?.id == chosen.id { player.toggle() }
                                else { player.start(chosen, in: songs) }
                            }
                        }
                }
                if songs.count > 1 && blend > 0 && blend < 1 {
                    fanCard(slot: base + 1, fit: fit)
                        .opacity(blend)
                        .allowsHitTesting(false)
                        .zIndex(50)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .frame(height: 242)
        .contentShape(Rectangle())
        .simultaneousGesture(
            DragGesture(minimumDistance: 5)
                .updating($gestureActive) { _, active, _ in active = true }
                .onChanged(updateDrag)
                .onEnded(finishDrag)
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(chosen?.title ?? "")
        .accessibilityValue("\(index + 1) of \(songs.count)")
        .accessibilityIdentifier("velora-fan")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: step(1)
            case .decrement: step(-1)
            @unknown default: break
            }
        }
    }

    private func fanCard(slot: Int, fit: Double) -> some View {
        let track = songs[wrapped(slot)]
        let delta = Double(slot) - cursor
        let distance = min(3, abs(delta))
        let lower = min(2, Int(floor(distance)))
        let fraction = distance - Double(lower)
        let sizes: [Double] = [184, 151, 124, 106]
        let size = (sizes[lower] * (1 - fraction) + sizes[lower + 1] * fraction) * fit
        return VeloraCover(song: track, cover: track.artwork, title: track.title)
            .frame(width: 192 * fit, height: 192 * fit)
            .clipShape(.rect(cornerRadius: 27))
            .shadow(color: .black.opacity(0.32), radius: 11, y: 10)
            .shadow(color: .black.opacity(0.12), radius: 5, y: 3)
            .scaleEffect(size / (192 * fit))
            .rotationEffect(.degrees(8 * delta - 2.5 * max(0, 1 - distance)))
            .offset(x: 56 * delta * fit, y: (24 * distance - 10) * fit)
    }

    private func wrapped(_ slot: Int) -> Int {
        guard !songs.isEmpty else { return 0 }
        return (slot % songs.count + songs.count) % songs.count
    }

    private func nearestSlot(for index: Int) -> Double {
        guard !songs.isEmpty else { return 0 }
        let count = Double(songs.count)
        return Double(index) + ((cursor - Double(index)) / count).rounded() * count
    }

    private func cancelMotion() {
        motionID = UUID()
        settleTask?.cancel()
        settleTask = nil
        gestureResetTask?.cancel()
        gestureResetTask = nil
    }

    private func reconcilePosition() {
        resetPosition(to: min(settledIndex, max(0, songs.count - 1)))
    }

    private func resetPosition(to index: Int) {
        cancelMotion()
        self.index = index
        settledIndex = index
        cursor = Double(index)
        goal = cursor
        velocity = 0
        dragAxis = nil
        previousTime = nil
    }

    private func paint(_ position: Double) {
        cursor = position
        index = wrapped(Int(position.rounded()))
    }

    private func updateDrag(_ value: DragGesture.Value) {
        guard isActive(), songs.count > 1 else { return }
        let dx = -Double(value.translation.width)
        let dy = Double(value.translation.height)
        if dragAxis == nil {
            dragAxis = abs(dx) > abs(dy) ? .horizontal : .vertical
            guard dragAxis == .horizontal else { return }
            cancelMotion()
            dragOrigin = cursor
            velocity = 0
            previousX = 0
            previousTime = value.time
        }
        guard dragAxis == .horizontal else { return }
        let elapsed = max(0.008, value.time.timeIntervalSince(previousTime ?? value.time))
        velocity = 0.65 * velocity + 0.35 * (dx - previousX) / (elapsed * 140)
        previousX = dx
        previousTime = value.time
        if !reduceMotion { paint(dragOrigin + dx / 140) }
    }

    private func finishDrag(_ value: DragGesture.Value) {
        defer { dragAxis = nil; previousTime = nil }
        guard isActive(), dragAxis == .horizontal else { return }
        let elapsed = value.time.timeIntervalSince(previousTime ?? value.time)
        let speed = elapsed > 0.085 ? 0 : max(-6, min(6, velocity))
        let position = dragOrigin - Double(value.translation.width) / 140
        if !reduceMotion { paint(position) }
        settle(at: (position + speed * 0.105).rounded(), speed: speed, playIfActive: true)
    }

    private func settle(at destination: Double, speed: Double = 0, playIfActive: Bool) {
        guard isActive(), !songs.isEmpty else { return }
        cancelMotion()
        let token = motionID
        let expectedMix = mix?.id
        let expectedOccurrence = player.currentOccurrenceID
        goal = destination
        velocity = speed
        if reduceMotion {
            paint(destination)
            finishSettling(playIfActive: playIfActive, occurrence: expectedOccurrence)
            return
        }
        settleTask = Task { @MainActor in
            var previous = ProcessInfo.processInfo.systemUptime
            while !Task.isCancelled && token == motionID && isActive() && mix?.id == expectedMix {
                let now = ProcessInfo.processInfo.systemUptime
                let dt = min(0.04, now - previous)
                previous = now
                let v = velocity + 20 * (cursor - destination)
                let fall = exp(-20 * dt)
                paint(destination + (cursor - destination + v * dt) * fall)
                velocity = (velocity - 20 * v * dt) * fall
                if abs(destination - cursor) < 0.001 && abs(velocity) < 0.03 {
                    paint(destination)
                    velocity = 0
                    finishSettling(playIfActive: playIfActive, occurrence: expectedOccurrence)
                    return
                }
                do { try await Task.sleep(for: .milliseconds(16)) }
                catch { return }
            }
        }
    }

    private func finishSettling(playIfActive: Bool, occurrence: UUID?) {
        settleTask = nil
        settledIndex = index
        if isActive(), playIfActive, player.currentOccurrenceID == occurrence, player.playing, songs.contains(where: { $0.id == player.track?.id }),
           let chosen, chosen.id != player.track?.id {
            player.start(chosen, in: songs)
        }
    }

    private func step(_ amount: Int) {
        guard isActive(), songs.count > 1 else { return }
        settle(at: goal + Double(amount), playIfActive: true)
    }

    private func resolve() async {
        let token = UUID()
        resolveID = token
        resetPosition(to: 0)
        songs = []
        error = nil
        loading = true
        defer { if resolveID == token { loading = false } }
        guard let requested = mix else { return }
        do {
            let tracks = try await feed.tracks(for: requested)
            guard !Task.isCancelled, token == resolveID, mix?.id == requested.id else { return }
            songs = tracks
            if let current = player.track, let active = songs.firstIndex(where: { $0.id == current.id }) {
                resetPosition(to: active)
            }
        } catch {
            if !Task.isCancelled && token == resolveID { self.error = error.localizedDescription }
        }
    }
}

private struct DeckButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.frame(width: 52, height: 48).foregroundStyle(.secondary).opacity(configuration.isPressed ? 0.4 : 1)
    }
}

struct VeloraGrid: View {
    @EnvironmentObject var library: Library
    @EnvironmentObject var feed: VeloraFeed
    @State private var playlists = false
    @State private var query = ""
    @State private var albums: [VeloraMix] = []
    @State private var loadingAlbums = true
    @State private var albumsFailed = false
    @State private var albumRevision = 0
    @FocusState private var searching: Bool
    @State private var columns = 3
    @State private var reverse = false
    @State private var editingPlaylist: UUID?
    @State private var spotifyImport = false
    @State private var importedSpotifyID: UUID?
    let open: (VeloraMix) -> Void
    let manage: () -> Void

    private var local: [VeloraMix] {
        if playlists {
            return library.data.playlists.map { list in
                VeloraMix(id: list.id.uuidString, title: list.name, tracks: list.tracks.compactMap { library.data.tracks[$0] })
            }
        }
        return library.musicXAlbums.map { album in
            VeloraMix(id: album.id, title: album.title, tracks: album.tracks)
        }
    }

    private var discover: [VeloraMix] {
        let remote = feed.picks.filter { playlists ? $0.remote?.filter != .albums : $0.remote?.filter == .albums }
        var seen = Set(local.map(\.id))
        return (remote + (playlists ? [] : albums)).filter { seen.insert($0.id).inserted }
    }

    private func visible(_ mixes: [VeloraMix]) -> [VeloraMix] {
        let matches = mixes.filter { mix in
            query.isEmpty || ([mix.title, mix.remote?.detail ?? ""] + mix.tracks.flatMap { [$0.title, $0.artist, $0.album ?? ""] })
                .joined(separator: " ").localizedCaseInsensitiveContains(query)
        }
        return reverse ? Array(matches.reversed()) : matches
    }

    var body: some View {
        VStack(spacing: 13) {
            HStack {
                Button { reverse.toggle() } label: { Image(systemName: "arrow.up.arrow.down").frame(width: 46, height: 46).background(Color(white: 0.97), in: Circle()) }.accessibilityLabel("Reverse order")
                Spacer()
                HStack(spacing: 3) {
                    segment("Albums", value: false)
                    segment("Playlists", value: true)
                }.padding(3).background(Color.primary.opacity(0.05), in: Capsule())
                Spacer()
                Button { columns = columns == 3 ? 2 : 3 } label: { Image(systemName: "square.grid.2x2").frame(width: 46, height: 46).background(Color(white: 0.97), in: Circle()) }.accessibilityLabel("Change grid size")
            }.foregroundStyle(ink).padding(.top, 8)
            HStack(spacing: 10) {
                HStack {
                Image(systemName: "magnifyingglass")
                TextField("Find albums or playlists", text: $query).accessibilityIdentifier("velora-grid-search")
                    .focused($searching).submitLabel(.done).onSubmit { searching = false }
                if !query.isEmpty {
                    Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                        .accessibilityLabel("Clear collection search")
                }
            }.padding(.horizontal, 16).frame(height: 46).background(.white, in: Capsule()).shadow(color: .black.opacity(0.08), radius: 6, y: 3)
                Button {
                    searching = false
                    manage()
                } label: {
                    Text("Manage").font(.subheadline.weight(.semibold)).foregroundStyle(ink)
                        .padding(.horizontal, 10).frame(height: 46)
                        .contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel("Manage library")
            }
            Button {
                searching = false
                spotifyImport = true
            } label: {
                Label("Import Spotify playlist", systemImage: "square.and.arrow.down")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(minHeight: 44)
            }.buttonStyle(.plain).foregroundStyle(ink)
            ScrollView {
                let owned = visible(local)
                let suggestions = visible(discover)
                VStack(alignment: .leading, spacing: 16) {
                    Text(playlists ? "Your playlists" : "Your albums")
                        .font(.headline).accessibilityAddTraits(.isHeader)
                    if owned.isEmpty {
                        if query.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                Text(playlists ? "Create a playlist for your favorite music." : "Save or import music to build your library.")
                                    .foregroundStyle(.secondary).font(.subheadline)
                                Button("Manage library") { searching = false; manage() }.buttonStyle(.bordered)
                            }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 8)
                        } else if suggestions.isEmpty {
                            ContentUnavailableView("No matches", systemImage: "magnifyingglass", description: Text(query))
                        }
                    } else {
                        collectionGrid(owned)
                    }
                    if !suggestions.isEmpty {
                        Text(playlists ? "Discover playlists" : "Discover albums")
                            .font(.headline).accessibilityAddTraits(.isHeader)
                        collectionGrid(suggestions)
                    } else if loadingAlbums && !playlists {
                        ProgressView("Loading discovery").padding(.vertical, 20)
                    }
                    if !playlists && albumsFailed {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Could not refresh album discovery").font(.subheadline)
                            Button("Retry albums") { albumRevision += 1 }.buttonStyle(.bordered)
                        }
                    }
                }
                RecordingBottomSpacer()
            }.scrollDismissesKeyboard(.interactively)
        }.padding(.horizontal, 15)
        .sheet(isPresented: $spotifyImport, onDismiss: {
            if let id = importedSpotifyID {
                playlists = true
                query = ""
                editingPlaylist = id
                importedSpotifyID = nil
            }
        }) {
            SpotifyImportSheet { id in importedSpotifyID = id }
        }
        .navigationDestination(item: $editingPlaylist) { RecordingPlaylistDetail(playlistID: $0) }
        .task(id: albumRevision) {
            let revision = albumRevision
            loadingAlbums = true
            albumsFailed = false
            defer { if albumRevision == revision { loadingAlbums = false } }
            #if DEBUG
            if ProcessInfo.processInfo.environment["VELORA_TEST"] == "1" { return }
            #endif
            do {
                let shelves = try await Catalog.discovery(explore: true)
                var entries = shelves.flatMap(\.entries)
                var found = albumMixes(entries)
                if found.count < 15 {
                    do {
                        let more = try await Catalog.find("new music", filter: .albums)
                        entries.append(contentsOf: more)
                        found = albumMixes(entries)
                    } catch {
                        if !Task.isCancelled && albumRevision == revision { albumsFailed = true }
                    }
                }
                if !Task.isCancelled && albumRevision == revision && (!found.isEmpty || !albumsFailed) {
                    albums = found
                }
            } catch {
                if !Task.isCancelled { albumsFailed = true }
            }
        }
    }

    private func segment(_ name: String, value: Bool) -> some View {
        Button { playlists = value } label: {
            Text(name).font(.subheadline.weight(.semibold))
                .padding(.horizontal, 9).frame(minHeight: 44)
                .background(playlists == value ? Color.white : Color.clear, in: Capsule())
                .foregroundStyle(playlists == value ? ink : .secondary)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(playlists == value ? .isSelected : [])
        .accessibilityIdentifier(value ? "musicx-grid-playlists" : "musicx-grid-albums")
    }

    private func collectionGrid(_ mixes: [VeloraMix]) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: columns), spacing: 14) {
            ForEach(mixes) { mix in
                Button {
                    searching = false
                    if playlists, mix.tracks.isEmpty, let id = UUID(uuidString: mix.id),
                       library.data.playlists.contains(where: { $0.id == id }) {
                        editingPlaylist = id
                    } else {
                        open(mix)
                    }
                } label: {
                    VStack(alignment: .leading, spacing: 5) {
                        Sleeve(mix: mix).aspectRatio(1, contentMode: .fit).clipShape(.rect(cornerRadius: 12))
                        Text(mix.title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary).lineLimit(2)
                        Text(mix.remote?.detail.nonEmpty ?? mix.tracks.first?.artist.nonEmpty ?? (mix.tracks.count == 1 ? "1 song" : "\(mix.tracks.count) songs"))
                            .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }.buttonStyle(.plain)
                    .accessibilityLabel(mix.title)
                    .accessibilityIdentifier("grid-" + mix.id)
                    .contextMenu {
                        if playlists, let id = UUID(uuidString: mix.id),
                           library.data.playlists.contains(where: { $0.id == id }) {
                            Button("Edit playlist", systemImage: "pencil") { editingPlaylist = id }
                        }
                    }
            }
        }
    }

    private func albumMixes(_ entries: [CatalogEntry]) -> [VeloraMix] {
        entries.compactMap { entry in
            guard case let .collection(album) = entry, album.filter == .albums else { return nil }
            return VeloraMix(id: album.id, title: album.title, tracks: [], cover: album.artwork, remote: album)
        }
    }
}
