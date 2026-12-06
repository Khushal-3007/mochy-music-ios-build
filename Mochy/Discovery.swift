import SwiftUI
import UIKit

struct DiscoveryScreen: View {
    private enum Feed: CaseIterable, Equatable, Sendable {
        case home, explore, genres
    }

    private struct HeroCycle: Equatable {
        let ids: [String]
        let motion: MochyMotion
        let appearance: HomeAppearance
    }

    @EnvironmentObject private var library: Library
    @EnvironmentObject private var player: Player
    @AppStorage("discovery.cache.v1") private var cache = Data()
    @AppStorage("discovery.explore.v1") private var exploreCache = Data()
    @AppStorage("discovery.genres.v1") private var genresCache = Data()
    @AppStorage(HomeAppearance.key) private var appearance = HomeAppearance.mochyy
    @AppStorage(CoverRounding.key) private var rounding = CoverRounding.standard
    @State private var home: [CatalogShelf] = []
    @State private var explore: [CatalogShelf] = []
    @State private var genres: [CatalogShelf] = []
    @State private var picked: [CatalogShelf] = []
    @State private var heroIndex: Int? = 0
    @State private var heroVisible = true
    @State private var heroScrollPercent = 0
    @Environment(\.mochyMotion) private var motion
    private var reduceMotion: Bool { !motion.enabled }
    @State private var loading = false
    @State private var loaded = false
    @State private var initialLoadFinished = false
    var openProfile: () -> Void

    var body: some View {
        GeometryReader { frame in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if appearance == .mochyy {
                        heroArea(height: max(320, min(620, (frame.size.height + frame.safeAreaInsets.top) * 0.61)))
                    } else {
                        compactHome(width: frame.size.width, topInset: frame.safeAreaInsets.top)
                    }
                    if appearance == .mochyy && isResolvingFirstHero {
                        HomeSkeletonWave {
                            VStack(alignment: .leading, spacing: 34) {
                                sectionSkeleton
                                sectionSkeleton
                            }
                        }
                        .accessibilityHidden(true)
                        .transition(.opacity)
                        .mochyLaunchRise(2)
                    }
                    VStack(alignment: .leading, spacing: 25) {
                        if !recent.isEmpty { CatalogRail(title: "Recently Played", entries: recent.map(CatalogEntry.track)) }
                        let ranked = rankedHomeTracks
                        let columnWidth = frame.size.width * 0.475 >= 320
                            ? frame.size.width * 0.475 : frame.size.width * 0.76
                        if !ranked.isEmpty {
                            homeTrackGrid("Most Played", tracks: ranked, width: columnWidth, ranked: true) {
                                TrackList(title: "Most Played", tracks: ranked)
                            }
                        }
                        ForEach(picked) { shelf in
                            CatalogRail(title: shelf.title, entries: shelf.entries)
                        }
                        if !recent.isEmpty {
                            homeTrackGrid("History", tracks: recent, width: columnWidth, ranked: false) {
                                HistoryScreen()
                            }
                        }
                        if !genres.isEmpty {
                            MochySectionHeading(title: "Try something new")
                                .padding(.horizontal, MochyUI.margin)
                            ForEach(genres) { shelf in
                                CatalogRail(title: shelf.title, entries: shelf.entries)
                            }
                        }
                        ForEach(Array(visibleShelves.enumerated()), id: \.offset) { _, shelf in
                            CatalogRail(title: shelf.title, entries: shelf.entries)
                        }
                        if !explore.isEmpty {
                            NavigationLink {
                                HomeExploreScreen(shelves: explore)
                            } label: {
                                MochyPageCard(title: "Explore", detail: nil, icon: "safari")
                            }.buttonStyle(.plain)
                                .padding(.horizontal, MochyUI.margin)
                        }
                    }.padding(.bottom, 14).mochyLaunchRise(2)
                }
                .animation(motion.animate(.linear(duration: 0.28)), value: isResolvingFirstHero)
            }
            .scrollIndicators(.hidden)
            .coordinateSpace(name: "mochy-home-scroll")
            .ignoresSafeArea(edges: .top)
            .overlay(alignment: .top) {
                if appearance == .mochyy { homeHeader }
            }
        }
        .foregroundStyle(.white)
        .background(MochyUI.page.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .refreshable { await reload() }
        .task { if !loaded { await reload() } }
        .task(id: seeds.map(\.id)) { await loadPicks(seeds) }
        .task(id: HeroCycle(ids: heroes.map(\.entry.id), motion: motion, appearance: appearance)) {
            heroIndex = 0
            guard appearance == .mochyy, !reduceMotion, heroes.count > 1 else { return }
            while !Task.isCancelled {
                do { try await Task.sleep(for: .milliseconds(5500)) } catch { return }
                guard !Task.isCancelled else { return }
                guard heroVisible, !heroes.isEmpty else { continue }
                withAnimation(motion.animate(.timingCurve(0.32, 0, 0.15, 1, duration: 1.15))) {
                    heroIndex = ((heroIndex ?? 0) + 1) % heroes.count
                }
            }
        }
    }

    private var visibleShelves: [CatalogShelf] {
        if home.isEmpty { return Array(explore.prefix(3)) }
        return home + explore.filter { $0.title.localizedCaseInsensitiveContains("trending") ||
                                $0.title.localizedCaseInsensitiveContains("new albums") }
    }

    private struct HeroCard {
        let entry: CatalogEntry
        let reason: String
    }

    private var isResolvingFirstHero: Bool { heroes.isEmpty && !initialLoadFinished }

    private var heroes: [HeroCard] {
        var seen = Set<String>()
        let own = recent.map { HeroCard(entry: .track($0), reason: "Recently played") }
        let shelves = (picked + visibleShelves + genres).flatMap { shelf in
            shelf.entries.prefix(2).map { HeroCard(entry: $0, reason: shelf.title) }
        }
        let unique = (own + shelves).filter { $0.entry.artwork != nil && seen.insert($0.entry.id).inserted }
        return Array(unique.prefix(7))
    }

    private var seeds: [Track] { ListeningTaste(library.data).seeds(in: library.data) }

    private var recent: [Track] {
        var seen = Set<String>()
        let unique = library.data.history.filter { seen.insert($0.trackID).inserted }
        return Array(unique.lazy.compactMap { library.data.tracks[$0.trackID] }.prefix(14))
    }

    private var mostPlayed: [Track] {
        tracksByPlayCount(library.data.history)
    }

    private var rankedHomeTracks: [Track] {
        let cutoff = Date().addingTimeInterval(-30 * 24 * 60 * 60)
        return Array(tracksByPlayCount(library.data.history.filter { $0.date >= cutoff }).prefix(20))
    }

    private func tracksByPlayCount(_ history: [Played]) -> [Track] {
        let counts = Dictionary(grouping: history, by: \.trackID).mapValues(\.count)
        return counts.keys.sorted {
            let left = counts[$0, default: 0]
            let right = counts[$1, default: 0]
            return left == right ? $0 < $1 : left > right
        }.compactMap { library.data.tracks[$0] }
    }

    private func homeTrackGrid<Destination: View>(
        _ title: String, tracks: [Track], width: CGFloat, ranked: Bool,
        @ViewBuilder destination: () -> Destination
    ) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            NavigationLink {
                destination()
            } label: {
                HStack {
                    MochySectionHeading(title: title)
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                }
            }.buttonStyle(.plain).padding(.horizontal, MochyUI.margin)

            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: 39) {
                    ForEach(Array(stride(from: 0, to: tracks.count, by: 3)), id: \.self) { start in
                        VStack(spacing: 6) {
                            ForEach(start..<min(start + 3, tracks.count), id: \.self) { index in
                                HStack(spacing: 7) {
                                    if ranked {
                                        Text((index + 1).formatted())
                                            .font(MochyUI.font(19, .bold))
                                            .foregroundStyle(MochyUI.secondary)
                                            .monospacedDigit()
                                            .frame(width: 28, alignment: .leading)
                                    }
                                    TrackRow(track: tracks[index], context: tracks, radio: true)
                                }.frame(minHeight: 54)
                            }
                        }.frame(width: width)
                    }
                }
                .scrollTargetLayout()
                .padding(.horizontal, MochyUI.margin)
            }
            .scrollTargetBehavior(.viewAligned)
            .scrollIndicators(.hidden)
        }
    }

    private var startListening: [Track] {
        var seen = Set<String>()
        let ordered = [player.track].compactMap { $0 } + recent + mostPlayed
            + library.data.liked.compactMap { library.data.tracks[$0] }
        return Array(ordered.lazy.filter { seen.insert($0.id).inserted }.prefix(18))
    }

    private enum HopInItem: Identifiable {
        case track(Track)
        case playlist(Playlist)

        var id: String {
            switch self {
            case .track(let track): return "track:" + track.id
            case .playlist(let playlist): return "playlist:" + playlist.id.uuidString
            }
        }
    }

    private var hopInItems: [HopInItem] {
        let history = recent.map(HopInItem.track) + [player.track].compactMap { $0 }.map(HopInItem.track)
        let playlists = library.data.playlists.filter { !$0.tracks.isEmpty }.map(HopInItem.playlist)
        var seen = Set<String>()
        return Array((history + playlists + mostPlayed.map(HopInItem.track))
            .lazy.filter { seen.insert($0.id).inserted }.prefix(6))
    }

    @ViewBuilder private func compactHome(width: CGFloat, topInset: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                MochyGlyph(name: "MochyMark", width: 27, height: 28).mochyLaunchMark()
                Spacer()
                ProfileAvatar(action: openProfile)
            }
            .padding(.horizontal, MochyUI.margin)
            if appearance == .listenNow {
                let songs = startListening
                MochySectionHeading(title: "Start listening").padding(.horizontal, MochyUI.margin)
                ScrollView(.horizontal) {
                    LazyHStack(alignment: .top, spacing: 16) {
                        ForEach(Array(stride(from: 0, to: songs.count, by: 3)), id: \.self) { start in
                            VStack(spacing: 6) {
                                ForEach(songs[start..<min(start + 3, songs.count)]) { track in
                                    TrackRow(track: track, context: songs, radio: true).frame(minHeight: 54)
                                }
                            }
                            .frame(width: width * 0.475 >= 320 ? width * 0.475 : width * 0.76)
                        }
                    }.padding(.horizontal, MochyUI.margin)
                }.scrollIndicators(.hidden)
            } else {
                let columns = width >= 600 ? 3 : 2
                MochySectionHeading(title: "Hop in").padding(.horizontal, MochyUI.margin)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: columns), spacing: 10) {
                    ForEach(hopInItems.prefix(columns * 2)) { item in hopInTile(item) }
                }.padding(.horizontal, MochyUI.margin)
            }
        }
        .padding(.top, topInset + 12).padding(.bottom, 34)
        .accessibilityIdentifier(appearance == .listenNow ? "mochy-home-listen-now" : "mochy-home-hop-in")
    }

    @ViewBuilder private func hopInTile(_ item: HopInItem) -> some View {
        switch item {
        case .track(let track):
            Button { player.startRadio(track) } label: {
                hopInLabel(track.title, detail: track.artist, track: track)
            }.buttonStyle(.plain)
        case .playlist(let playlist):
            NavigationLink {
                PlaylistScreen(id: playlist.id)
            } label: {
                hopInLabel(playlist.name, detail: "\(playlist.tracks.count) songs",
                           track: playlist.tracks.first.flatMap { library.data.tracks[$0] })
            }.buttonStyle(.plain)
        }
    }

    private func hopInLabel(_ title: String, detail: String, track: Track?) -> some View {
        HStack(spacing: 11) {
            if let track { Cover(track: track, size: 60) }
            else { Image(systemName: "music.note.list").frame(width: 60, height: 60) }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(MochyUI.font(13.5, .semibold)).lineLimit(1)
                Text(detail).font(MochyUI.font(11)).foregroundStyle(.white.opacity(0.5)).lineLimit(1)
            }.frame(maxWidth: .infinity, alignment: .leading).padding(.trailing, 11)
        }
        .frame(height: 60)
        .background(Color(hex: 0x1A1A1C), in: RoundedRectangle(cornerRadius: CoverRounding.radius(rounding, scale: 0.65, cap: 18)))
    }

    private func heroArea(height: CGFloat) -> some View {
        ZStack(alignment: .top) {
            if !heroes.isEmpty {
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 0) {
                        ForEach(Array(heroes.enumerated()), id: \.element.entry.id) { index, card in
                            featured(card).containerRelativeFrame(.horizontal).id(index)
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollIndicators(.hidden)
                .scrollTargetBehavior(.paging)
                .scrollPosition(id: $heroIndex)
                .transition(heroReveal)
            } else if initialLoadFinished {
                quietHero
                    .transition(heroReveal)
            } else {
                heroSkeleton
                    .mochyLaunchRise(1)
                    .transition(.opacity)
            }
        }
        .frame(height: height)
        .background {
            GeometryReader { geometry in
                let offset = geometry.frame(in: .named("mochy-home-scroll")).minY
                let percent = Int((min(1, max(0, -offset / height)) * 100).rounded())
                Color.clear.onChange(of: percent, initial: true) { _, value in
                    heroScrollPercent = value
                    heroVisible = value <= 8
                }
            }
        }
    }

    // Android HomeScreen keeps this row pinned while the hero scrolls behind it.
    private var homeHeader: some View {
        let scrolled = heroScrollPercent > 50
        return HStack {
            ZStack(alignment: .leading) {
                MochyGlyph(name: "MochyMark", width: 31, height: 34)
                    .mochyLaunchMark()
                    .opacity(scrolled ? 0 : 1)
                    .scaleEffect(scrolled ? 0.75 : 1, anchor: .leading)
                    .blur(radius: scrolled ? 15 : 0)
                    .accessibilityHidden(scrolled)
                Text("Home")
                    .font(MochyUI.font(32, .bold, relative: .largeTitle))
                    .tracking(-1.92).lineLimit(1)
                    .opacity(scrolled ? 1 : 0)
                    .blur(radius: scrolled ? 0 : 15)
                    .accessibilityHidden(!scrolled)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("mochy-home-pinned-title")
            }.allowsHitTesting(false)
            Spacer()
            ProfileAvatar(action: openProfile)
                .scaleEffect(scrolled ? 0.9 : 1, anchor: .trailing)
        }
        .padding(.leading, MochyUI.margin)
        .padding(.trailing, MochyUI.margin + 6)
        .padding(.top, 14).padding(.bottom, 16)
        .animation(motion.animate(.timingCurve(0.4, 0, 0.2, 1, duration: 0.6)), value: scrolled)
        .background(alignment: .bottom) {
            LinearGradient(stops: [
                .init(color: .black.opacity(0.9), location: 0),
                .init(color: .black.opacity(0.6), location: 0.3),
                .init(color: .black.opacity(0.3), location: 0.6),
                .init(color: .clear, location: 1),
            ], startPoint: .top, endPoint: .bottom)
            .opacity(Double(heroScrollPercent) / 100)
            .ignoresSafeArea(edges: .top)
            .allowsHitTesting(false)
        }
    }

    private var heroReveal: AnyTransition {
        guard motion.enabled else { return .identity }
        return .asymmetric(
            insertion: .opacity.combined(with: .offset(x: 0, y: 20))
                .animation(motion.animate(.timingCurve(0.2, 0, 0, 1, duration: 0.52).delay(0.4))),
            removal: .opacity
        )
    }

    // HeroBones and HomeSectionBones share the source's loading color and vertical wave.
    private var heroSkeleton: some View {
        HomeSkeletonWave {
            LinearGradient(colors: [homeSkeletonColor.opacity(0.12), .clear], startPoint: .top, endPoint: .bottom)
                .overlay(alignment: .bottomLeading) {
                    VStack(alignment: .leading, spacing: 0) {
                        homeBone(width: 72, height: 14).padding(.bottom, 8)
                        homeBone(width: 220, height: 22).padding(.bottom, 13)
                        homeBone(width: 93, height: 33)
                    }
                    .padding(.leading, 36)
                    .padding(.bottom, 64)
                }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading music")
        .accessibilityIdentifier("mochy-home-loading")
    }

    private var sectionSkeleton: some View {
        let size: CGFloat = 137
        return VStack(alignment: .leading, spacing: 14) {
            homeBone(width: 128, height: 15)
            GeometryReader { frame in
                HStack(spacing: 15) {
                    ForEach(0..<3) { _ in
                        VStack(alignment: .leading, spacing: 0) {
                            homeBone(width: size, height: size, radius: CoverRounding.radius(rounding))
                                .padding(.bottom, 8)
                            homeBone(width: size * 0.62, height: 15).padding(.bottom, 3)
                            homeBone(width: size * 0.28, height: 11)
                        }
                    }
                }
                .fixedSize(horizontal: true, vertical: false)
                .frame(width: frame.size.width, alignment: .leading)
                .clipped()
            }
            .frame(height: size + 37)
        }
        .padding(.leading, 36)
    }

    private func homeBone(width: CGFloat, height: CGFloat, radius: CGFloat = 20) -> some View {
        RoundedRectangle(cornerRadius: radius)
            .fill(homeSkeletonColor)
            .frame(width: width, height: height)
    }

    // QuietHero in the Android HeroCarousel.kt.
    private var quietHero: some View {
        LinearGradient(colors: [.white.opacity(0.06), .clear], startPoint: .top, endPoint: .bottom)
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Nothing here yet")
                        .font(MochyUI.font(16, .bold, relative: .subheadline))
                        .tracking(-0.96)
                        .foregroundStyle(.white.opacity(0.69))
                        .lineLimit(1)
                    Text("Play something and it shows up here")
                        .font(MochyUI.font(24, .bold, relative: .title2))
                        .tracking(-1.44)
                        .lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 36)
                .padding(.bottom, 64)
            }
    }

    private func featured(_ card: HeroCard) -> some View {
        let entry = card.entry
        return GeometryReader { geometry in
            ZStack(alignment: .bottomLeading) {
                CatalogArtwork(url: entry.artwork, artist: false, pixels: 1200)
                    .frame(width: geometry.size.width, height: geometry.size.height)
                    .clipped()
                LinearGradient(stops: [.init(color: .black.opacity(0.55), location: 0),
                                       .init(color: .clear, location: 0.36),
                                       .init(color: .black.opacity(0.35), location: 0.62),
                                       .init(color: .black, location: 1)],
                               startPoint: .top, endPoint: .bottom)
                VStack(alignment: .leading, spacing: 4) {
                    if !card.reason.isEmpty {
                        Text(card.reason).font(MochyUI.font(15, .semibold))
                            .foregroundStyle(.white.opacity(0.69)).lineLimit(1)
                    }
                    Text(entry.title).font(MochyUI.font(24, .bold, relative: .title2)).tracking(-0.9).lineLimit(2)
                    CatalogEntryAction(entry: entry) {
                        HStack(spacing: 5) {
                            if entry.track != nil { Image(systemName: "play.fill").font(.system(size: 10)) }
                            Text(entry.track == nil ? "View" : "Play").font(MochyUI.font(14, .semibold))
                            if entry.track == nil { Image(systemName: "arrow.right").font(.system(size: 11, weight: .medium)) }
                        }
                        .foregroundStyle(Color(hex: 0x2F2F2F))
                        .padding(.horizontal, 16).frame(height: 32)
                        .background(Color.white.opacity(0.68), in: Capsule())
                    }
                    .accessibilityIdentifier("mochy-home-feature-action")
                    .padding(.top, 7)
                }
                .foregroundStyle(.white)
                .padding(.horizontal, MochyUI.margin + 7)
                .padding(.bottom, 40)
            }
            .clipped()
        }
    }

    private func loadPicks(_ seeds: [Track]) async {
        let taste = ListeningTaste(library.data)
        let fetched = await withTaskGroup(of: (Int, [Track]).self) { group in
            for (index, seed) in seeds.enumerated() {
                group.addTask { (index, (try? await Catalog.related(to: seed)) ?? []) }
            }
            var rows: [(Int, [Track])] = []
            for await row in group { rows.append(row) }
            return rows.sorted { $0.0 < $1.0 }
        }
        guard !Task.isCancelled else { return }
        var shown: [Track] = []
        picked = fetched.compactMap { index, candidates in
            let songs = taste.station(candidates, after: shown + seeds, limit: 10)
            guard songs.count >= 4 else { return nil }
            shown.append(contentsOf: songs)
            return CatalogShelf(id: index, title: "Because you played \(seeds[index].title)",
                               entries: songs.map(CatalogEntry.track))
        }
    }

    private func reload() async {
        guard !loading else { return }
        loading = true
        defer { loading = false }
        if Self.testFeed == nil {
            let decoder = JSONDecoder()
            if home.isEmpty { home = (try? decoder.decode([CatalogShelf].self, from: cache)) ?? [] }
            if explore.isEmpty { explore = (try? decoder.decode([CatalogShelf].self, from: exploreCache)) ?? [] }
            if genres.isEmpty { genres = (try? decoder.decode([CatalogShelf].self, from: genresCache)) ?? [] }
        }
        await withTaskGroup(of: (Feed, [CatalogShelf]).self) { group in
            for feed in Feed.allCases {
                group.addTask { (feed, (try? await Self.discovery(feed)) ?? []) }
            }
            for await (feed, fresh) in group {
                guard !Task.isCancelled, !fresh.isEmpty else { continue }
                let encoded = Self.testFeed == nil ? (try? JSONEncoder().encode(fresh)) : nil
                switch feed {
                case .home:
                    home = fresh
                    if let encoded { cache = encoded }
                case .explore:
                    explore = fresh
                    if let encoded { exploreCache = encoded }
                case .genres:
                    genres = fresh
                    if let encoded { genresCache = encoded }
                }
            }
        }
        if !Task.isCancelled {
            loaded = !home.isEmpty || !explore.isEmpty || !genres.isEmpty
            initialLoadFinished = true
        }
    }

    private nonisolated static var testFeed: String? {
        #if DEBUG
        ProcessInfo.processInfo.environment["MOCHY_UI_TEST_HOME"]
            ?? (ProcessInfo.processInfo.environment["MOCHY_UI_TEST_OFFLINE_HOME"] == "1" ? "offline" : nil)
        #else
        nil
        #endif
    }

    private nonisolated static func discovery(_ feed: Feed) async throws -> [CatalogShelf] {
        if testFeed == "offline" {
            try await Task.sleep(for: .seconds(8))
            throw URLError(.notConnectedToInternet)
        }
        #if DEBUG
        if testFeed == "explore-only" {
            guard feed == .explore else {
                try await Task.sleep(for: .seconds(8))
                return []
            }
            let collection = CatalogCollection(id: "fixture", title: "New releases fixture", detail: "",
                                               filter: .albums,
                                               artwork: URL(string: "https://fixture.invalid/artwork.png"))
            return ["Release picks", "Recent album picks", "More releases"].enumerated().map {
                CatalogShelf(id: $0.offset, title: $0.element, entries: [.collection(collection)])
            }
        }
        #endif
        switch feed {
        case .home: return try await Catalog.discovery(explore: false)
        case .explore: return try await Catalog.discovery(explore: true)
        case .genres: return try await Catalog.discoveryGenres()
        }
    }
}

private let homeSkeletonColor = Color(hex: 0xD9D9D9).opacity(0.22)

private struct HomeSkeletonWave<Content: View>: View {
    @Environment(\.mochyMotion) private var motion
    @State private var start = Date()
    @ViewBuilder var content: () -> Content

    var body: some View {
        content().mask {
            if motion.enabled {
                TimelineView(.animation) { context in
                    let cycle = context.date.timeIntervalSince(start) / motion.seconds(2)
                    let phase = cycle - floor(cycle)
                    let center = -0.8 + phase * 2.6
                    LinearGradient(
                        colors: [.white.opacity(0.45), .white, .white.opacity(0.45)],
                        startPoint: UnitPoint(x: 0.5, y: center - 0.8),
                        endPoint: UnitPoint(x: 0.5, y: center + 0.8)
                    )
                }
            } else {
                Color.white
            }
        }
    }
}

private struct HomeExploreScreen: View {
    let shelves: [CatalogShelf]

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 25) {
                ForEach(shelves) { shelf in CatalogRail(title: shelf.title, entries: shelf.entries) }
            }.padding(.vertical, 18)
        }
        .foregroundStyle(.white)
        .background(MochyUI.page.ignoresSafeArea())
        .navigationTitle("Explore")
    }
}

struct CategoryChip: View {
    let title: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title).font(MochyUI.font(14, .semibold))
                .padding(.horizontal, 15).padding(.vertical, 9)
                .foregroundStyle(selected ? .black : .white)
                .background(selected ? Color.white : MochyUI.tileHigh, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct CatalogArtwork: View {
    let url: URL?
    let artist: Bool
    var pixels = 380

    var body: some View {
        RemoteArtwork(url: url, pixels: pixels) {
                Rectangle()
                    .fill(LinearGradient(colors: [Color(red: 0.25, green: 0.18, blue: 0.36),
                                                  Color(red: 0.13, green: 0.12, blue: 0.18)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                    .overlay { Image(systemName: artist ? "person.crop.circle" : "music.note").font(.title2).foregroundStyle(.white) }
        }.accessibilityHidden(true)
    }
}

struct CatalogEntryAction<LabelContent: View>: View {
    @EnvironmentObject private var player: Player
    let entry: CatalogEntry
    @ViewBuilder let label: () -> LabelContent

    var body: some View {
        switch entry {
        case .track(let track):
            Button { player.startRadio(track) } label: { label() }.buttonStyle(.plain)
        case .collection(let collection):
            NavigationLink { CollectionScreen(collection: collection) } label: { label() }.buttonStyle(.plain)
        }
    }
}

struct CatalogRail: View {
    @AppStorage(CoverRounding.key) private var rounding = CoverRounding.standard
    let title: String
    let entries: [CatalogEntry]

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            if !title.isEmpty {
                NavigationLink {
                    List {
                        ForEach(entries) { CatalogEntryRow(entry: $0, tracks: []) }
                    }.navigationTitle(title)
                } label: {
                    HStack {
                        Text(title).font(MochyUI.font(17, .semibold, relative: .headline))
                        Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    }
                }.buttonStyle(.plain).padding(.horizontal, MochyUI.margin)
            }
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: 13) {
                    ForEach(entries.prefix(16)) { entry in
                        CatalogEntryAction(entry: entry) {
                            VStack(alignment: .leading, spacing: 5) {
                                CatalogArtwork(url: entry.artwork, artist: entry.isArtist)
                                    .frame(width: 132, height: 132)
                                    .clipShape(RoundedRectangle(cornerRadius: entry.isArtist ? 66 : CoverRounding.radius(rounding)))
                                Text(entry.title).font(MochyUI.font(14, .semibold)).lineLimit(2)
                                if !entry.detail.isEmpty {
                                    Text(entry.detail).font(MochyUI.font(12)).foregroundStyle(MochyUI.secondary).lineLimit(1)
                                }
                            }.frame(width: 132, alignment: .leading)
                        }.accessibilityLabel(entry.title + (entry.detail.isEmpty ? "" : ", " + entry.detail))
                    }
                }.padding(.horizontal, MochyUI.margin)
            }.scrollIndicators(.hidden)
        }
    }

}

struct CatalogEntryRow: View {
    @AppStorage(CoverRounding.key) private var rounding = CoverRounding.standard
    let entry: CatalogEntry
    let tracks: [Track]
    var radio = true

    var body: some View {
        switch entry {
        case .track(let track):
            TrackRow(track: track, context: tracks, radio: radio)
        case .collection(let collection):
            NavigationLink { CollectionScreen(collection: collection) } label: {
                HStack(spacing: 12) {
                    CatalogArtwork(url: entry.artwork, artist: entry.isArtist)
                        .frame(width: 48, height: 48)
                        .clipShape(RoundedRectangle(cornerRadius: entry.isArtist ? 24 : CoverRounding.radius(rounding, scale: 0.56, cap: 20)))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(entry.title).font(MochyUI.font(14, .semibold)).lineLimit(2)
                        if !entry.detail.isEmpty {
                            Text(entry.detail).font(MochyUI.font(12)).foregroundStyle(MochyUI.secondary).lineLimit(1)
                        }
                    }
                }
            }
        }
    }
}

private extension CatalogEntry {
    var isArtist: Bool {
        if case .collection(let collection) = self { return collection.filter == .artists }
        return false
    }
}
