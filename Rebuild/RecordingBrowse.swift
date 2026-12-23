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

    private struct LocalArtist: Identifiable {
        var id: String { name }
        let name: String
        let tracks: [Track]
    }

    private struct LocalMatches {
        var tracks: [Track] = []
        var albums: [MusicXAlbum] = []
        var artists: [LocalArtist] = []
        var playlists: [Playlist] = []

        var isEmpty: Bool { tracks.isEmpty && albums.isEmpty && artists.isEmpty && playlists.isEmpty }
    }

    private var draft: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var request: Request { Request(term: submitted, filter: filter, revision: revision) }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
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
            }.padding(.horizontal, 20).padding(.top, 5)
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
            Text("Search history").font(.title3.bold()).accessibilityAddTraits(.isHeader)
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
            Text(group).font(.title3.bold()).accessibilityAddTraits(.isHeader)
                .padding(.top, 4)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 10) {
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
        let local = matchingLibrary(for: draft, filter: .all, limit: 12)
        librarySection(local)
        if suggestedTerm == draft {
            let localIDs = Set(local.tracks.map(\.id))
            let media = recommended.filter { !localIDs.contains($0.id) }
            if !media.isEmpty {
                Text("Suggested music").font(.headline).accessibilityAddTraits(.isHeader)
                ForEach(media) { entry in RecordingEntryRow(entry: entry) }
            }
        }
    }

    @ViewBuilder private var submittedResults: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 90), spacing: 7)], spacing: 7) {
                ForEach(CatalogFilter.allCases) { item in
                    Button {
                        guard filter != item else { return }
                        filter = item
                        beginRequest()
                    } label: {
                        Text(item.rawValue)
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 8)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .foregroundStyle(item == filter ? Color.white : .primary)
                            .background(item == filter ? Color.indigo : Color(uiColor: .secondarySystemBackground), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(item == filter ? .isSelected : [])
                    .accessibilityIdentifier("musicx-filter-" + item.rawValue)
                }
        }
        let local = matchingLibrary(for: submitted, filter: filter)
        librarySection(local)
        let localIDs = Set(local.tracks.map(\.id))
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
            LazyVStack(alignment: .leading, spacing: 8) {
                ForEach(online) { entry in
                    RecordingEntryRow(entry: entry)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("musicx-search-catalog")
        }
    }

    @ViewBuilder private func librarySection(_ matches: LocalMatches) -> some View {
        if !matches.isEmpty {
            Text("In your library").font(.headline).accessibilityAddTraits(.isHeader)
            LazyVStack(alignment: .leading, spacing: 8) {
                ForEach(matches.tracks) { track in RecordingTrackRow(track: track, context: matches.tracks) }
                ForEach(matches.albums) { album in
                    NavigationLink { RecordingTrackList(title: album.title, tracks: album.tracks) } label: {
                        localCollectionLabel(title: album.title, detail: "Album · " + album.artist, first: album.tracks.first)
                    }.buttonStyle(.plain)
                }
                ForEach(matches.artists) { artist in
                    NavigationLink { RecordingTrackList(title: artist.name, tracks: artist.tracks) } label: {
                        localCollectionLabel(title: artist.name, detail: "Artist", first: artist.tracks.first)
                    }.buttonStyle(.plain)
                }
                ForEach(matches.playlists) { playlist in
                    NavigationLink { RecordingPlaylistDetail(playlistID: playlist.id) } label: {
                        localCollectionLabel(title: playlist.name, detail: "Playlist", first: playlist.tracks.first.flatMap { library.data.tracks[$0] })
                    }.buttonStyle(.plain)
                }
            }.accessibilityElement(children: .contain)
                .accessibilityIdentifier("musicx-search-local")
        }
    }

    private func localCollectionLabel(title: String, detail: String, first: Track?) -> some View {
        HStack(spacing: 9) {
            RecordingArt(url: first?.artwork, fileName: first?.filename, pixels: 180, fallbackTitle: title, track: first)
                .frame(width: 43, height: 43).clipShape(.rect(cornerRadius: 9))
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                Text(detail).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
        }.frame(minHeight: 44).contentShape(Rectangle())
    }

    private func matchingLibrary(for term: String, filter: CatalogFilter, limit: Int = .max) -> LocalMatches {
        guard !term.isEmpty else { return LocalMatches() }
        let tracks = library.orderedMusicXTracks
        var matches = LocalMatches()
        if filter == .all || filter == .songs {
            matches.tracks = Array(tracks.lazy.filter {
                [$0.title, $0.artist, $0.album ?? ""].joined(separator: " ").localizedCaseInsensitiveContains(term)
            }.prefix(limit))
        }
        if filter == .all || filter == .albums {
            matches.albums = Array(library.musicXAlbums.lazy.filter {
                [$0.title, $0.artist].joined(separator: " ").localizedCaseInsensitiveContains(term)
            }.prefix(limit))
        }
        if filter == .all || filter == .artists {
            let groups = Dictionary(grouping: tracks.filter { $0.artist.localizedCaseInsensitiveContains(term) }, by: \.artist)
            matches.artists = groups.keys.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
                .prefix(limit).map { LocalArtist(name: $0, tracks: groups[$0] ?? []) }
        }
        if filter == .all || filter == .playlists {
            matches.playlists = Array(library.data.playlists.lazy.filter { $0.name.localizedCaseInsensitiveContains(term) }.prefix(limit))
        }
        return matches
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
            LinearGradient(colors: [color.opacity(0.42), color.opacity(0.18)], startPoint: .topLeading, endPoint: .bottomTrailing)
                .background(Color(white: 0.09))
            HStack(alignment: .center, spacing: 8) {
                Text(mood.collection.title).font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                Spacer(minLength: 4)
                if let artwork = mood.collection.artwork {
                    RecordingArt(url: artwork, pixels: 150)
                        .frame(width: 43, height: 43).clipShape(.rect(cornerRadius: 8))
                } else {
                    Image(systemName: categorySymbol(mood.collection.title, group: mood.group))
                        .font(.title2.weight(.medium)).foregroundStyle(.white)
                        .frame(width: 42, height: 42)
                        .background(.black.opacity(0.18), in: .rect(cornerRadius: 10))
                        .accessibilityHidden(true)
                }
            }.padding(12)
        }.frame(minHeight: 66).clipShape(.rect(cornerRadius: 14))
    }

    private func categorySymbol(_ title: String, group: String) -> String {
        switch title.lowercased() {
        case "chill": return "wind"
        case "christmas": return "snowflake"
        case "commute": return "car.fill"
        case "energize": return "bolt.fill"
        case "feel good": return "sun.max.fill"
        case "focus": return "scope"
        case "gaming": return "gamecontroller.fill"
        case "party": return "party.popper.fill"
        case "romance": return "heart.fill"
        case "sad": return "cloud.rain.fill"
        case "sleep": return "moon.stars.fill"
        case "workout": return "figure.run"
        case "classical": return "pianokeys"
        case "rock", "metal": return "guitars.fill"
        case "hip-hop", "hip hop", "rap": return "mic.fill"
        default: return group.localizedCaseInsensitiveContains("genre") ? "waveform" : "music.note"
        }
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
            try? await Task.sleep(for: .milliseconds(term.lowercased() == "alpha" ? 1800 : 50))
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
            try? await Task.sleep(for: .milliseconds(normalized == "alpha" ? 4500 : 100))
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

struct MusicXAlbum: Identifiable {
    let id: String
    let title: String
    let artist: String
    let tracks: [Track]
}

extension Library {
    var orderedMusicXTracks: [Track] {
        let validDownloads = data.downloads.keys.sorted().filter { fileURL(data.downloads[$0]) != nil }
        let ids = data.saved + data.liked + data.playlists.flatMap(\.tracks) + validDownloads
        var seen = Set<String>()
        return ids.compactMap { seen.insert($0).inserted ? data.tracks[$0] : nil }
    }

    var downloadedMusicXTracks: [Track] {
        orderedMusicXTracks.filter { fileURL(data.downloads[$0.id]) != nil }
    }

    var offlineMusicXTracks: [Track] {
        orderedMusicXTracks.filter { fileURL($0.filename) != nil || fileURL(data.downloads[$0.id]) != nil }
    }

    var musicXAlbums: [MusicXAlbum] {
        var albums: [String: [Track]] = [:]
        for track in orderedMusicXTracks {
            let artist = track.artist
            let album = track.album?.nonEmpty
            // Unlabelled singles remain separate, even when titles coincide.
            let key = album.map { "album-\(artist.utf8.count):\(artist)\($0)" } ?? "single-" + track.id
            albums[key, default: []].append(track)
        }
        return albums.compactMap { key, tracks in
            guard let first = tracks.first else { return nil }
            return MusicXAlbum(id: key, title: first.album?.nonEmpty ?? first.title,
                               artist: first.artist, tracks: tracks)
        }.sorted { first, second in
            let titles = first.title.localizedStandardCompare(second.title)
            if titles != .orderedSame { return titles == .orderedAscending }
            let artists = first.artist.localizedStandardCompare(second.artist)
            return artists == .orderedSame ? first.id < second.id : artists == .orderedAscending
        }
    }
}

struct RecordingLibrary: View {
    @EnvironmentObject private var library: Library
    @EnvironmentObject private var player: Player
    @State private var query = ""
    @State private var importing = false
    @State private var importProgress: String?
    @State private var importReport: String?
    @State private var naming = false
    @State private var name = ""
    @State private var openedPlaylist: UUID?
    var openProfile: () -> Void

    private var songs: [Track] { library.orderedMusicXTracks }
    private var liked: [Track] { library.data.liked.compactMap { library.data.tracks[$0] } }
    private var imported: [Track] { library.offlineMusicXTracks.filter { $0.source == .local } }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 11) {
                RecordingHeader(title: "Library", openProfile: openProfile)
                if !library.isReadable {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Local library unavailable").font(.headline)
                        Text("Your existing library data has been preserved.").font(.subheadline).foregroundStyle(.secondary)
                        Button("Retry opening library") {
                            if library.retryOpen() { player.restoreRecoveredLibraryQueue() }
                        }.buttonStyle(.bordered)
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 12)
                } else {
                    HStack {
                        TextField("Search your library", text: $query)
                            .accessibilityIdentifier("rebuild-library-search")
                        if !query.isEmpty {
                            Button { query = "" } label: {
                                Image(systemName: "xmark.circle.fill").frame(width: 44, height: 44)
                            }.buttonStyle(.plain).accessibilityLabel("Clear library search")
                        }
                    }.padding(.horizontal, 14).frame(minHeight: 44).recordingPanel(radius: 21)
                    if let importProgress {
                        ProgressView(importProgress).padding(.vertical, 8)
                    }
                    if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        ScrollView(.horizontal) {
                            HStack(spacing: 7) {
                                filterChip("All", selected: true) {
                                    RecordingTrackList(title: "All Songs", tracks: sortedSongs, alphabetical: true)
                                }
                                filterChip("Local & downloaded") {
                                    RecordingTrackList(title: "Local & downloaded", tracks: library.offlineMusicXTracks)
                                }
                                filterChip("Downloaded") {
                                    RecordingTrackList(title: "Downloaded", tracks: library.downloadedMusicXTracks)
                                }
                                filterChip("History") {
                                    RecordingTrackList(title: "History", tracks: library.data.history.compactMap { library.data.tracks[$0.trackID] })
                                }
                                filterChip("Genres") {
                                    RecordingGroupList(title: "Genres", groups: Track.genreGroups(songs))
                                }
                                filterChip("Imported") { RecordingTrackList(title: "Imported", tracks: imported) }
                            }
                        }.scrollIndicators(.hidden).padding(.top, 13)
                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 7) {
                            tile("Songs", songs.count, songs.first) { RecordingTrackList(title: "All Songs", tracks: sortedSongs, alphabetical: true) }
                            tile("Playlists", library.data.playlists.count, library.data.playlists.first?.tracks.first.flatMap { library.data.tracks[$0] }) { RecordingPlaylistList() }
                            tile("Albums", library.musicXAlbums.count, songs.first) {
                                List(library.musicXAlbums) { album in
                                    NavigationLink {
                                        RecordingTrackList(title: album.title, tracks: album.tracks)
                                    } label: {
                                        VStack(alignment: .leading) {
                                            Text(album.title)
                                            Text(album.artist).font(.caption).foregroundStyle(.secondary)
                                        }
                                    }
                                }.navigationTitle("Albums").toolbar(.visible, for: .navigationBar)
                            }
                            tile("Artists", Set(songs.map(\.artist).filter { !$0.isEmpty }).count, songs.last) {
                                RecordingGroupList(title: "Artists", groups: Dictionary(grouping: songs.filter { !$0.artist.isEmpty }, by: \.artist))
                            }
                        }
                        tile("Recently added", songs.count, songs.first) { RecordingTrackList(title: "Recently added", tracks: songs) }
                        tile("Liked", liked.count, liked.first) { RecordingTrackList(title: "Liked", tracks: liked) }
                        HStack(spacing: 10) {
                            Button { importing = true } label: {
                                Label("Import files", systemImage: "square.and.arrow.down")
                                    .frame(maxWidth: .infinity, minHeight: 44)
                                    .background(Color.indigo.opacity(0.09), in: .rect(cornerRadius: 12))
                            }
                                .disabled(importProgress != nil)
                            Button { name = ""; naming = true } label: {
                                Label("New playlist", systemImage: "plus")
                                    .frame(maxWidth: .infinity, minHeight: 44)
                                    .background(Color.indigo, in: .rect(cornerRadius: 12))
                                    .foregroundStyle(.white)
                            }
                            .accessibilityLabel("New playlist")
                        }.buttonStyle(.plain).font(.subheadline.weight(.semibold)).foregroundStyle(Color.indigo).padding(.vertical, 10)
                    } else {
                        let matches = songs.filter {
                            [$0.title, $0.artist, $0.album ?? ""].joined(separator: " ").localizedCaseInsensitiveContains(query)
                        }
                        if matches.isEmpty { ContentUnavailableView("No matching music", systemImage: "magnifyingglass") }
                        ForEach(matches) { track in RecordingTrackRow(track: track, context: matches) }
                    }
                }
                RecordingBottomSpacer()
            }.padding(.horizontal, 20).padding(.top, 5)
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.audio, .commaSeparatedText], allowsMultipleSelection: true) { result in
            Task {
                switch result {
                case .success(let files):
                    var imported = 0
                    var failures: [String] = []
                    for (index, file) in files.enumerated() {
                        importProgress = "Importing \(index + 1) of \(files.count)…"
                        do { try await library.importDocument(file); imported += 1 }
                        catch { failures.append("\(file.lastPathComponent): \(error.localizedDescription)") }
                    }
                    importProgress = nil
                    importReport = (["Imported \(imported) of \(files.count) files. CSV imports contain playlist metadata."] + failures).joined(separator: "\n")
                case .failure(let error):
                    let nsError = error as NSError
                    if !(nsError.domain == NSCocoaErrorDomain && nsError.code == NSUserCancelledError) {
                        importReport = error.localizedDescription
                    }
                }
            }
        }
        .alert("New playlist", isPresented: $naming) {
            TextField("Name", text: $name)
            Button("Create") {
                guard let value = name.nonEmpty else { return }
                let playlist = Playlist(name: value)
                if library.change({ $0.playlists.append(playlist) }) { openedPlaylist = playlist.id }
            }.disabled(name.nonEmpty == nil)
            Button("Cancel", role: .cancel) {}
        } message: { Text("Enter a name for your playlist.") }
        .navigationDestination(item: $openedPlaylist) { id in RecordingPlaylistDetail(playlistID: id) }
        .alert("Import results", isPresented: Binding(get: { importReport != nil }, set: { if !$0 { importReport = nil } })) {
            Button("OK") { importReport = nil }
        } message: { Text(importReport ?? "") }
    }

    private var sortedSongs: [Track] {
        songs.sorted {
            let order = $0.title.localizedStandardCompare($1.title)
            return order == .orderedSame ? $0.id < $1.id : order == .orderedAscending
        }
    }

    private func filterChip<Destination: View>(_ title: String, selected: Bool = false,
        @ViewBuilder destination: @escaping () -> Destination) -> some View {
        NavigationLink(destination: destination) {
            Text(title).font(.system(size: 13, weight: selected ? .semibold : .medium))
                .padding(.horizontal, 13)
                .frame(minHeight: 44)
                .foregroundStyle(selected ? Color.white : .primary)
                .background(selected ? Color.indigo : Color(uiColor: .secondarySystemBackground), in: Capsule())
        }.buttonStyle(.plain)
    }

    private func tile<Destination: View>(_ title: String, _ count: Int, _ cover: Track?,
        @ViewBuilder destination: @escaping () -> Destination) -> some View {
        NavigationLink(destination: destination) {
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.system(size: 14, weight: .semibold))
                    Text(count.formatted()).font(.title2.bold()).foregroundStyle(.secondary)
                }
                Spacer()
                if let cover {
                    RecordingArt(url: cover.artwork, fileName: cover.filename, pixels: 180, fallbackTitle: cover.title, track: cover)
                        .frame(width: 44, height: 44).clipShape(.rect(cornerRadius: 9))
                } else {
                    Image(systemName: title == "Liked" ? "heart" : "music.note.list")
                        .font(.title3).foregroundStyle(Color.indigo)
                        .frame(width: 44, height: 44)
                        .background(Color.indigo.opacity(0.08), in: .rect(cornerRadius: 9))
                }
            }.padding(11).frame(maxWidth: .infinity, minHeight: title == "Recently added" || title == "Liked" ? 94 : 74, alignment: .leading)
                .recordingPanel(radius: 14).clipShape(.rect(cornerRadius: 14))
        }.buttonStyle(.plain)
    }
}

struct RecordingPlaylistList: View {
    @EnvironmentObject private var library: Library
    @State private var naming = false
    @State private var name = ""
    @State private var selected: UUID?

    var body: some View {
        List {
            if library.data.playlists.isEmpty { Text("Create a playlist to collect your music.").foregroundStyle(.secondary) }
            ForEach(library.data.playlists) { playlist in
                NavigationLink { RecordingPlaylistDetail(playlistID: playlist.id) } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(playlist.name)
                        Text(playlist.tracks.count == 1 ? "1 song" : "\(playlist.tracks.count) songs").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .navigationTitle("Playlists")
        .toolbar(.visible, for: .navigationBar)
        .toolbar { Button("New playlist") { name = ""; naming = true } }
        .alert("New playlist", isPresented: $naming) {
            TextField("Name", text: $name)
            Button("Create") {
                guard let value = name.nonEmpty else { return }
                let playlist = Playlist(name: value)
                if library.change({ $0.playlists.append(playlist) }) { selected = playlist.id }
            }.disabled(name.nonEmpty == nil)
            Button("Cancel", role: .cancel) {}
        }
        .navigationDestination(item: $selected) { RecordingPlaylistDetail(playlistID: $0) }
    }
}

struct RecordingPlaylistDetail: View {
    @EnvironmentObject private var library: Library
    @EnvironmentObject private var player: Player
    @Environment(\.dismiss) private var dismiss
    let playlistID: UUID
    @State private var adding = false
    @State private var renaming = false
    @State private var name = ""
    @State private var deleting = false

    private var playlist: Playlist? { library.data.playlists.first { $0.id == playlistID } }
    private var tracks: [Track] { playlist?.tracks.compactMap { library.data.tracks[$0] } ?? [] }
    private var available: [Track] {
        let contained = Set(playlist?.tracks ?? [])
        return library.orderedMusicXTracks.filter { !contained.contains($0.id) }
    }

    var body: some View {
        List {
            if let playlist {
                Text(tracks.count == 1 ? "1 song" : "\(tracks.count) songs")
                    .foregroundStyle(.secondary).accessibilityIdentifier("musicx-playlist-count")
                if tracks.isEmpty { Text("Add music from your library to get started.").foregroundStyle(.secondary) }
                Button("Add songs", systemImage: "music.note.list") { adding = true }
                if let first = tracks.first {
                    Button("Play playlist", systemImage: "play.fill") { player.start(first, in: tracks) }
                }
                ForEach(tracks) { track in
                    RecordingTrackRow(track: track, context: tracks)
                        .swipeActions(allowsFullSwipe: false) {
                            Button("Remove", role: .destructive) {
                                update { $0.tracks.removeAll { $0 == track.id } }
                            }
                        }.contextMenu {
                            Button("Remove from playlist", role: .destructive) {
                                update { $0.tracks.removeAll { $0 == track.id } }
                            }
                        }
                }
                Button("Rename playlist") { name = playlist.name; renaming = true }
                Button("Delete playlist", role: .destructive) { deleting = true }
                Section { RecordingBottomSpacer().listRowBackground(Color.clear).listRowSeparator(.hidden) }
            } else {
                ContentUnavailableView("Playlist unavailable", systemImage: "music.note.list")
            }
        }
        .tint(.indigo)
        .navigationTitle(playlist?.name ?? "Playlist")
        .toolbar(.visible, for: .navigationBar)
        .sheet(isPresented: $adding) {
            NavigationStack {
                List {
                    if available.isEmpty { Text("No additional saved songs.").foregroundStyle(.secondary) }
                    ForEach(available) { track in
                        Button {
                            update { if !$0.tracks.contains(track.id) { $0.tracks.append(track.id) } }
                        } label: {
                            HStack {
                                RecordingTrackLabel(track: track)
                                Image(systemName: "plus.circle")
                            }
                        }.buttonStyle(.plain).accessibilityLabel("Add " + track.title)
                    }
                }.navigationTitle("Add songs")
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { adding = false } } }
            }
        }
        .alert("Rename playlist", isPresented: $renaming) {
            TextField("Name", text: $name)
            Button("Save") { if let value = name.nonEmpty { update { $0.name = value } } }
                .disabled(name.nonEmpty == nil)
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog("Delete this playlist?", isPresented: $deleting, titleVisibility: .visible) {
            Button("Delete playlist", role: .destructive) {
                if library.change({ $0.playlists.removeAll { $0.id == playlistID } }) { dismiss() }
            }
            Button("Cancel", role: .cancel) {}
        } message: { Text("The songs stay in your library.") }
    }

    private func update(_ action: (inout Playlist) -> Void) {
        library.change {
            guard let index = $0.playlists.firstIndex(where: { $0.id == playlistID }) else { return }
            action(&$0.playlists[index])
        }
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
        }.navigationTitle(title).toolbar(.visible, for: .navigationBar)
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
                            .padding(.horizontal, 14).frame(minHeight: 44).recordingPanel(radius: 22)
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
            .background(Color(uiColor: .systemBackground))
            .overlay(alignment: .trailing) {
                if alphabetical, !grouped.isEmpty {
                    letterIndex(grouped: grouped, scroll: scroll)
                }
            }
        }
        .navigationTitle(title).toolbar(.visible, for: .navigationBar)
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
                            .foregroundStyle(grouped[letter] == nil ? Color.secondary.opacity(0.45) : Color.indigo)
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
    @State private var successfulLibraryMutation = 0

    var body: some View {
        HStack(spacing: 6) {
            Button {
                if context.isEmpty { player.startRadio(track) }
                else { player.start(track, in: context) }
            } label: { RecordingTrackLabel(track: track) }.buttonStyle(.plain)
                .accessibilityIdentifier((indexed ? "indexed-track-" : "track-") + track.id)
            if library.activeDownloads.contains(track.id) {
                ProgressView().accessibilityLabel("Downloading " + track.title)
            } else if library.fileURL(library.data.downloads[track.id]) != nil {
                Image(systemName: "arrow.down.circle.fill").foregroundStyle(.secondary)
                    .accessibilityLabel("Downloaded")
            }
            Menu {
                Button("Play next") { player.append(track, next: true) }
                Button("Add to queue") { player.append(track) }
                Button(library.data.liked.contains(track.id) ? "Unlike" : "Like") { library.change { $0.like(track) } }
                let saved = library.data.saved.contains(track.id)
                Button {
                    if library.change({ $0.save(track) }) { successfulLibraryMutation += 1 }
                } label: {
                    Label(saved ? "Saved to library" : "Save to library", systemImage: saved ? "checkmark" : "plus")
                }.disabled(saved)
                if !library.data.playlists.isEmpty {
                    Menu("Add to playlist") {
                        ForEach(library.data.playlists) { playlist in
                            let contained = playlist.tracks.contains(track.id)
                            Button {
                                if library.change({
                                    guard let index = $0.playlists.firstIndex(where: { $0.id == playlist.id }),
                                          !$0.playlists[index].tracks.contains(track.id) else { return }
                                    $0.tracks[track.id] = track
                                    $0.playlists[index].tracks.append(track.id)
                                }) { successfulLibraryMutation += 1 }
                            } label: {
                                Label(playlist.name, systemImage: contained ? "checkmark" : "plus")
                            }.disabled(contained)
                                .accessibilityLabel(contained ? "\(playlist.name), already added" : playlist.name)
                        }
                    }
                }
                if library.activeDownloads.contains(track.id) {
                    Button("Downloading…") {}.disabled(true)
                } else if library.fileURL(library.data.downloads[track.id]) != nil {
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
        }.sensoryFeedback(.success, trigger: successfulLibraryMutation)
    }
}

struct RecordingTrackLabel: View {
    let track: Track

    var body: some View {
        HStack(spacing: 9) {
            RecordingArt(url: track.artwork, fileName: track.filename, pixels: 180, fallbackTitle: track.title, track: track)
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
        }.navigationTitle(title).toolbar(.visible, for: .navigationBar)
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
