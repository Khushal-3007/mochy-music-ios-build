import SwiftUI
import UniformTypeIdentifiers

struct RecordingSearch: View {
    @EnvironmentObject private var library: Library
    @State private var query = ""
    @State private var submitted = ""
    @State private var filter = CatalogFilter.all
    @State private var suggestions: [String] = []
    @State private var results: [CatalogEntry] = []
    @State private var moods: [CatalogMood] = []
    @State private var busy = false
    @State private var failed = false
    @FocusState private var focused: Bool
    var openProfile: () -> Void
    var onEditingChanged: (Bool) -> Void = { _ in }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 15) {
                RecordingHeader(title: "Search", openProfile: openProfile)
                HStack(spacing: 9) {
                    if focused {
                        Button { focused = false } label: { Image(systemName: "chevron.left") }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Close search keyboard")
                    } else {
                        Image(systemName: "magnifyingglass")
                    }
                    TextField("search for tracks, albums, lyrics…", text: $query)
                        .accessibilityIdentifier("rebuild-search")
                        .focused($focused).submitLabel(.search).onSubmit { submit(query) }
                    if !query.isEmpty {
                        Button { query = ""; submitted = ""; results = [] } label: {
                            Image(systemName: "xmark.circle.fill")
                        }.accessibilityLabel("Clear search")
                    }
                }
                .padding(.horizontal, 13).frame(height: 44).recordingPanel(radius: 22)
                if focused && !suggestions.isEmpty {
                    ForEach(suggestions, id: \.self) { title in
                        Button { submit(title) } label: {
                            Label(title, systemImage: "magnifyingglass").frame(maxWidth: .infinity, alignment: .leading)
                        }.buttonStyle(.plain)
                    }
                }
                if submitted.isEmpty {
                    if let history = library.data.recentSearches, !history.isEmpty {
                        Text("Search history").font(.system(size: 18, weight: .bold))
                        ForEach(history.prefix(6), id: \.self) { term in
                            HStack(spacing: 12) {
                                Button { submit(term) } label: {
                                    HStack(spacing: 12) {
                                        Image(systemName: "clock.arrow.circlepath")
                                            .font(.system(size: 15))
                                            .foregroundStyle(.secondary)
                                        Text(term)
                                            .font(.system(size: 15))
                                            .foregroundStyle(.primary)
                                        Spacer()
                                    }
                                    .contentShape(Rectangle())
                                }.buttonStyle(.plain)
                                Button {
                                    library.change { $0.recentSearches?.removeAll { $0 == term } }
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundStyle(.secondary)
                                        .frame(width: 28, height: 28)
                                }.buttonStyle(.plain)
                                Button {
                                    query = term
                                    focused = true
                                } label: {
                                    Image(systemName: "arrow.up.left")
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundStyle(.secondary)
                                        .frame(width: 28, height: 28)
                                }.buttonStyle(.plain)
                            }
                        }
                    }
                    ForEach(moodGroups, id: \.self) { group in
                        Text(group).font(.system(size: 19, weight: .bold)).tracking(-0.5)
                        Divider().overlay(.white.opacity(0.06))
                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 7) {
                            ForEach(moods.filter { $0.group == group }) { mood in
                                NavigationLink { RecordingCollection(collection: mood.collection) } label: { moodCell(mood) }
                                    .buttonStyle(.plain)
                            }
                        }
                    }
                } else {
                    ScrollView(.horizontal) {
                        HStack(spacing: 7) {
                            ForEach(CatalogFilter.allCases) { item in
                                Button(item.rawValue) { filter = item }
                                    .font(.system(size: 13, weight: .semibold))
                                    .padding(.horizontal, 13).frame(height: 33)
                                    .background(Color.indigo.opacity(item == filter ? 0.19 : 0.07), in: Capsule())
                                    .buttonStyle(.plain)
                            }
                        }
                    }.scrollIndicators(.hidden)
                    if busy { ProgressView().padding(.vertical, 23) }
                    else if results.isEmpty { Text(failed ? "Couldn’t load results" : "No results").foregroundStyle(.secondary) }
                    ForEach(results) { entry in RecordingEntryRow(entry: entry) }
                }
                RecordingBottomSpacer()
            }.padding(.horizontal, 23).padding(.top, 5)
        }
        .scrollDismissesKeyboard(.interactively)
        .accessibilityIdentifier("rebuild-search-screen")
        .onChange(of: focused) { _, editing in onEditingChanged(editing) }
        .task { if moods.isEmpty { moods = (try? await Catalog.moods()) ?? [] } }
        .task(id: query) {
            suggestions = []
            let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
            guard term.count > 1, term != submitted else { return }
            do {
                try await Task.sleep(for: .milliseconds(300))
                let incoming = try await Catalog.suggestions(for: term)
                guard !Task.isCancelled else { return }
                var seen = Set<String>()
                suggestions = Array(incoming.queries.filter { seen.insert($0).inserted }.prefix(6))
            } catch { }
        }
        .task(id: submitted + ":" + filter.rawValue) {
            guard !submitted.isEmpty else { return }
            busy = true
            failed = false
            do {
                let entries = try await Catalog.find(submitted, filter: filter)
                guard !Task.isCancelled else { return }
                results = entries
            } catch {
                guard !Task.isCancelled else { return }
                failed = true
                results = []
            }
            busy = false
        }
    }

    private var moodGroups: [String] {
        var unique = Set<String>()
        return moods.map(\.group).filter { unique.insert($0).inserted }
    }

    private func submit(_ value: String) {
        let term = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else { return }
        query = term
        submitted = term
        filter = .all
        focused = false
        library.change {
            let previous = ($0.recentSearches ?? []).filter { $0.caseInsensitiveCompare(term) != .orderedSame }
            $0.recentSearches = [term] + Array(previous.prefix(19))
        }
    }

    private func moodCell(_ mood: CatalogMood) -> some View {
        let color = Color(red: Double((mood.color >> 16) & 255) / 255,
                          green: Double((mood.color >> 8) & 255) / 255,
                          blue: Double(mood.color & 255) / 255)
        return ZStack(alignment: .leading) {
            LinearGradient(colors: [color.opacity(0.41), color.opacity(0.14)], startPoint: .topLeading, endPoint: .bottomTrailing)
                .background(Color(white: 0.14))
            ZStack {
                RoundedRectangle(cornerRadius: 8).fill(Color(white: 0.1)).frame(width: 41, height: 41)
                    .rotationEffect(.degrees(-23)).offset(x: -13, y: 1)
                RoundedRectangle(cornerRadius: 9).fill(Color(white: 0.105)).frame(width: 47, height: 44)
                    .rotationEffect(.degrees(-7)).offset(x: 10, y: 12)
            }.frame(width: 65).frame(maxWidth: .infinity, alignment: .trailing).padding(.trailing, 13)
            Text(mood.collection.title).font(.system(size: 14, weight: .semibold))
                .lineLimit(2).padding(.leading, 12).padding(.trailing, 44)
        }.frame(height: 65).clipShape(.rect(cornerRadius: 12))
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
        else {
            RecordingEntryAction(entry: entry) {
                HStack(spacing: 10) {
                    RecordingArt(url: entry.artwork, pixels: 190)
                        .frame(width: 46, height: 46).clipShape(.rect(cornerRadius: 8))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(entry.title).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                        Text(entry.detail).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer()
                }
            }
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
    @State private var data: CatalogPage?
    @State private var error: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let data {
                    if data.entries.isEmpty && data.sections.isEmpty { Text("Nothing to show here") }
                    ForEach(data.entries) { RecordingEntryRow(entry: $0) }
                    if data.entries.isEmpty {
                        ForEach(data.sections) { RecordingRail(title: $0.title, entries: $0.entries) }
                    }
                } else if let error { Text(error).foregroundStyle(.secondary) }
                else { ProgressView() }
                RecordingBottomSpacer()
            }.padding(23)
        }.navigationTitle(collection.title)
        .task {
            do { data = try await Catalog.browsePage(collection) }
            catch { if !Task.isCancelled { self.error = error.localizedDescription } }
        }
    }
}
