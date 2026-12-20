import SwiftUI
import UniformTypeIdentifiers

struct RecordingSearch: View {
    @EnvironmentObject private var library: Library
    @State private var query = ""
    @State private var submitted = ""
    @State private var filter = CatalogFilter.all
    @State private var revision = 0
    @State private var suggestions: [String] = []
    @State private var recommended: [CatalogEntry] = []
    @State private var suggestedTerm = ""
    @State private var results: [CatalogEntry] = []
    @State private var moods: [CatalogMood] = []
    @State private var moodsRevision = 0
    @State private var moodsBusy = true
    @State private var moodsFailed = false
    @State private var busy = false
    @State private var failed = false
    @FocusState private var focused: Bool
    #if DEBUG
    @State private var fixtureRetries = 0
    @State private var fixtureMoodAttempts = 0
    #endif
    var openProfile: () -> Void
    var onEditingChanged: (Bool) -> Void = { _ in }

    private struct Request: Equatable {
        let term: String
        let filter: CatalogFilter
        let revision: Int
    }

    private var draft: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var request: Request { Request(term: submitted, filter: filter, revision: revision) }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 15) {
                RecordingHeader(title: "Search", openProfile: openProfile)
                searchField
                if draft.isEmpty {
                    browse
                } else if draft != submitted {
                    draftResults
                } else {
                    submittedResults
                }
                RecordingBottomSpacer()
            }.padding(.horizontal, 23).padding(.top, 5)
        }
        .scrollDismissesKeyboard(.interactively)
        .accessibilityIdentifier("rebuild-search-screen")
        .onChange(of: focused) { _, editing in onEditingChanged(editing) }
        .task(id: moodsRevision) { await loadMoods() }
        .task(id: draft) { await loadSuggestions(for: draft) }
        .task(id: request) { await loadResults(for: request) }
    }

    private var searchField: some View {
        HStack(spacing: 6) {
            if focused {
                Button { focused = false } label: {
                    Image(systemName: "chevron.left").frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close search keyboard")
            } else {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary).padding(.leading, 12)
            }
            TextField("Search songs, artists, albums…", text: $query)
                .accessibilityIdentifier("rebuild-search")
                .focused($focused).submitLabel(.search).onSubmit { submit(query) }
            if !query.isEmpty {
                Button(action: clearSearch) {
                    Image(systemName: "xmark.circle.fill").frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.trailing, 4).frame(minHeight: 44).recordingPanel(radius: 22)
    }

    @ViewBuilder private var browse: some View {
        if let history = library.data.recentSearches, !history.isEmpty {
            Text("Search history").font(.headline).accessibilityAddTraits(.isHeader)
            ForEach(history.prefix(6), id: \.self) { term in
                HStack(spacing: 4) {
                    Button { submit(term) } label: {
                        Label(term, systemImage: "clock.arrow.circlepath")
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    Button {
                        library.change { $0.recentSearches?.removeAll { $0 == term } }
                    } label: {
                        Image(systemName: "xmark").font(.footnote.weight(.semibold))
                            .foregroundStyle(.secondary).frame(width: 44, height: 44)
                    }.buttonStyle(.plain).accessibilityLabel("Remove " + term + " from history")
                    Button {
                        query = term
                        focused = true
                    } label: {
                        Image(systemName: "arrow.up.left").font(.footnote.weight(.semibold))
                            .foregroundStyle(.secondary).frame(width: 44, height: 44)
                    }.buttonStyle(.plain).accessibilityLabel("Fill search with " + term)
                }
            }
        }
        if moodsBusy && moods.isEmpty {
            ProgressView("Loading categories").padding(.vertical, 20)
        } else if moodsFailed && moods.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("Couldn’t load categories").font(.headline)
                Text("You can still search for music or browse your library.").font(.subheadline).foregroundStyle(.secondary)
                Button("Retry categories") {
                    moodsBusy = true
                    moodsFailed = false
                    moodsRevision += 1
                }.buttonStyle(.bordered)
            }.padding(.vertical, 12)
        } else if moods.isEmpty {
            Text("Explore music by entering a search above.").font(.subheadline).foregroundStyle(.secondary)
        }
        ForEach(moodGroups, id: \.self) { group in
            Text(group).font(.headline).accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 7) {
                ForEach(moods.filter { $0.group == group }) { mood in
                    NavigationLink { RecordingCollection(collection: mood.collection) } label: {
                        moodCell(mood)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(mood.collection.title)
                }
            }
        }
    }

    @ViewBuilder private var draftResults: some View {
        Button { submit(query) } label: {
            Label("Search for \(draft)", systemImage: "magnifyingglass")
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
        }.buttonStyle(.plain)
        if suggestedTerm == draft {
            ForEach(suggestions, id: \.self) { title in
                Button { submit(title) } label: {
                    Label(title, systemImage: "arrow.turn.down.right").frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }.buttonStyle(.plain)
                    .accessibilityIdentifier("musicx-suggestion-" + title)
            }
        }
        let local = matchingLibrary(for: draft)
        librarySection(local)
        if suggestedTerm == draft {
            let localIDs = Set(local.map(\.id))
            let media = recommended.filter { !localIDs.contains($0.id) }
            if !media.isEmpty {
                Text("Suggested music").font(.headline).accessibilityAddTraits(.isHeader)
                ForEach(media) { entry in RecordingEntryRow(entry: entry) }
            }
        }
    }

    @ViewBuilder private var submittedResults: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 7) {
                ForEach(CatalogFilter.allCases) { item in
                    Button {
                        guard filter != item else { return }
                        filter = item
                        beginRequest()
                    } label: {
                        Text(item.rawValue)
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 13).frame(minHeight: 44)
                            .background(Color.indigo.opacity(item == filter ? 0.19 : 0.07), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(item == filter ? .isSelected : [])
                    .accessibilityIdentifier("musicx-filter-" + item.rawValue)
                }
            }
        }.scrollIndicators(.hidden)
        let local = (filter == .all || filter == .songs) ? matchingLibrary(for: submitted) : []
        librarySection(local)
        let localIDs = Set(local.map(\.id))
        let online = results.filter { !localIDs.contains($0.id) }
        if busy {
            ProgressView("Searching…").padding(.vertical, 23)
                .accessibilityIdentifier("musicx-search-loading")
        } else if failed {
            VStack(alignment: .leading, spacing: 10) {
                Text("Couldn’t load results").font(.headline)
                Text("Check your connection and try again.").font(.subheadline).foregroundStyle(.secondary)
                Button("Retry search", action: beginRequest).buttonStyle(.bordered)
            }.padding(.vertical, 12)
        } else if online.isEmpty && local.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text("No results for \(submitted)").font(.headline)
                Text("Try another title, artist, or album.").font(.subheadline).foregroundStyle(.secondary)
            }.padding(.vertical, 16)
        } else if !online.isEmpty {
            Text("Catalog results").font(.headline).accessibilityAddTraits(.isHeader)
            ForEach(online) { entry in RecordingEntryRow(entry: entry) }
        }
    }

    @ViewBuilder private func librarySection(_ tracks: [Track]) -> some View {
        if !tracks.isEmpty {
            Text("In your library").font(.headline).accessibilityAddTraits(.isHeader)
            ForEach(tracks) { track in RecordingTrackRow(track: track, context: tracks) }
        }
    }

    private func matchingLibrary(for term: String) -> [Track] {
        guard !term.isEmpty else { return [] }
        let store = library.data
        let ids = store.saved + store.liked + store.playlists.flatMap(\.tracks) + store.downloads.keys.sorted()
        var seen = Set<String>()
        return Array(ids.compactMap { id -> Track? in
            guard seen.insert(id).inserted, let track = store.tracks[id],
                  [track.title, track.artist, track.album ?? ""].joined(separator: " ").localizedCaseInsensitiveContains(term)
            else { return nil }
            return track
        }.prefix(12))
    }

    private func beginRequest() {
        results = []
        failed = false
        busy = !submitted.isEmpty
        revision += 1
    }

    private func clearSearch() {
        query = ""
        submitted = ""
        suggestions = []
        recommended = []
        suggestedTerm = ""
        filter = .all
        beginRequest()
    }

    private func submit(_ value: String) {
        let term = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else { return }
        query = term
        submitted = term
        filter = .all
        focused = false
        suggestions = []
        recommended = []
        suggestedTerm = ""
        beginRequest()
        library.change {
            let previous = ($0.recentSearches ?? []).filter { $0.caseInsensitiveCompare(term) != .orderedSame }
            $0.recentSearches = [term] + Array(previous.prefix(19))
        }
    }

    private func loadSuggestions(for term: String) async {
        guard !Task.isCancelled, draft == term else { return }
        suggestions = []
        recommended = []
        suggestedTerm = ""
        guard term.count > 1, term != submitted else { return }
        do {
            try await Task.sleep(for: .milliseconds(300))
            let incoming = try await searchSuggestions(term)
            guard !Task.isCancelled, draft == term, term != submitted else { return }
            var seen = Set<String>()
            suggestions = Array(incoming.queries.filter { seen.insert($0).inserted }.prefix(6))
            seen.removeAll()
            recommended = Array(incoming.recommendations.filter { seen.insert($0.id).inserted }.prefix(5))
            suggestedTerm = term
        } catch { }
    }

    private func loadResults(for active: Request) async {
        guard !active.term.isEmpty else { return }
        do {
            let entries = try await searchCatalog(active.term, filter: active.filter)
            guard !Task.isCancelled, active == request else { return }
            var seen = Set<String>()
            results = entries.filter { seen.insert($0.id).inserted }
        } catch {
            guard !Task.isCancelled, active == request else { return }
            failed = true
            results = []
        }
        busy = false
    }

    private func loadMoods() async {
        moodsBusy = true
        moodsFailed = false
        do {
            #if DEBUG
            if searchFixture {
                fixtureMoodAttempts += 1
                try await Task.sleep(for: .milliseconds(180))
                if fixtureMoodAttempts == 1 { throw MusicError.noStream }
                let collection = CatalogCollection(id: "musicx-fixture-mood", title: "Fixture category",
                                                   detail: "Test music", filter: .playlists, artwork: nil)
                moods = [CatalogMood(collection: collection, color: 0x5145A6, group: "Browse")]
                moodsBusy = false
                return
            }
            #endif
            let incoming = try await Catalog.moods()
            guard !Task.isCancelled else { return }
            moods = incoming
        } catch {
            guard !Task.isCancelled else { return }
            moodsFailed = true
        }
        moodsBusy = false
    }

    private var moodGroups: [String] {
        var unique = Set<String>()
        return moods.map(\.group).filter { unique.insert($0).inserted }
    }

    private func moodCell(_ mood: CatalogMood) -> some View {
        let color = Color(red: Double((mood.color >> 16) & 255) / 255,
                          green: Double((mood.color >> 8) & 255) / 255,
                          blue: Double(mood.color & 255) / 255)
        return ZStack(alignment: .leading) {
            LinearGradient(colors: [color.opacity(0.28), color.opacity(0.10)], startPoint: .topLeading, endPoint: .bottomTrailing)
                .background(Color(white: 0.14))
            HStack(spacing: 8) {
                Text(mood.collection.title).font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                Spacer(minLength: 4)
                if let artwork = mood.collection.artwork {
                    RecordingArt(url: artwork, pixels: 150)
                        .frame(width: 43, height: 43).clipShape(.rect(cornerRadius: 8))
                } else {
                    Image(systemName: "music.note.list")
                        .font(.title3.weight(.medium)).foregroundStyle(.white.opacity(0.8))
                        .frame(width: 32, height: 42)
                        .accessibilityHidden(true)
                }
            }.padding(12)
        }.frame(minHeight: 65).clipShape(.rect(cornerRadius: 12))
    }

    #if DEBUG
    private var searchFixture: Bool {
        ProcessInfo.processInfo.environment["MUSICX_SEARCH_TEST"] == "1"
    }
    private func fixtureTrack(_ number: Int) -> Track? {
        library.data.tracks.values.first { $0.title == "Home audio \(number)" }
    }
    #endif

    private func searchSuggestions(_ term: String) async throws -> Catalog.SearchSuggestions {
        #if DEBUG
        if searchFixture {
            try? await Task.sleep(for: .milliseconds(term.lowercased() == "alpha" ? 800 : 50))
            let track = fixtureTrack(term.lowercased() == "alpha" ? 1 : 2)
            return Catalog.SearchSuggestions(queries: [term + " suggestion"], recommendations: track.map { [.track($0)] } ?? [])
        }
        #endif
        return try await Catalog.suggestions(for: term)
    }

    private func searchCatalog(_ term: String, filter: CatalogFilter) async throws -> [CatalogEntry] {
        #if DEBUG
        if searchFixture {
            let normalized = term.lowercased()
            try? await Task.sleep(for: .milliseconds(normalized == "alpha" ? 950 : 100))
            if normalized == "retry" {
                try Task.checkCancellation()
                fixtureRetries += 1
                if fixtureRetries == 1 { throw MusicError.noStream }
            }
            if filter == .albums {
                let album = CatalogCollection(id: "musicx-fixture-album", title: "Fixture album",
                                              detail: "Test artist", filter: .albums, artwork: nil)
                return [.collection(album)]
            }
            guard filter == .all || filter == .songs else { return [] }
            let number = normalized == "alpha" ? 1 : normalized == "retry" ? 3 : 2
            return fixtureTrack(number).map { [.track($0)] } ?? []
        }
        #endif
        return try await Catalog.find(term, filter: filter)
    }
}

struct RecordingLibrary: View {
    @EnvironmentObject private var library: Library
    @State private var query = ""
    @State private var importing = false
    @State private var naming = false
    @State private var name = ""
    @State private var error: String?
    var openProfile: () -> Void

    private var songs: [Track] {
        var seen = Set<String>()
        return (library.data.saved + library.data.liked + library.data.playlists.flatMap(\.tracks))
            .compactMap { seen.insert($0).inserted ? library.data.tracks[$0] : nil }
    }
    private var liked: [Track] { library.data.liked.compactMap { library.data.tracks[$0] } }
    private var imported: [Track] { songs.filter { $0.source == .local } }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 11) {
                RecordingHeader(title: "Library", openProfile: openProfile)
                TextField("Search your library", text: $query)
                    .padding(.horizontal, 14).frame(height: 42).recordingPanel(radius: 21)
                    .accessibilityIdentifier("rebuild-library-search")
                if query.isEmpty {
                    VStack(alignment: .leading, spacing: 7) {
                        HStack(spacing: 7) {
                            filterChip("All", selected: true) {
                                RecordingTrackList(title: "All Songs", tracks: sortedSongs, alphabetical: true)
                            }
                            filterChip("Local & downloaded") {
                                RecordingTrackList(title: "Local & downloaded", tracks: songs.filter {
                                    $0.source == .local || library.data.downloads[$0.id] != nil
                                })
                            }
                            filterChip("Cached") {
                                RecordingTrackList(title: "Cached", tracks: songs.filter { library.data.downloads[$0.id] != nil })
                            }
                            filterChip("History") {
                                RecordingTrackList(title: "History", tracks: library.data.history.compactMap { library.data.tracks[$0.trackID] })
                            }
                        }
                        HStack(spacing: 7) {
                            filterChip("Genres") {
                                RecordingGroupList(title: "Genres", groups: Track.genreGroups(songs))
                            }
                            filterChip("Imported") { RecordingTrackList(title: "Imported", tracks: imported) }
                        }
                    }.padding(.top, 13)
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 7) {
                        tile("Songs", songs.count, songs.first) { RecordingTrackList(title: "All Songs", tracks: sortedSongs, alphabetical: true) }
                        tile("Playlists", library.data.playlists.count, library.data.playlists.first?.tracks.first.flatMap { library.data.tracks[$0] }) { playlistList }
                        tile("Albums", Set(songs.compactMap(\.album)).count, songs.first) {
                            RecordingGroupList(title: "Albums", groups: Dictionary(grouping: songs.filter { $0.album != nil }, by: { $0.album ?? "" }))
                        }
                        tile("Artists", Set(songs.map(\.artist).filter { !$0.isEmpty }).count, songs.last) {
                            RecordingGroupList(title: "Artists", groups: Dictionary(grouping: songs.filter { !$0.artist.isEmpty }, by: \.artist))
                        }
                    }
                    tile("Recently added", songs.count, songs.first) { RecordingTrackList(title: "Recently added", tracks: songs) }
                    tile("Liked", liked.count, liked.first) { RecordingTrackList(title: "Liked", tracks: liked) }
                    HStack {
                        Button("Import files", systemImage: "square.and.arrow.down") { importing = true }
                        Spacer()
                        Button("New playlist", systemImage: "plus") { name = ""; naming = true }
                    }.font(.system(size: 14, weight: .semibold)).padding(.vertical, 10)
                } else {
                    ForEach(songs.filter { ("\($0.title) \($0.artist)").localizedCaseInsensitiveContains(query) }) {
                        RecordingTrackRow(track: $0)
                    }
                }
                RecordingBottomSpacer()
            }.padding(.horizontal, 23).padding(.top, 5)
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.audio, .commaSeparatedText], allowsMultipleSelection: true) { result in
            Task {
                do { for file in try result.get() { try await library.importDocument(file) } }
                catch { self.error = error.localizedDescription }
            }
        }
        .alert("New playlist", isPresented: $naming) {
            TextField("Name", text: $name)
            Button("Create") {
                if let value = name.nonEmpty {
                    library.change { $0.playlists.append(Playlist(name: value)) }
                }
            }
            Button("Cancel", role: .cancel) {}
        }
        .alert("Import failed", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK") { error = nil }
        } message: { Text(error ?? "") }
    }

    private var sortedSongs: [Track] {
        songs.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    private var playlistList: some View {
        List {
            ForEach(library.data.playlists) { item in
                NavigationLink(item.name) {
                    RecordingTrackList(title: item.name, tracks: item.tracks.compactMap { library.data.tracks[$0] })
                }
            }
            Section { RecordingBottomSpacer().listRowBackground(Color.clear).listRowSeparator(.hidden) }
        }
        .navigationTitle("Playlists")
        .toolbar { Button("New playlist") { name = ""; naming = true } }
    }

    private func filterChip<Destination: View>(_ title: String, selected: Bool = false,
        @ViewBuilder destination: @escaping () -> Destination) -> some View {
        NavigationLink(destination: destination) {
            Text(title).font(.system(size: 13, weight: selected ? .semibold : .medium))
                .padding(.horizontal, 13)
                .frame(height: 33)
                .background(.white.opacity(selected ? 0.19 : 0.09), in: Capsule())
        }.buttonStyle(.plain)
    }

    private func tile<Destination: View>(_ title: String, _ count: Int, _ cover: Track?,
        @ViewBuilder destination: @escaping () -> Destination) -> some View {
        NavigationLink(destination: destination) {
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.system(size: 14, weight: .semibold))
                    Text(count.formatted()).font(.system(size: 27, weight: .bold)).foregroundStyle(.white.opacity(0.57))
                }
                Spacer()
                if let cover {
                    RecordingArt(url: cover.artwork, fileName: cover.filename, pixels: 180)
                        .frame(width: 56, height: 40).clipShape(.rect(cornerRadius: 9))
                        .rotationEffect(.degrees(-8)).offset(x: 9, y: 10)
                }
            }.padding(11).frame(maxWidth: .infinity, minHeight: title == "Recently added" || title == "Liked" ? 94 : 74, alignment: .leading)
                .recordingPanel(radius: 14).clipShape(.rect(cornerRadius: 14))
        }.buttonStyle(.plain)
    }
}

struct RecordingGroupList: View {
    let title: String
    let groups: [String: [Track]]
    var body: some View {
        List {
            if groups.isEmpty && title == "Genres" {
                Text("No genre tags found in your library").foregroundStyle(.secondary)
            }
            ForEach(groups.keys.sorted(), id: \.self) { name in
                NavigationLink(name) { RecordingTrackList(title: name, tracks: groups[name] ?? []) }
            }
            Section { RecordingBottomSpacer().listRowBackground(Color.clear).listRowSeparator(.hidden) }
        }.navigationTitle(title)
    }
}

struct RecordingTrackList: View {
    @EnvironmentObject private var player: Player
    let title: String
    let tracks: [Track]
    var alphabetical = false
    @State private var query = ""
    @State private var indexedLetter: String?
    private let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ#").map(String.init)

    private var visibleTracks: [Track] {
        guard alphabetical, let term = query.nonEmpty else { return tracks }
        return tracks.filter { "\($0.title) \($0.artist)".localizedCaseInsensitiveContains(term) }
    }

    var body: some View {
        let visible = visibleTracks
        let grouped = alphabetical ? Dictionary(grouping: visible, by: sectionLetter) : [:]
        ScrollViewReader { scroll in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 9) {
                    Text(visible.count == 1 ? "1 song" : "\(visible.count) songs").foregroundStyle(.secondary)
                    if let first = visible.first {
                        HStack {
                            Button("Play", systemImage: "play.fill") { player.start(first, in: visible) }
                            Button("Shuffle", systemImage: "shuffle") {
                                let shuffled = visible.shuffled()
                                if let next = shuffled.first { player.start(next, in: shuffled) }
                            }
                        }.buttonStyle(.bordered)
                    }
                    if alphabetical {
                        TextField("Search all songs", text: $query)
                            .padding(.horizontal, 14).frame(height: 40).recordingPanel(radius: 19)
                            .accessibilityIdentifier("library-all-songs-search")
                        if visible.isEmpty, query.nonEmpty != nil {
                            Text("No songs match your search").foregroundStyle(.secondary)
                        }
                        ForEach(alphabet, id: \.self) { letter in
                            if let songs = grouped[letter] {
                                Text(letter)
                                    .font(.headline)
                                    .accessibilityAddTraits(.isHeader)
                                    .id(letter)
                                trackRows(songs, queue: visible)
                            }
                        }
                    } else {
                        trackRows(visible, queue: visible)
                    }
                    RecordingBottomSpacer()
                }
                .padding(21)
                .padding(.trailing, alphabetical ? 17 : 0)
            }
            .scrollDismissesKeyboard(.interactively)
            .background {
                if alphabetical {
                    LinearGradient(colors: [Color(red: 0.22, green: 0.075, blue: 0.13), .black],
                                   startPoint: .top, endPoint: .bottom)
                        .ignoresSafeArea()
                }
            }
            .overlay(alignment: .trailing) {
                if alphabetical, !grouped.isEmpty {
                    letterIndex(grouped: grouped, scroll: scroll)
                }
            }
        }
        .navigationTitle(title)
    }

    private func trackRows(_ rows: [Track], queue: [Track]) -> some View {
        ForEach(Array(rows.enumerated()), id: \.offset) { _, track in
            RecordingTrackRow(track: track, context: queue, indexed: alphabetical)
        }
    }

    private func sectionLetter(_ track: Track) -> String {
        guard let title = track.title.nonEmpty,
              let first = title.folding(options: .diacriticInsensitive, locale: .current).uppercased().first,
              alphabet.contains(String(first)) else { return "#" }
        return String(first)
    }

    private func letterIndex(grouped: [String: [Track]], scroll: ScrollViewProxy) -> some View {
        let available = alphabet.filter { grouped[$0] != nil }
        return GeometryReader { geometry in
            let rowHeight = geometry.size.height / CGFloat(alphabet.count)
            VStack(spacing: 0) {
                ForEach(alphabet, id: \.self) { letter in
                    Button {
                        scroll.scrollTo(letter, anchor: .top)
                    } label: {
                        Text(letter).font(.system(size: 10, weight: .semibold))
                            .frame(width: 28, height: rowHeight)
                            .foregroundStyle(grouped[letter] == nil ? Color.white.opacity(0.35) : .white)
                    }
                    .buttonStyle(.plain)
                    .disabled(grouped[letter] == nil)
                    .accessibilityLabel("Jump to \(letter)")
                }
            }
            .contentShape(Rectangle())
            .simultaneousGesture(DragGesture(minimumDistance: 0).onChanged { drag in
                guard rowHeight > 0 else { return }
                let index = min(alphabet.count - 1, max(0, Int(drag.location.y / rowHeight)))
                let target = available.first { (alphabet.firstIndex(of: $0) ?? 0) >= index } ?? available.last
                if let target, target != indexedLetter {
                    indexedLetter = target
                    scroll.scrollTo(target, anchor: .top)
                }
            }.onEnded { _ in indexedLetter = nil })
        }
        .frame(width: 28, height: 378)
        .padding(.trailing, 4)
    }
}

struct RecordingTrackRow: View {
    @EnvironmentObject private var player: Player
    @EnvironmentObject private var library: Library
    let track: Track
    var context: [Track] = []
    var indexed = false

    var body: some View {
        HStack(spacing: 6) {
            Button {
                if context.isEmpty { player.startRadio(track) }
                else { player.start(track, in: context) }
            } label: { RecordingTrackLabel(track: track) }.buttonStyle(.plain)
                .accessibilityIdentifier((indexed ? "indexed-track-" : "track-") + track.id)
            Menu {
                Button("Play next") { player.append(track, next: true) }
                Button("Add to queue") { player.append(track) }
                Button(library.data.liked.contains(track.id) ? "Unlike" : "Like") { library.change { $0.like(track) } }
                Button("Save to library") { library.change { $0.save(track) } }
                if !library.data.playlists.isEmpty {
                    Menu("Add to playlist") {
                        ForEach(library.data.playlists) { playlist in
                            Button(playlist.name) {
                                library.change {
                                    guard let index = $0.playlists.firstIndex(where: { $0.id == playlist.id }),
                                          !$0.playlists[index].tracks.contains(track.id) else { return }
                                    $0.tracks[track.id] = track
                                    $0.playlists[index].tracks.append(track.id)
                                }
                            }
                        }
                    }
                }
                if library.data.downloads[track.id] != nil {
                    Button("Remove download", role: .destructive) { library.removeDownload(track) }
                } else if track.source != .local {
                    Button("Download") {
                        Task {
                            do { try await library.download(track) }
                            catch { library.error = error.localizedDescription }
                        }
                    }
                }
            } label: {
                Image(systemName: "ellipsis").font(.system(size: 15, weight: .bold))
                    .frame(width: 44, height: 44).background(Color.primary.opacity(0.055), in: Circle())
            }.accessibilityLabel("Options for " + track.title)
        }
    }
}

struct RecordingTrackLabel: View {
    let track: Track

    var body: some View {
        HStack(spacing: 9) {
            RecordingArt(url: track.artwork, fileName: track.filename, pixels: 180)
                .frame(width: 43, height: 43).clipShape(.rect(cornerRadius: 9))
            VStack(alignment: .leading, spacing: 3) {
                Text(track.title).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                Text(track.artist).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
        }.contentShape(Rectangle())
    }
}

struct RecordingEntryAction<Label: View>: View {
    let entry: CatalogEntry
    @ViewBuilder var label: () -> Label

    @EnvironmentObject private var player: Player

    var body: some View {
        switch entry {
        case .track(let track):
            Button { player.startRadio(track) } label: { label() }.buttonStyle(.plain)
        case .collection(let collection):
            NavigationLink { RecordingCollection(collection: collection) } label: { label() }.buttonStyle(.plain)
        }
    }
}

struct RecordingEntryRow: View {
    let entry: CatalogEntry
    var body: some View {
        if let track = entry.track { RecordingTrackRow(track: track) }
        else if case let .collection(collection) = entry {
            RecordingEntryAction(entry: entry) {
                HStack(spacing: 10) {
                    RecordingArt(url: entry.artwork, pixels: 190)
                        .frame(width: 46, height: 46).clipShape(.rect(cornerRadius: 8))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(entry.title).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                        Text([collectionType(collection.filter), entry.detail].filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer()
                }
            }
        }
    }

    private func collectionType(_ filter: CatalogFilter) -> String {
        switch filter {
        case .albums: return "Album"
        case .artists: return "Artist"
        case .playlists: return "Playlist"
        case .videos: return "Video"
        default: return "Collection"
        }
    }
}

struct RecordingEntries: View {
    let title: String
    let entries: [CatalogEntry]
    var body: some View {
        ScrollView {
            LazyVStack(spacing: 9) {
                ForEach(entries) { RecordingEntryRow(entry: $0) }
                RecordingBottomSpacer()
            }.padding(23)
        }.navigationTitle(title)
    }
}

struct RecordingCollection: View {
    let collection: CatalogCollection
    @EnvironmentObject private var library: Library
    @State private var data: CatalogPage?
    @State private var failed = false
    @State private var revision = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 14) {
                    RecordingArt(url: collection.artwork, pixels: 240)
                        .frame(width: 82, height: 82).clipShape(.rect(cornerRadius: 12))
                    VStack(alignment: .leading, spacing: 5) {
                        Text(collection.title).font(.title3.bold()).accessibilityAddTraits(.isHeader)
                        Text(collection.detail).font(.subheadline).foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                if let data {
                    if data.entries.isEmpty && data.sections.allSatisfy({ $0.entries.isEmpty }) {
                        ContentUnavailableView("Nothing to show here", systemImage: "music.note.list")
                    }
                    ForEach(data.entries) { RecordingEntryRow(entry: $0) }
                    ForEach(data.sections.filter { !$0.entries.isEmpty }) { section in
                        RecordingRail(title: section.title, entries: section.entries)
                    }
                } else if failed {
                    Text("Couldn’t load this collection").font(.headline)
                    Button("Retry collection") { failed = false; revision += 1 }.buttonStyle(.bordered)
                } else {
                    ProgressView("Loading collection").padding(.vertical, 20)
                }
                RecordingBottomSpacer()
            }.padding(23)
        }
        .navigationTitle(collection.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .task(id: revision) {
            do {
                #if DEBUG
                if ProcessInfo.processInfo.environment["MUSICX_SEARCH_TEST"] == "1",
                   collection.id.hasPrefix("musicx-fixture-") {
                    let tracks = library.data.tracks.values.filter { $0.title.hasPrefix("Home audio") }
                        .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
                    data = CatalogPage(entries: tracks.map(CatalogEntry.track))
                    return
                }
                #endif
                let page = try await Catalog.browsePage(collection)
                guard !Task.isCancelled else { return }
                data = page
            } catch {
                if !Task.isCancelled { failed = true }
            }
        }
    }
}
