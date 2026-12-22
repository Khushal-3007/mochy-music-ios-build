import SwiftUI

struct RecordingHome: View {
    private enum Feed: String, CaseIterable, Sendable { case home, explore, genres }
    @EnvironmentObject private var library: Library
    @EnvironmentObject private var player: Player
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("username") private var username = ""
    @State private var online: [CatalogShelf] = []
    @State private var explore: [CatalogShelf] = []
    @State private var genres: [CatalogShelf] = []
    @State private var loading = true
    @State private var page: String?
    @State private var scrolled = false
    @State private var headerShade = 0.0
    @State private var rollTask: Task<Void, Never>?
    @State private var rollPosition = 0.0
    @State private var rollingPool: [Track]?
    @State private var rollSelectionID: String?
    @State private var recapOpen = false
    @State private var speedDialOpen = false
    @State private var relatedShelves: [CatalogShelf] = []
    @GestureState private var touchingHero = false
    let revealStage: HomeRevealStage
    let openProfile: () -> Void
    var isActive = true

    private var history: [Track] {
        var unique = Set<String>()
        return library.data.history.sorted { $0.date > $1.date }.compactMap { item in
            guard unique.insert(item.trackID).inserted else { return nil }
            return library.data.tracks[item.trackID]
        }
    }
    private var recap: RecordingRecapData? { RecordingRecapData(library: library.data, component: .year) }
    private var shelves: [CatalogShelf] { online.isEmpty ? explore : online }
    private var liveShelves: [CatalogShelf] {
        shelves.filter { $0.title.localizedCaseInsensitiveContains("live show") }
    }
    private var releaseShelves: [CatalogShelf] {
        shelves.filter { $0.title.localizedCaseInsensitiveContains("new from your artists") }
    }
    private var remainingShelves: [CatalogShelf] {
        let presented = Set((liveShelves + releaseShelves).map(\.id))
        return shelves.filter { !presented.contains($0.id) }
    }
    private var catalogPicks: [CatalogEntry] {
        var seen = Set<String>()
        return (shelves + genres).flatMap { $0.entries.prefix(3) }.filter { seen.insert($0.id).inserted }
    }
    private var rollPool: [Track] {
        var seen = Set<String>()
        return (history + catalogPicks.compactMap(\.track)).filter { seen.insert($0.id).inserted }
    }
    private var slides: [CatalogEntry] {
        let resumed = player.track.map { [CatalogEntry.track($0)] } ?? []
        var seen = Set<String>()
        return Array((resumed + catalogPicks).filter { seen.insert($0.id).inserted }.prefix(8))
    }

    private var dialEntries: [CatalogEntry] {
        var seen = Set<String>()
        return Array((history.map(CatalogEntry.track) + library.data.saved.compactMap {
            library.data.tracks[$0].map(CatalogEntry.track)
        } + catalogPicks).filter { seen.insert($0.id).inserted }.prefix(16))
    }

    private var heroIDs: [String] {
        if homeReviewFixture { return rollPool.count >= 5 ? ["gacha"] : [] }
        var ids = slides.map(\.id)
        var insertion = player.track == nil ? 0 : min(1, ids.count)
        if !dialEntries.isEmpty {
            ids.insert("speed-dial", at: insertion)
            insertion += 1
        }
        if rollPool.count >= 5 { ids.insert("gacha", at: insertion) }
        if recap != nil { ids.insert("rewrap", at: 0) }
        return ids
    }

    private var artistPreviews: [CatalogCollection] {
        var ids = Set<String>()
        let providerArtists = shelves.flatMap(\.entries).compactMap { entry -> CatalogCollection? in
            if case .collection(let collection) = entry, collection.filter == .artists { return collection }
            return nil
        }
        let recentArtists = relatedSeeds.compactMap { track -> CatalogCollection? in
            guard let id = track.artistID else { return nil }
            let name = track.artist.split(separator: ",").first.map(String.init) ?? track.artist
            return CatalogCollection(id: id, title: name, detail: "Artist", filter: .artists, artwork: track.artwork)
        }
        return Array((providerArtists + recentArtists).filter { ids.insert($0.id).inserted }.prefix(12))
    }

    private var relatedSeeds: [Track] {
        var artists = Set<String>()
        return Array(history.filter { track in
            track.source == .youtube && !track.artist.isEmpty &&
                artists.insert(track.artistID ?? track.artist.lowercased()).inserted
        }.prefix(3))
    }

    var body: some View {
        GeometryReader { viewport in
            let heroHeight = max(380, (viewport.size.height + viewport.safeAreaInsets.top) * 0.62)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 23) {
                    hero(height: heroHeight)
                        .onGeometryChange(for: Int.self) { geometry in
                            let distance = -geometry.frame(in: .named("recording-home")).minY
                            return Int((min(1, max(0, distance / heroHeight)) * 40).rounded())
                        } action: { step in
                            headerShade = min(1, max(0, Double(step - 10) / 14))
                            let covered = step > 20
                            if scrolled != covered {
                                withAnimation(reduceMotion ? nil : .timingCurve(0.4, 0, 0.2, 1, duration: 0.6)) {
                                    scrolled = covered
                                }
                            }
                        }
                    if !history.isEmpty {
                        RecordingRail(title: "Recently Played", entries: history.prefix(8).map(CatalogEntry.track), liked: library.data.liked.compactMap { library.data.tracks[$0] })
                    }
                    let ranked = library.data.rankedHomeTracks()
                    if !ranked.isEmpty { rankRail(ranked, width: viewport.size.width) }
                    if let first = relatedShelves.first { relatedRail(first) }
                    if !history.isEmpty { historySection }
                    if let firstGenre = genres.first { genreRail(firstGenre) }
                    ForEach(liveShelves) { shelf in wideShelf(shelf) }
                    ForEach(releaseShelves) { shelf in
                        RecordingRail(title: shelf.title, entries: shelf.entries)
                    }
                    if !artistPreviews.isEmpty { artistPreviewRail }
                    if let second = relatedShelves.dropFirst().first { relatedRail(second) }
                    if !library.data.playlists.isEmpty { playlistRail }
                    ForEach(relatedShelves.dropFirst(2)) { shelf in relatedRail(shelf) }
                    ForEach(genres.dropFirst()) { shelf in genreRail(shelf) }
                    ForEach(remainingShelves) { shelf in
                        if shelf.title.localizedCaseInsensitiveContains("music video") { wideShelf(shelf) }
                        else { RecordingRail(title: shelf.title, entries: shelf.entries) }
                    }
                    RecordingBottomSpacer()
                }
            }
            .scrollIndicators(.hidden)
            .coordinateSpace(name: "recording-home")
            .ignoresSafeArea(.container, edges: .top)
            .opacity(revealStage == .content ? 1 : 0)
            .accessibilityHidden(revealStage != .content)
            .allowsHitTesting(revealStage == .content)
            .overlay(alignment: .bottomLeading) {
                if revealStage == .placeholders {
                    openingPlaceholders
                        .padding(.bottom, player.track == nil ? 106 : 166)
                        .transition(.opacity)
                }
            }
            .overlay(alignment: .top) { if isActive { header } }
        }
        .fullScreenCover(isPresented: $recapOpen) {
            if let recap { RecordingRecap(data: recap) { recapOpen = false } }
        }
        .sheet(isPresented: $speedDialOpen) {
            NavigationStack {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 88), spacing: 14)], spacing: 17) {
                        ForEach(dialEntries) { entry in
                            if let track = entry.track {
                                Button {
                                    speedDialOpen = false
                                    player.startRadio(track)
                                } label: { speedDialTile(entry) }.buttonStyle(.plain)
                                    .accessibilityIdentifier("home-speed-dial-track-\(track.id)")
                            } else {
                                RecordingEntryAction(entry: entry) { speedDialTile(entry) }
                            }
                        }
                    }.padding(20)
                }
                .background(Color.black)
                .navigationTitle("Speed Dial")
                .toolbar { Button("Done") { speedDialOpen = false } }
            }.presentationDetents([.medium, .large])
        }
        .task { await reload() }
        .task(id: relatedSeeds.map(\.id)) {
            let seeds = relatedSeeds
            let result = await withTaskGroup(of: CatalogShelf?.self) { group in
                for (index, seed) in seeds.enumerated() {
                    group.addTask {
                        let tracks = (try? await Catalog.related(to: seed)) ?? []
                        guard !tracks.isEmpty else { return nil }
                        let artist = seed.artist.split(separator: ",").first.map(String.init) ?? seed.artist
                        return CatalogShelf(id: index, title: "More like \(artist)", entries: tracks.map(CatalogEntry.track))
                    }
                }
                var fetched: [CatalogShelf] = []
                for await value in group { if let value { fetched.append(value) } }
                return fetched.sorted { $0.id < $1.id }
            }
            if !Task.isCancelled { relatedShelves = result }
        }
        .refreshable { await reload() }
        .onDisappear { rollTask?.cancel() }
        .onChange(of: isActive) { _, active in
            if !active { rollTask?.cancel() }
        }
        .task(id: isActive && revealStage == .content ? heroIDs : []) {
            guard isActive, revealStage == .content, !reduceMotion, !homeReviewFixture, !homeActionsFixture else { return }
            while !Task.isCancelled {
                do { try await Task.sleep(for: .milliseconds(5500)) } catch { return }
                let ids = heroIDs
                guard ids.count > 1, !scrolled, !recapOpen, !speedDialOpen,
                      !touchingHero, rollTask == nil else { continue }
                let current = page.flatMap { ids.firstIndex(of: $0) } ?? 0
                withAnimation(.timingCurve(0.32, 0, 0.15, 1, duration: 1.15)) {
                    page = ids[(current + 1) % ids.count]
                }
            }
        }
    }

    private var openingPlaceholders: some View {
        VStack(alignment: .leading, spacing: 8) {
            Capsule().fill(.white.opacity(0.13)).frame(width: 44, height: 6)
            HStack(spacing: 9) {
                ForEach(0..<3) { _ in
                    RoundedRectangle(cornerRadius: 13)
                        .fill(Color(white: 0.14))
                        .aspectRatio(1, contentMode: .fit)
                }
            }
            HStack(spacing: 14) {
                ForEach(0..<3) { _ in
                    Capsule().fill(.white.opacity(0.12)).frame(maxWidth: .infinity).frame(height: 5)
                }
            }
        }
        .padding(.horizontal, 24)
        .accessibilityLabel("Loading Home")
        .accessibilityIdentifier("home-opening-placeholders")
        .allowsHitTesting(false)
    }

    private var header: some View {
        HStack {
            ZStack(alignment: .leading) {
                Image("MochyMark").renderingMode(.template).resizable().scaledToFit().frame(width: 27, height: 28)
                    .opacity(scrolled ? 0 : 1)
                    .blur(radius: scrolled ? 9 : 0)
                    .accessibilityHidden(true)
                if scrolled {
                    Text("Home").font(.system(size: 31, weight: .bold)).tracking(-1.3)
                        .transition(.opacity)
                        .accessibilityIdentifier("rebuild-pinned-home-title")
                }
            }
            Spacer()
            Button(action: openProfile) {
                Image(systemName: "person.crop.circle.fill")
                    .font(.system(size: 26))
                    .foregroundStyle(.white.opacity(0.7))
                    .frame(width: 44, height: 42)
            }.buttonStyle(.plain)
            .accessibilityLabel("Open profile")
            .accessibilityValue(scrolled ? "Home title pinned" : "At top of Home")
        }
        .padding(.horizontal, 24).padding(.vertical, 8)
        .background {
            Rectangle().fill(.ultraThinMaterial).overlay(.black.opacity(0.73))
                .mask { LinearGradient(stops: [.init(color: .black, location: 0.55), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom) }
                .opacity(reduceMotion ? (scrolled ? 1 : 0) : headerShade)
                .ignoresSafeArea(edges: .top)
                .allowsHitTesting(false)
        }
    }

    @ViewBuilder
    private func hero(height: CGFloat) -> some View {
        if !heroIDs.isEmpty {
            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) {
                    ForEach(heroIDs, id: \.self) { id in
                        heroPage(id)
                            .containerRelativeFrame(.horizontal)
                            .accessibilityHidden(id != (page ?? heroIDs.first))
                            .id(id)
                    }
                }.scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $page)
            .scrollIndicators(.hidden)
            .simultaneousGesture(DragGesture(minimumDistance: 12).updating($touchingHero) { drag, active, _ in
                active = abs(drag.translation.width) > abs(drag.translation.height)
            })
            .frame(height: height)
            .accessibilityIdentifier("home-hero-carousel")
        } else {
            LinearGradient(colors: [Color(white: 0.09), .black], startPoint: .top, endPoint: .bottom)
                .overlay(alignment: .bottomLeading) {
                    VStack(alignment: .leading, spacing: 7) {
                        if loading {
                            RoundedRectangle(cornerRadius: 5).fill(.white.opacity(0.19)).frame(width: 84, height: 14)
                            RoundedRectangle(cornerRadius: 7).fill(.white.opacity(0.19)).frame(width: 215, height: 26)
                            Capsule().fill(.white.opacity(0.19)).frame(width: 64, height: 30)
                        } else {
                            Text("Nothing here yet").font(.system(size: 15, weight: .semibold))
                            Text("Play something and it shows up here")
                                .font(.system(size: 24, weight: .bold)).tracking(-0.9)
                        }
                    }
                    .padding(.horizontal, 31).padding(.bottom, 33)
                    .accessibilityLabel(loading ? "Loading Home" : "Nothing here yet")
                }
                .frame(height: height)
        }
    }

    @ViewBuilder private func heroPage(_ id: String) -> some View {
        if id == "rewrap", let recap { recapHero(recap) }
        else if id == "speed-dial" { speedDialHero }
        else if id == "gacha" { gacha }
        else if let entry = slides.first(where: { $0.id == id }) { pageFor(entry) }
    }

    private var speedDialHero: some View {
        GeometryReader { geometry in
            ZStack(alignment: .bottomLeading) {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                    ForEach(dialEntries.prefix(12)) { entry in
                        RecordingArt(url: entry.artwork, fileName: entry.track?.filename, pixels: 240, track: entry.track)
                            .frame(height: geometry.size.width / 3)
                            .clipShape(.rect(cornerRadius: 13))
                    }
                }
                .rotationEffect(.degrees(-14))
                .scaleEffect(1.18)
                .accessibilityHidden(true)
                gachaFeedFade
                VStack(alignment: .leading, spacing: 7) {
                    Text("Summon\nspeed dial").font(.system(size: 26, weight: .bold)).tracking(-0.95)
                    Button { speedDialOpen = true } label: { heroPill("Summon", icon: "arrow.up") }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("home-summon-speed-dial")
                }.padding(.leading, 31).padding(.bottom, 32)
            }.clipped()
        }
    }

    private func speedDialTile(_ entry: CatalogEntry) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            RecordingArt(url: entry.artwork, fileName: entry.track?.filename, pixels: 240, track: entry.track)
                .frame(height: 92).clipShape(.rect(cornerRadius: 12))
            Text(entry.title).font(.system(size: 12, weight: .semibold)).lineLimit(1)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private var artistPreviewRail: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Artist List").font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white.opacity(0.58)).padding(.horizontal, 23)
            ScrollView(.horizontal) {
                LazyHStack(spacing: 13) {
                    ForEach(Array(artistPreviews.enumerated()), id: \.element.id) { index, artist in
                        let matching = relatedShelves.first {
                            $0.title.lowercased() == "more like " + artist.title.lowercased()
                        }?.entries ?? []
                        NavigationLink {
                            if matching.isEmpty { RecordingCollection(collection: artist) }
                            else { RecordingEntries(title: "Similar to \(artist.title)", entries: matching) }
                        } label: {
                            VStack(alignment: .leading, spacing: 15) {
                                HStack(spacing: 10) {
                                    RecordingArt(url: artist.artwork, pixels: 180)
                                        .frame(width: 48, height: 48).clipShape(Circle())
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(matching.isEmpty ? "Artist" : "Similar to")
                                            .font(.system(size: 12)).foregroundStyle(.white.opacity(0.68))
                                        Text(artist.title).font(.system(size: 19, weight: .bold)).lineLimit(2)
                                    }
                                }
                                if !matching.isEmpty {
                                    HStack(spacing: 8) {
                                        ForEach(matching.prefix(3)) { entry in
                                            RecordingArt(url: entry.artwork, fileName: entry.track?.filename, pixels: 220, track: entry.track)
                                                .frame(width: 67, height: 67)
                                                .clipShape(.rect(cornerRadius: 10))
                                        }
                                    }.accessibilityHidden(true)
                                }
                                Spacer(minLength: 0)
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                            .padding(16)
                            .frame(width: 253, height: matching.isEmpty ? 139 : 205)
                            .background {
                                RoundedRectangle(cornerRadius: 18)
                                    .fill(.linearGradient(colors: [
                                        index.isMultiple(of: 2) ? Color(red: 0.11, green: 0.17, blue: 0.25)
                                            : Color(red: 0.25, green: 0.13, blue: 0.17),
                                        .black
                                    ], startPoint: .top, endPoint: .bottom))
                            }
                        }.buttonStyle(.plain)
                    }
                }.scrollTargetLayout().padding(.horizontal, 23)
            }.scrollIndicators(.hidden).scrollTargetBehavior(.viewAligned)
        }
    }

    private func relatedRail(_ shelf: CatalogShelf) -> some View {
        RecordingRail(title: shelf.title, entries: shelf.entries, context: "More like",
                      contextTitle: String(shelf.title.dropFirst("More like ".count)),
                      contextArtwork: shelf.entries.first?.artwork)
    }

    private func genreRail(_ shelf: CatalogShelf) -> some View {
        RecordingRail(title: shelf.title, entries: shelf.entries, context: "Try something new",
                      contextTitle: shelf.title, coverSize: 108)
    }

    private func wideShelf(_ shelf: CatalogShelf) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            NavigationLink {
                RecordingEntries(title: shelf.title, entries: shelf.entries)
            } label: {
                RecordingSectionLabel(title: shelf.title)
            }.buttonStyle(.plain).padding(.horizontal, 23)
            ScrollView(.horizontal) {
                LazyHStack(spacing: 10) {
                    ForEach(shelf.entries.prefix(12)) { entry in
                        RecordingEntryAction(entry: entry) {
                            ZStack(alignment: .topLeading) {
                                RecordingArt(url: entry.artwork, fileName: entry.track?.filename, pixels: 680, track: entry.track)
                                LinearGradient(colors: [.black.opacity(0.72), .clear],
                                               startPoint: .top, endPoint: .center)
                                Text(entry.title)
                                    .font(.system(size: 13, weight: .semibold))
                                    .lineLimit(2)
                                    .padding(11)
                                if entry.track != nil {
                                    Image(systemName: "play.fill")
                                        .font(.system(size: 12, weight: .semibold))
                                        .padding(9)
                                        .background(.black.opacity(0.48), in: Circle())
                                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                                        .padding(10)
                                        .accessibilityHidden(true)
                                }
                            }
                            .frame(width: 304, height: 174)
                            .clipShape(.rect(cornerRadius: 17))
                            .contentShape(.rect(cornerRadius: 17))
                        }
                    }
                }.padding(.horizontal, 23).scrollTargetLayout()
            }.scrollIndicators(.hidden).scrollTargetBehavior(.viewAligned)
        }
    }

    private var playlistRail: some View {
        let owner = username.trimmingCharacters(in: .whitespacesAndNewlines)
        return VStack(alignment: .leading, spacing: 10) {
            NavigationLink {
                List {
                    ForEach(library.data.playlists) { playlist in
                        NavigationLink(playlist.name) { playlistDestination(playlist) }
                    }
                    Section { RecordingBottomSpacer().listRowBackground(Color.clear).listRowSeparator(.hidden) }
                }.navigationTitle("Your playlists")
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "person.crop.circle.fill")
                        .font(.system(size: 26)).foregroundStyle(.white.opacity(0.65))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Your playlists").font(.system(size: 11)).foregroundStyle(.white.opacity(0.56))
                        Text(owner.isEmpty ? "Guest" : owner).font(.system(size: 16, weight: .semibold))
                    }
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9, weight: .semibold)).foregroundStyle(.white.opacity(0.53))
                }
                .accessibilityElement(children: .combine)
            }
            .buttonStyle(.plain).padding(.horizontal, 23)
            .accessibilityIdentifier("home-playlist-rail")

            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: 10) {
                    ForEach(library.data.playlists) { playlist in
                        NavigationLink {
                            playlistDestination(playlist)
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                playlistCover(playlist)
                                    .frame(width: 120, height: 120)
                                    .clipShape(.rect(cornerRadius: 19))
                                    .accessibilityHidden(true)
                                Text(playlist.name).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                                Text("\(playlist.tracks.count) \(playlist.tracks.count == 1 ? "song" : "songs")")
                                    .font(.system(size: 11)).foregroundStyle(.white.opacity(0.53)).lineLimit(1)
                            }.frame(width: 120, alignment: .leading)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("home-playlist-\(playlist.id.uuidString)")
                    }
                }.padding(.horizontal, 23)
            }.scrollIndicators(.hidden)
        }
    }

    private func playlistDestination(_ playlist: Playlist) -> some View {
        RecordingTrackList(title: playlist.name, tracks: playlist.tracks.compactMap { library.data.tracks[$0] })
    }

    @ViewBuilder private func playlistCover(_ playlist: Playlist) -> some View {
        let tracks = Array(playlist.tracks.lazy.compactMap { library.data.tracks[$0] }.prefix(4))
        if tracks.count >= 4 {
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    playlistArtwork(tracks[0], size: 60)
                    playlistArtwork(tracks[1], size: 60)
                }
                HStack(spacing: 0) {
                    playlistArtwork(tracks[2], size: 60)
                    playlistArtwork(tracks[3], size: 60)
                }
            }
        } else if let first = tracks.first {
            playlistArtwork(first, size: 120)
        } else {
            Color(white: 0.14).overlay {
                Image(systemName: "music.note.list")
                    .font(.system(size: 31, weight: .medium)).foregroundStyle(.white.opacity(0.61))
            }
        }
    }

    private func playlistArtwork(_ track: Track, size: CGFloat) -> some View {
        RecordingArt(url: track.artwork, fileName: track.filename, pixels: 360, track: track)
            .frame(width: size, height: size).clipped()
    }

    private var historySection: some View {
        VStack(alignment: .leading, spacing: 8) {
            NavigationLink {
                RecordingTrackList(title: "History", tracks: history)
            } label: { RecordingSectionLabel(title: "History") }
                .buttonStyle(.plain)
                .accessibilityIdentifier("home-history-section")
            ForEach(history.prefix(3)) { track in
                RecordingTrackRow(track: track, context: history)
            }
        }.padding(.horizontal, 23)
    }

    private func recapHero(_ data: RecordingRecapData) -> some View {
        GeometryReader { frame in
            ZStack(alignment: .bottomLeading) {
                recapBackdrop(data.tracks.first)
                recapYear(data.title, size: frame.size)
                recapCovers(data.tracks, size: frame.size)
                recapActions(data.summary)
            }.clipped()
        }
    }

    private func recapBackdrop(_ primary: Track?) -> some View {
        ZStack {
            if let primary {
                RecordingArt(url: primary.artwork, fileName: primary.filename, pixels: 270, track: primary)
                    .scaleEffect(1.25).blur(radius: 42)
            }
            LinearGradient(colors: [Color.black.opacity(0.32), Color.black.opacity(0.12), Color.black],
                           startPoint: .top, endPoint: .bottom)
        }
    }

    private func recapYear(_ year: String, size: CGSize) -> some View {
        Text(String(year.suffix(2)))
            .font(.system(size: size.width * 0.56, weight: .black))
            .tracking(-14)
            .foregroundStyle(Color.white.opacity(0.21))
            .offset(x: -9, y: -size.height * 0.37)
            .accessibilityHidden(true)
    }

    private func recapCovers(_ tracks: [Track], size: CGSize) -> some View {
        let cards: [Track] = Array(tracks.prefix(3).reversed())
        return ZStack(alignment: .trailing) {
            ForEach(cards.indices, id: \.self) { rank in
                let track = cards[rank]
                RecordingArt(url: track.artwork, fileName: track.filename, pixels: 700, track: track)
                    .frame(width: size.width * 0.53, height: size.width * 0.50)
                    .clipShape(.rect(cornerRadius: 22))
                    .offset(x: CGFloat(rank) * 7, y: CGFloat(rank) * 20)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
        .offset(y: size.height * 0.04)
        .mask { LinearGradient(colors: [Color.white, Color.white, Color.clear], startPoint: .top, endPoint: .bottom) }
    }

    private func recapActions(_ summary: String) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("Your yearly\nrewrap is here")
                .font(.system(size: 26, weight: .bold)).tracking(-0.95)
            HStack(spacing: 8) {
                Button { recapOpen = true } label: { heroPill("View", icon: "arrow.right") }
                    .buttonStyle(.plain)
                ShareLink(item: summary) { heroPill("Share", icon: "square.and.arrow.up") }
                    .buttonStyle(.plain)
            }
        }.padding(.leading, 31).padding(.bottom, 32)
    }


    private func pageFor(_ entry: CatalogEntry) -> some View {
        ZStack(alignment: .bottomLeading) {
            RecordingArt(url: entry.artwork, fileName: entry.track?.filename, pixels: 1200, track: entry.track)
                .overlay {
                    LinearGradient(stops: [.init(color: .black.opacity(0.25), location: 0), .init(color: .clear, location: 0.32),
                                           .init(color: .black.opacity(0.45), location: 0.71), .init(color: .black, location: 1)],
                                   startPoint: .top, endPoint: .bottom)
                }
            VStack(alignment: .leading, spacing: 6) {
                if entry.id == player.track?.id {
                    Text(player.playing ? "Now playing" : "Continue")
                        .font(.system(size: 14, weight: .semibold)).foregroundStyle(.white.opacity(0.73))
                }
                Text(entry.title).font(.system(size: 25, weight: .bold)).tracking(-0.9).lineLimit(3)
                if entry.id == player.track?.id {
                    Button { player.toggle() } label: {
                        heroPill(player.playing ? "Pause" : "Play", icon: player.playing ? "pause.fill" : "play.fill")
                    }.buttonStyle(.plain)
                } else {
                    RecordingEntryAction(entry: entry) {
                        heroPill(entry.track == nil ? "View" : "Play", icon: entry.track == nil ? "arrow.right" : "play.fill")
                    }
                }
            }.padding(.horizontal, 31).padding(.bottom, 32)
        }
        .clipped()
    }

    private var gacha: some View {
        GeometryReader { geometry in
            let items = rollingPool ?? rollPool
            ZStack(alignment: .bottomLeading) {
                HomeCoverReel(tracks: items, position: rollPosition, size: geometry.size)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                gachaFeedFade.allowsHitTesting(false)
                VStack(alignment: .leading, spacing: 6) {
                    if rollTask == nil, let track = player.track, track.id == rollSelectionID {
                        Text(player.playing ? "Now playing" : "Continue")
                            .foregroundStyle(.white.opacity(0.7)).font(.system(size: 15, weight: .semibold))
                        Text(track.title).font(.system(size: 25, weight: .bold)).tracking(-0.9).lineLimit(2)
                    } else {
                        Text("Gacha here!").foregroundStyle(.white.opacity(0.7))
                            .font(.system(size: 15, weight: .semibold))
                        Text("Random plays").font(.system(size: 25, weight: .bold)).tracking(-0.9)
                    }
                    Button { roll(items) } label: {
                        heroPill(rollTask == nil ? "roll!!" : "rolling!", icon: "dice.fill")
                    }.buttonStyle(.plain).disabled(rollTask != nil)
                }
                .padding(.leading, 31).padding(.bottom, 32)
            }.clipped()
        }
        .accessibilityIdentifier("gacha")
    }

    private var gachaFeedFade: some View {
        let stops: [Gradient.Stop] = (0...24).map { index in
            let progress = Double(index) / 24
            let eased = progress * progress * (3 - 2 * progress)
            return Gradient.Stop(color: .black.opacity(eased), location: 0.57 + 0.43 * progress)
        }
        return LinearGradient(stops: stops, startPoint: .top, endPoint: .bottom)
    }

    private func roll(_ pool: [Track]) {
        guard !pool.isEmpty, rollTask == nil else { return }
        let item = pool.filter { $0.id != player.track?.id }.randomElement() ?? pool[0]
        guard let goal = pool.firstIndex(where: { $0.id == item.id }) else { return }
        let start = Int(rollPosition) % pool.count
        let distance = (goal - start + pool.count) % pool.count
        let steps = distance + ((max(0, 30 - distance) + pool.count - 1) / pool.count) * pool.count
        rollingPool = pool
        rollTask = Task {
            defer {
                rollingPool = nil
                rollTask = nil
            }
            if !reduceMotion {
                withAnimation(.timingCurve(0.16, 0.78, 0.24, 1, duration: 8.65)) {
                    rollPosition = Double(start + steps)
                }
                do { try await Task.sleep(for: .milliseconds(8650)) } catch { return }
            }
            guard !Task.isCancelled else { return }
            rollPosition = Double(rollPool.firstIndex(where: { $0.id == item.id }) ?? 0)
            rollSelectionID = item.id
            page = "gacha"
            player.startRadio(item)
        }
    }

    private func rankRail(_ rank: [Track], width: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            NavigationLink { RecordingTrackList(title: "Most Played", tracks: rank) } label: {
                RecordingSectionLabel(title: "Most Played")
            }.buttonStyle(.plain).padding(.horizontal, 23)
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: 28) {
                    ForEach(Array(stride(from: 0, to: rank.count, by: 3)), id: \.self) { start in
                        VStack(spacing: 2) {
                            ForEach(start..<min(start + 3, rank.count), id: \.self) { index in
                                HStack(spacing: 9) {
                                    Text((index + 1).formatted()).font(.system(size: 20, weight: .bold))
                                        .frame(width: 27, alignment: .leading)
                                    RecordingTrackRow(track: rank[index], context: rank)
                                }
                            }
                        }.frame(width: width * 0.76)
                    }
                }.scrollTargetLayout().padding(.horizontal, 23)
            }.scrollIndicators(.hidden).scrollTargetBehavior(.viewAligned)
        }
    }

    private var homeReviewFixture: Bool {
        #if DEBUG
        ProcessInfo.processInfo.environment["MOCHY_HOME_REVIEW"] == "1"
        #else
        false
        #endif
    }

    private var homeActionsFixture: Bool {
        #if DEBUG
        ProcessInfo.processInfo.environment["MOCHY_HOME_ACTIONS_FIXTURE"] == "1"
        #else
        false
        #endif
    }

    private func reload() async {
        #if DEBUG
        if homeActionsFixture {
            do {
                let tracks = try await RecordingPlaybackFixture.homeTracks(library: library)
                guard !Task.isCancelled else { return }
                library.change { store in
                    for (index, track) in tracks.enumerated() {
                        store.tracks[track.id] = track
                        if !store.history.contains(where: { $0.trackID == track.id }) {
                            store.history.append(Played(trackID: track.id, date: Date().addingTimeInterval(Double(-index)), listeningSeconds: 60))
                        }
                    }
                }
                online = [CatalogShelf(id: 0, title: "Home fixture", entries: tracks.map(CatalogEntry.track))]
            } catch {
                if !Task.isCancelled { library.error = error.localizedDescription }
            }
            loading = false
            return
        }
        #endif
        #if DEBUG
        if homeReviewFixture {
            let queries = ["Baar Baar Dekho Kala Chashma", "Zinda Bhaag Milkha Bhaag", "Nasibdar Gaman Santhal"]
            var captured: [Track] = []
            for query in queries {
                let tracks = (try? await Catalog.find(query, filter: .songs))?.compactMap(\.track) ?? []
                captured.append(contentsOf: tracks.prefix(3))
            }
            var seen = Set<String>()
            let unique = captured.filter { seen.insert($0.id).inserted }
            library.change { store in
                for track in unique {
                    store.tracks[track.id] = track
                    store.history.append(Played(trackID: track.id, date: Date()))
                }
                store.liked = Array(unique.prefix(3).map(\.id))
            }
            if player.track == nil, let resumed = unique.first(where: {
                $0.artist.localizedCaseInsensitiveContains("Gaman")
            }) { player.append(resumed) }
            online = [CatalogShelf(id: 0, title: "Music", entries: unique.map(CatalogEntry.track))]
            loading = false
            return
        }
        #endif
        #if DEBUG
        if ProcessInfo.processInfo.environment["MOCHY_REBUILD_FIXTURE"] == "1" {
            let entry = CatalogCollection(id: "test-collection", title: "Release picks", detail: "",
                                          filter: .albums, artwork: nil)
            if ProcessInfo.processInfo.environment["MOCHY_HOME_SCROLL_FIXTURE"] == "1" {
                let tracks = (1...6).map {
                    Track(id: "home-scroll-fixture-\($0)", source: .local, title: "Home demo track \($0)", artist: "Demo artist")
                }
                library.change { store in
                    for (index, track) in tracks.enumerated() {
                        store.tracks[track.id] = track
                        if !store.history.contains(where: { $0.trackID == track.id }) {
                            store.history.append(Played(trackID: track.id, date: Date(), listeningSeconds: Double(90 - index * 10)))
                        }
                    }
                    if let first = tracks.first, !store.liked.contains(first.id) { store.liked.append(first.id) }
                }
                online = [
                    CatalogShelf(id: 0, title: "New music", entries: [.collection(entry)]),
                    CatalogShelf(id: 1, title: "More to explore", entries: tracks.map(CatalogEntry.track))
                ]
            } else {
                online = [CatalogShelf(id: 0, title: "New music", entries: [.collection(entry)])]
            }
            loading = false
            return
        }
        #endif
        if online.isEmpty, explore.isEmpty, genres.isEmpty {
            let cached = await HomeFeedCache.shared.readAll()
            guard !Task.isCancelled else { return }
            for feed in Feed.allCases {
                if let shelves = cached[feed.rawValue] { publish(shelves, for: feed) }
            }
        }

        await withTaskGroup(of: (Feed, [CatalogShelf]).self) { group in
            for source in Feed.allCases {
                group.addTask {
                    let data: [CatalogShelf]?
                    if source == .genres { data = try? await Catalog.discoveryGenres() }
                    else { data = try? await Catalog.discovery(explore: source == .explore) }
                    return (source, data ?? [])
                }
            }
            for await (source, items) in group {
                guard !Task.isCancelled, !items.isEmpty else { continue }
                publish(items, for: source)
                await HomeFeedCache.shared.write(items, for: source.rawValue)
            }
        }
        if !Task.isCancelled { loading = false }
    }

    private func publish(_ shelves: [CatalogShelf], for feed: Feed) {
        switch feed {
        case .home: online = shelves
        case .explore: explore = shelves
        case .genres: genres = shelves
        }
    }

    private func heroPill(_ title: String, icon: String) -> some View {
        Label(title, systemImage: icon).font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.black.opacity(0.84))
            .padding(.horizontal, 12).frame(height: 30)
            .background(.white.opacity(0.76), in: Capsule())
    }
}

struct RecordingSectionLabel: View {
    let title: String
    var body: some View {
        HStack(spacing: 6) {
            Text(title).font(.system(size: 16, weight: .semibold))
            Image(systemName: "chevron.right").font(.system(size: 9, weight: .semibold))
                .foregroundStyle(.white.opacity(0.53))
        }
    }
}

struct RecordingRail: View {
    let title: String
    let entries: [CatalogEntry]
    var liked: [Track] = []
    var context: String? = nil
    var contextTitle: String? = nil
    var contextArtwork: URL? = nil
    var coverSize: CGFloat = 128

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            NavigationLink {
                RecordingEntries(title: title, entries: entries)
            } label: {
                if let context, let contextTitle {
                    HStack(spacing: 8) {
                        if let contextArtwork {
                            RecordingArt(url: contextArtwork, pixels: 120)
                                .frame(width: 27, height: 27).clipShape(Circle())
                                .accessibilityHidden(true)
                        }
                        VStack(alignment: .leading, spacing: 1) {
                            Text(context).font(.system(size: 11)).foregroundStyle(.white.opacity(0.56))
                            RecordingSectionLabel(title: contextTitle)
                        }
                    }
                } else {
                    RecordingSectionLabel(title: title)
                }
            }.buttonStyle(.plain).padding(.horizontal, 23)
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: 13) {
                    if !liked.isEmpty {
                        NavigationLink {
                            RecordingTrackList(title: "Liked", tracks: liked)
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                RoundedRectangle(cornerRadius: 22)
                                    .fill(LinearGradient(colors: [Color(red: 0.47, green: 0.43, blue: 0.29), Color(red: 0.58, green: 0.24, blue: 0.16)], startPoint: .topTrailing, endPoint: .bottomLeading))
                                    .overlay { Image(systemName: "heart").font(.system(size: 39, weight: .medium)) }
                                    .frame(width: 128, height: 128)
                                Text("Liked").font(.system(size: 13, weight: .semibold))
                                Text("\(liked.count) songs").font(.system(size: 11)).foregroundStyle(.white.opacity(0.53))
                            }
                        }.buttonStyle(.plain)
                    }
                    ForEach(entries.prefix(15)) { entry in
                        RecordingEntryAction(entry: entry) {
                            VStack(alignment: .leading, spacing: 4) {
                                RecordingArt(url: entry.artwork, fileName: entry.track?.filename, track: entry.track)
                                    .frame(width: coverSize, height: coverSize)
                                    .clipShape(.rect(cornerRadius: coverSize < 120 ? 18 : 22))
                                Text(entry.title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                                Text(entry.detail).font(.system(size: 11)).foregroundStyle(.white.opacity(0.53)).lineLimit(1)
                            }.frame(width: coverSize, alignment: .leading)
                        }
                    }
                }.padding(.horizontal, 23)
            }.scrollIndicators(.hidden)
        }
    }
}

private actor HomeFeedCache {
    static let shared = HomeFeedCache()

    private struct Snapshot: Codable {
        let timestamp: Date
        let shelves: [CatalogShelf]
    }

    func readAll() -> [String: [CatalogShelf]] {
        var result: [String: [CatalogShelf]] = [:]
        let cutoff = Date().addingTimeInterval(-4 * 60 * 60)
        for key in ["home", "explore", "genres"] {
            guard let data = try? Data(contentsOf: file(for: key)),
                  let snapshot = try? JSONDecoder().decode(Snapshot.self, from: data),
                  snapshot.timestamp >= cutoff else { continue }
            result[key] = snapshot.shelves
        }
        return result
    }

    func write(_ shelves: [CatalogShelf], for key: String) {
        let bounded = shelves.prefix(8).compactMap { shelf -> CatalogShelf? in
            let entries = Array(shelf.entries.prefix(16).filter { $0.track?.media == nil })
            guard !entries.isEmpty else { return nil }
            return CatalogShelf(id: shelf.id, title: shelf.title, entries: entries)
        }
        guard !bounded.isEmpty,
              let data = try? JSONEncoder().encode(Snapshot(timestamp: Date(), shelves: bounded)) else { return }
        try? data.write(to: file(for: key), options: .atomic)
    }

    private func file(for key: String) -> URL {
        URL.cachesDirectory.appendingPathComponent("recording-home-v1-\(key).json")
    }
}

private struct HomeCoverReel: View, Animatable {
    let tracks: [Track]
    var position: Double
    let size: CGSize

    var animatableData: Double {
        get { position }
        set { position = newValue }
    }

    private func track(at index: Int) -> Track {
        tracks[(index % tracks.count + tracks.count) % tracks.count]
    }

    var body: some View {
        if !tracks.isEmpty {
            let base = Int(floor(position))
            let progress = position - Double(base)
            let cell = size.width * 0.56
            let stride = cell + 12
            let current = track(at: base)
            ZStack {
                RecordingArt(url: current.artwork, fileName: current.filename, pixels: 270, track: current)
                    .overlay {
                        let next = track(at: base + 1)
                        RecordingArt(url: next.artwork, fileName: next.filename, pixels: 270, track: next)
                            .opacity(progress)
                    }
                    .scaleEffect(1.22)
                    .blur(radius: 35)
                    .overlay {
                        LinearGradient(stops: [.init(color: .black.opacity(0.70), location: 0),
                                               .init(color: .clear, location: 0.46)],
                                       startPoint: .top, endPoint: .bottom)
                    }
                HStack(spacing: 0) {
                    Image(systemName: "play.fill")
                        .font(.system(size: 76, weight: .black))
                        .foregroundStyle(.pink.opacity(0.82))
                        .frame(maxWidth: .infinity)
                    ZStack {
                        ForEach((base - 1)...(base + 2), id: \.self) { index in
                            let item = track(at: index)
                            let displacement = Double(index) - position
                            RecordingArt(url: item.artwork, fileName: item.filename, pixels: 560, track: item)
                                .frame(width: cell, height: cell)
                                .clipShape(.rect(cornerRadius: 26))
                                .opacity(max(0.46, 1 - abs(displacement) * 0.54))
                                .offset(y: displacement * stride)
                        }
                    }
                    .frame(width: cell, height: size.height * 0.81)
                    .offset(x: 9, y: -8)
                }
                .frame(maxHeight: .infinity, alignment: .top)
                .mask {
                    LinearGradient(stops: [.init(color: .white, location: 0.60),
                                           .init(color: .white.opacity(0.86), location: 0.75),
                                           .init(color: .clear, location: 1)],
                                   startPoint: .top, endPoint: .bottom)
                }
            }
            .frame(width: size.width, height: size.height)
            .clipped()
        }
    }
}
