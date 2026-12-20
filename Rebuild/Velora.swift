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

    func load(_ library: Library) async {
        guard !busy else { return }
        busy = true
        failure = nil
        defer { busy = false }
        do {
            #if DEBUG
            if ProcessInfo.processInfo.environment["VELORA_TEST"] == "1" {
                let tracks = try await RecordingPlaybackFixture.homeTracks(library: library)
                picks = tracks.indices.map { i in
                    VeloraMix(id: tracks[i].id, title: tracks[i].title, tracks: Array(tracks[i...] + tracks[..<i]))
                }
                return
            }
            #endif
            var shelves = (try? await Catalog.discovery(explore: false)) ?? []
            if shelves.isEmpty { shelves = try await Catalog.discovery(explore: true) }
            var seen = Set<String>()
            var result: [VeloraMix] = []
            for shelf in shelves {
                let songs = shelf.entries.compactMap(\.track)
                if !songs.isEmpty {
                    result.append(VeloraMix(id: "shelf-\(shelf.id)", title: shelf.title, tracks: songs))
                }
                for case let .collection(c) in shelf.entries where c.filter != .artists && seen.insert(c.id).inserted {
                    result.append(VeloraMix(id: c.id, title: c.title, tracks: [], cover: c.artwork, remote: c))
                }
            }
            if result.isEmpty { throw MusicError.noStream }
            picks = result
        } catch {
            if !Task.isCancelled { failure = error.localizedDescription }
        }
    }
}

private struct VeloraCover: View {
    let song: Track?
    let cover: URL?
    let title: String
    @EnvironmentObject private var library: Library

    var body: some View {
        if cover != nil || song?.filename.flatMap({ library.fileURL($0 + ".cover") }) != nil {
            RecordingArt(url: cover, fileName: song?.filename, pixels: 800)
        } else {
            // Deterministic sleeves for untagged imports. Never replace supplied artwork.
            let seed = title.utf8.reduce(0) { ($0 * 31 + Int($1)) % 997 }
            let color = Color(hue: Double((seed * 73) % 360) / 360, saturation: 0.82, brightness: 0.89)
            GeometryReader { bounds in
                let size = min(bounds.size.width, bounds.size.height)
                ZStack {
                    LinearGradient(colors: [color, .black], startPoint: .topLeading, endPoint: .bottomTrailing)
                    ForEach(0..<10, id: \.self) { i in
                        Circle().stroke(.white.opacity(0.34), lineWidth: size * 0.009)
                            .frame(width: size * (0.45 + CGFloat(i) * 0.068))
                            .offset(x: size * (seed.isMultiple(of: 2) ? 0.25 : -0.25), y: size * 0.15)
                    }
                    Text(title.uppercased()).font(.system(size: size * 0.15, weight: .black, design: .serif))
                        .multilineTextAlignment(.center).foregroundStyle(.white)
                        .lineLimit(2).minimumScaleFactor(0.6).padding(size * 0.1)
                }.frame(width: bounds.size.width, height: bounds.size.height).clipped()
            }
        }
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
            Text("Velora").font(.custom("SnellRoundhand-Bold", size: 26)).foregroundStyle(ink)
            HStack {
                icon(back ? "arrow.left" : "person.crop.circle.fill", back ? "Back" : "Profile", leading)
                Spacer()
                icon(back ? "sparkles" : "bell.fill", back ? "Shuffle" : "New releases", trailing)
            }
        }.padding(.horizontal, 16).padding(.vertical, 8)
    }
    private func icon(_ symbol: String, _ name: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 21)).frame(width: 46, height: 46)
                .background(Color(white: 0.965), in: Circle())
                .overlay(alignment: .topTrailing) {
                    if !back { Circle().fill(ink).frame(width: 8).padding(4) }
                }
        }.accessibilityLabel(name)
    }
}

struct VeloraHome: View {
    @EnvironmentObject var feed: VeloraFeed
    @EnvironmentObject var library: Library
    let profile: () -> Void
    let open: (VeloraMix) -> Void
    @State private var releases = false
    private var mixes: [VeloraMix] {
        let local = library.data.playlists.map { list in
            VeloraMix(id: list.id.uuidString, title: list.name, tracks: list.tracks.compactMap { library.data.tracks[$0] })
        }
        let saved = library.data.saved.compactMap { library.data.tracks[$0] }
        if feed.picks.isEmpty && !saved.isEmpty {
            return [VeloraMix(id: "saved", title: "Saved songs", tracks: saved)] + local
        }
        return feed.picks + local
    }
    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width
            let items = mixes
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Masthead(back: false, leading: profile) { releases = true }
                    if items.isEmpty {
                        if feed.busy { ProgressView().frame(maxWidth: .infinity).padding(60) }
                        else {
                            ContentUnavailableView {
                                Label("Music unavailable", systemImage: "music.note")
                            } description: { Text(feed.failure ?? "Pull down to refresh") }
                            actions: { Button("Retry") { Task { await feed.load(library) } } }
                        }
                    } else {
                        rail(items, width: w * 0.69) { mix in
                            VStack(alignment: .leading, spacing: 3) {
                                Text(mix.remote?.filter == .albums ? "NEW SOUND TRACK" : "EXCLUSIVE PLAYLIST")
                                    .font(.system(size: 13)).foregroundStyle(.secondary)
                                Text(mix.title).font(.system(size: 19, weight: .semibold)).tracking(-0.7)
                                Text("Velora Music").font(.custom("SnellRoundhand-Bold", size: 15))
                                Sleeve(mix: mix).frame(height: w * 0.375)
                                    .overlay(LinearGradient(colors: [.black.opacity(0.18), .clear, .black.opacity(0.72)], startPoint: .top, endPoint: .bottom))
                                    .overlay(alignment: .topLeading) { Text(mix.title).font(.footnote.bold()).foregroundStyle(.white).padding(14) }
                                    .overlay(alignment: .bottom) {
                                        HStack {
                                            Text(mix.remote?.detail.nonEmpty ?? mix.tracks.prefix(3).compactMap { $0.artist.nonEmpty }.joined(separator: " · ").nonEmpty ?? "\(mix.tracks.count) tracks")
                                                .font(.caption).lineLimit(2).foregroundStyle(.white)
                                            Spacer()
                                            Image(systemName: "play.fill").foregroundStyle(.purple).frame(width: 36, height: 36).background(.thinMaterial, in: Circle())
                                        }.padding(13)
                                    }
                                    .clipShape(.rect(cornerRadius: 24)).shadow(color: .black.opacity(0.23), radius: 13, y: 10)
                            }.lineLimit(1)
                        }
                        heading("BLAST TODAY")
                        rail(Array(items.dropFirst(min(2, items.count - 1))), width: w * 0.45) { mix in
                            VStack(spacing: 4) {
                                ZStack {
                                    Sleeve(mix: mix).frame(width: w * 0.28, height: w * 0.28).clipShape(Circle())
                                    ForEach(Array(mix.tracks.prefix(3).enumerated()), id: \.offset) { i, song in
                                        VeloraCover(song: song, cover: song.artwork, title: song.title).frame(width: 26, height: 26).clipShape(Circle())
                                            .shadow(radius: 4).offset(x: i == 0 ? -52 : 50, y: i == 0 ? 28 : CGFloat(i * 32 - 70))
                                    }
                                }.padding(.top, 12)
                                Text("PUBLIC PLAYLIST").font(.caption2).foregroundStyle(.secondary)
                                Text(mix.title).font(.headline)
                                Text(mix.remote?.detail.nonEmpty ?? mix.tracks.first?.artist.nonEmpty ?? "\(mix.tracks.count) tracks").font(.system(size: 10)).foregroundStyle(.secondary)
                            }.lineLimit(1).padding(.horizontal, 8).padding(.bottom, 14).frame(maxWidth: .infinity)
                                .background(Color(white: 0.975), in: .rect(cornerRadius: 30))
                                .shadow(color: .black.opacity(0.08), radius: 10, y: 7)
                        }
                        heading("PLAYLIST OF THE DAY")
                        rail(Array(items.reversed()), width: w * 0.45) { mix in
                            Sleeve(mix: mix).frame(height: w * 0.55)
                                .overlay(alignment: .topLeading) { Text(mix.remote?.filter == .albums ? "Album" : "Playlist").font(.caption2).padding(7).background(.thinMaterial, in: Capsule()).padding(10) }
                                .clipShape(.rect(cornerRadius: 20))
                        }
                    }
                    RecordingBottomSpacer()
                }
            }.refreshable { await feed.load(library) }
        }
        .sheet(isPresented: $releases) {
            NavigationStack {
                List(feed.picks) { mix in Button(mix.title) { releases = false; open(mix) } }
                    .navigationTitle("New releases").tint(ink)
            }
        }
    }
    private func heading(_ text: String) -> some View {
        Text(text).font(.system(size: 15, weight: .semibold)).foregroundStyle(ink).padding(.leading, 16).padding(.top, 25).padding(.bottom, 14)
    }
    private func rail<Card: View>(_ items: [VeloraMix], width: CGFloat, @ViewBuilder card: @escaping (VeloraMix) -> Card) -> some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 9) {
                ForEach(items) { mix in
                    Button { open(mix) } label: { card(mix).frame(width: width) }
                        .buttonStyle(.plain).accessibilityLabel(mix.title).accessibilityIdentifier("velora-mix-" + mix.id)
                }
            }.scrollTargetLayout()
        }.contentMargins(.horizontal, 16).scrollTargetBehavior(.viewAligned).scrollIndicators(.hidden).scrollClipDisabled()
    }
}

struct VeloraDeck: View {
    @EnvironmentObject var feed: VeloraFeed
    @EnvironmentObject var player: Player
    @State private var songs: [Track] = []
    @State private var index = 0
    @State private var error: String?
    @State private var loading = false
    @GestureState private var drag: CGFloat = 0
    let back: () -> Void
    var mix: VeloraMix? { feed.selection ?? feed.picks.first }
    var chosen: Track? { songs.indices.contains(index) ? songs[index] : nil }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                Masthead(back: true, leading: back) {
                    if let song = songs.randomElement() { player.start(song, in: songs.shuffled()) }
                }
                Link(destination: URL(string: "https://open.spotify.com")!) {
                    Label { Text("Open Spotify") } icon: { Image("ProviderSpotify").resizable().scaledToFill().frame(width: 16, height: 16).clipShape(Circle()).grayscale(1) }
                        .font(.caption).foregroundStyle(.secondary).padding(10)
                        .background(Color(white: 0.97), in: Capsule()).shadow(color: .black.opacity(0.13), radius: 6, y: 5)
                }.padding(.top, 6)
                if loading || (mix == nil && feed.busy) { ProgressView().padding(60) }
                else if let chosen {
                    fan.padding(.top, 20)
                    Text(chosen.artist.nonEmpty ?? mix?.title ?? "").font(.subheadline).foregroundStyle(.secondary)
                    Text(chosen.album ?? chosen.title).font(.title3.bold()).lineLimit(1).padding(.horizontal).padding(.vertical, 9)
                    Text("\(songs.count) Tracks").font(.footnote).foregroundStyle(.secondary)
                    HStack(spacing: 0) {
                        Button { step(-1) } label: { Image(systemName: "backward.fill") }.accessibilityLabel("Previous cover")
                        Button {
                            if player.track?.id == chosen.id { player.toggle() } else { player.start(chosen, in: songs) }
                        } label: {
                            Image(systemName: player.track?.id == chosen.id && player.playing ? "pause.circle" : "play.circle").font(.title2).foregroundStyle(ink)
                        }.accessibilityIdentifier("deck-play")
                        Button { step(1) } label: { Image(systemName: "forward.fill") }.accessibilityLabel("Next cover")
                    }.buttonStyle(DeckButton()).background(Color(white: 0.95), in: Capsule())
                        .shadow(color: .black.opacity(0.12), radius: 6, y: 5).padding(.vertical, 24)
                    ScrollView(.horizontal) {
                        LazyHStack(spacing: 8) {
                            ForEach(songs.indices, id: \.self) { i in
                                Button { index = i; player.start(songs[i], in: songs) } label: {
                                    VeloraCover(song: songs[i], cover: songs[i].artwork, title: songs[i].title)
                                        .frame(width: 149, height: 225)
                                        .overlay(alignment: .topLeading) { Text("\(i + 1)").font(.title.bold()).foregroundStyle(.white).padding(14) }
                                        .clipShape(.rect(cornerRadius: 21))
                                }.accessibilityLabel(songs[i].title)
                            }
                        }.padding(.horizontal, 16)
                    }.scrollIndicators(.hidden)
                } else {
                    ContentUnavailableView("No tracks", systemImage: "music.note", description: Text(error ?? "Choose a playlist on Home."))
                    if error != nil { Button("Retry") { Task { await resolve() } } }
                }
                RecordingBottomSpacer()
            }
        }
        .task(id: mix?.id) { await resolve() }
        .onChange(of: player.track?.id) { _, id in
            if let i = songs.firstIndex(where: { $0.id == id }) { withAnimation { index = i } }
        }
    }

    private var fan: some View {
        GeometryReader { proxy in
            let size = proxy.size.width * 0.46
            ZStack {
                ForEach([-3,3,-2,2,-1,1,0], id: \.self) { offset in
                    if abs(offset) <= songs.count / 2 && !(songs.count == abs(offset) * 2 && offset < 0) {
                        let song = songs[(index + offset + songs.count) % songs.count]
                        let delta = CGFloat(offset) + max(-1, min(1, drag / 95))
                        VeloraCover(song: song, cover: song.artwork, title: song.title)
                            .frame(width: size, height: size).clipShape(.rect(cornerRadius: 27))
                            .shadow(color: .black.opacity(0.38), radius: 11, y: 9)
                            .scaleEffect(1 - abs(delta) * 0.115)
                            .rotationEffect(.degrees(Double(delta) * 4.5))
                            .offset(x: delta * size * 0.23, y: abs(delta) * 21)
                    }
                }
            }.frame(width: proxy.size.width, height: size)
        }.aspectRatio(1.72, contentMode: .fit).contentShape(Rectangle())
            .gesture(DragGesture().updating($drag) { value, state, _ in state = value.translation.width }
                .onEnded { value in
                    if abs(value.predictedEndTranslation.width) > 50 { step(value.translation.width > 0 ? -1 : 1) }
                }).accessibilityElement(children: .ignore).accessibilityLabel(chosen?.title ?? "")
                .accessibilityIdentifier("velora-fan")
    }
    private func step(_ amount: Int) {
        guard !songs.isEmpty else { return }
        withAnimation(.spring(duration: 0.32)) { index = (index + amount + songs.count) % songs.count }
        if player.playing { player.start(songs[index], in: songs) }
    }
    private func resolve() async {
        songs = []; index = 0; error = nil; loading = true
        defer { if !Task.isCancelled { loading = false } }
        guard let mix else { return }
        if let remote = mix.remote {
            do {
                let page = try await Catalog.browsePage(remote)
                guard !Task.isCancelled else { return }
                var seen = Set<String>()
                songs = (page.entries + page.sections.flatMap(\.entries)).compactMap(\.track).filter { seen.insert($0.id).inserted }
            } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
        } else { songs = mix.tracks }
    }
}

private struct DeckButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.frame(width: 38, height: 42).foregroundStyle(.secondary).opacity(configuration.isPressed ? 0.4 : 1)
    }
}

struct VeloraGrid: View {
    @EnvironmentObject var library: Library
    @EnvironmentObject var feed: VeloraFeed
    @State private var playlists = false
    @State private var query = ""
    @State private var albums: [VeloraMix] = []
    @State private var loadingAlbums = true
    @State private var columns = 3
    @State private var reverse = false
    let open: (VeloraMix) -> Void

    private var data: [VeloraMix] {
        let saved = library.data
        let local: [VeloraMix]
        if playlists {
            local = saved.playlists.map { list in
                VeloraMix(id: list.id.uuidString, title: list.name, tracks: list.tracks.compactMap { saved.tracks[$0] })
            }
        } else {
            let groups = Dictionary(grouping: saved.tracks.values, by: { $0.album?.nonEmpty ?? $0.title })
            local = groups.keys.sorted().map { VeloraMix(id: "local-" + $0, title: $0, tracks: groups[$0] ?? []) }
        }
        let remote = feed.picks.filter { playlists ? $0.remote?.filter != .albums : $0.remote?.filter == .albums }
        var seen = Set<String>()
        let combined = local + remote + (playlists ? [] : albums)
        let result = combined.filter { seen.insert($0.id).inserted }.filter { query.isEmpty || $0.title.localizedCaseInsensitiveContains(query) }
        return reverse ? Array(result.reversed()) : result
    }

    var body: some View {
        VStack(spacing: 13) {
            HStack {
                Button { reverse.toggle() } label: { Image(systemName: "arrow.up.arrow.down").frame(width: 46, height: 46).background(Color(white: 0.97), in: Circle()) }.accessibilityLabel("Reverse order")
                Spacer()
                Picker("Collection", selection: $playlists) {
                    Text("Albums").tag(false)
                    Text("Playlists").tag(true)
                }.pickerStyle(.segmented).frame(width: 192)
                Spacer()
                Button { columns = columns == 3 ? 2 : 3 } label: { Image(systemName: "square.grid.2x2").frame(width: 46, height: 46).background(Color(white: 0.97), in: Circle()) }.accessibilityLabel("Change grid size")
            }.foregroundStyle(ink).padding(.top, 8)
            HStack {
                Image(systemName: "magnifyingglass")
                TextField("Search…", text: $query).frame(width: 107).accessibilityIdentifier("velora-grid-search")
            }.frame(width: 205, height: 40).background(.white, in: Capsule()).shadow(color: .black.opacity(0.08), radius: 6, y: 3)
            ScrollView {
                let items = data
                if items.isEmpty && loadingAlbums && !playlists {
                    ProgressView().padding(40)
                } else if items.isEmpty {
                    ContentUnavailableView("No matches", systemImage: "square.stack", description: Text(query.isEmpty ? "Add music to your library with the plus button." : query))
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: columns), spacing: 4) {
                    ForEach(items) { mix in
                        Button { open(mix) } label: {
                            Sleeve(mix: mix).aspectRatio(1, contentMode: .fit).clipShape(.rect(cornerRadius: 5))
                        }.accessibilityLabel(mix.title).accessibilityIdentifier("grid-" + mix.id)
                    }
                }
                RecordingBottomSpacer()
            }.scrollDismissesKeyboard(.interactively)
        }.padding(.horizontal, 15)
        .task {
            defer { loadingAlbums = false }
            guard albums.isEmpty else { return }
            #if DEBUG
            if ProcessInfo.processInfo.environment["VELORA_TEST"] == "1" { return }
            #endif
            let shelves = (try? await Catalog.discovery(explore: true)) ?? []
            var entries = shelves.flatMap(\.entries)
            var found = albumMixes(entries)
            if found.count < 15 && !Task.isCancelled {
                let more = (try? await Catalog.find("new music", filter: .albums)) ?? []
                entries.append(contentsOf: more)
                found = albumMixes(entries)
            }
            if !Task.isCancelled { albums = found }
        }
    }

    private func albumMixes(_ entries: [CatalogEntry]) -> [VeloraMix] {
        entries.compactMap { entry in
            guard case let .collection(album) = entry, album.filter == .albums else { return nil }
            return VeloraMix(id: album.id, title: album.title, tracks: [], cover: album.artwork, remote: album)
        }
    }
}
