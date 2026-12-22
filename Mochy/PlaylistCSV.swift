// Port of Mochy's CsvImport.kt and MochyCsvExporter.kt by the Mochy contributors.
import Foundation

enum PlaylistCSV {
    static func parseRows(_ text: String) -> [[String]] {
        var rows: [[String]] = []
        var row: [String] = []
        var field = ""
        var quoted = false
        var cursor = text.startIndex
        while cursor < text.endIndex {
            let character = text[cursor]
            cursor = text.index(after: cursor)
            if character == "\"" {
                if quoted, cursor < text.endIndex, text[cursor] == "\"" {
                    field.append("\"")
                    cursor = text.index(after: cursor)
                } else if quoted || field.isEmpty {
                    quoted.toggle()
                } else {
                    field.append(character)
                }
            } else if !quoted && character == "," {
                row.append(field)
                field = ""
            } else if !quoted && character.isNewline {
                row.append(field)
                rows.append(row)
                row = []
                field = ""
            } else {
                field.append(character)
            }
        }
        if !row.isEmpty || !field.isEmpty { rows.append(row + [field]) }
        return rows.filter { $0.contains { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } }
    }

    static func importInto(_ original: LibraryData, text: String, fallback: String) -> LibraryData? {
        let rows = parseRows(text.first == "\u{FEFF}" ? String(text.dropFirst()) : text)
        guard let names = rows.first else { return nil }
        let header = names.map {
            $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                .replacingOccurrences(of: #"[\s_]+"#, with: " ", options: .regularExpression)
        }
        func column(_ aliases: String...) -> Int? {
            aliases.lazy.compactMap { header.firstIndex(of: $0) }.first
        }
        guard let titleColumn = column("track name", "track", "title", "song", "song name", "name") else { return nil }
        let artistColumn = column("artist name", "artist name(s)", "artist", "artists", "artist names")
        let albumColumn = column("album", "album name", "album title")
        let playlistColumn = column("playlist name", "playlist")
        let typeColumn = column("type")
        let timeColumn = column("duration (ms)", "duration ms", "track duration (ms)")
        let secondsColumn = column("duration", "length", "time")
        let youtubeColumn = column("video id", "youtube id", "videoid")
        let artworkColumn = column("thumbnail", "thumbnail url")
        var library = original
        var newPlaylists: [Playlist] = []
        var groups: [String: Int] = [:]
        var importedLikes: [String] = []

        for row in rows.dropFirst() {
            func cell(_ index: Int?) -> String? {
                guard let index, row.indices.contains(index) else { return nil }
                let text = row[index].trimmingCharacters(in: .whitespacesAndNewlines)
                return text.isEmpty ? nil : text
            }
            let type = cell(typeColumn)?.lowercased()
            let favorite = ["favorite", "favorites", "liked", "liked songs"].contains(type ?? "")
            guard type == nil || favorite || ["playlist", "track", "song"].contains(type ?? "") else { continue }
            let title = cell(titleColumn)
            let artist = cell(artistColumn) ?? ""
            let ytid = cell(youtubeColumn).flatMap(youtubeID)
            let track: Track?
            if let title, !artist.isEmpty || ytid != nil {
                let values: [Double]? = cell(secondsColumn)?.split(separator: ":").compactMap { Double($0) }
                let milliseconds: Double? = cell(timeColumn).flatMap { Double($0) }
                let seconds: Double? = values?.reduce(0.0) { $0 * 60.0 + $1 }
                let length: Double? = milliseconds.map { $0 / 1000.0 } ?? seconds
                let album = cell(albumColumn)
                let localMatch = library.tracks.values.first {
                    $0.source == .local && $0.title.compare(title, options: .caseInsensitive) == .orderedSame
                        && $0.artist.compare(artist, options: .caseInsensitive) == .orderedSame
                }
                let id = ytid.map { "yt:\($0)" }
                    ?? library.tracks.values.first(where: { $0.source == .metadata && $0.title == title && $0.artist == artist && $0.album == album })?.id
                    ?? "metadata:\(UUID().uuidString)"
                track = ytid == nil && localMatch != nil ? localMatch : Track(
                    id: id, source: ytid == nil ? .metadata : .youtube, title: title, artist: artist,
                    album: album, duration: length.flatMap { $0.isFinite && $0 > 0 ? $0 : nil },
                    artwork: secureURL(cell(artworkColumn).flatMap(URL.init(string:)))
                )
                if let track {
                    if library.tracks[track.id] == nil { library.tracks[track.id] = track }
                    else if library.tracks[track.id]?.artwork == nil {
                        library.tracks[track.id]?.artwork = track.artwork
                    }
                }
            } else {
                track = nil
                if title != nil { continue }
            }
            if favorite {
                if let track, !library.liked.contains(track.id), !importedLikes.contains(track.id) {
                    importedLikes.append(track.id)
                }
            } else if cell(playlistColumn) != nil || track != nil {
                let name = cell(playlistColumn) ?? fallback
                let index = groups[name] ?? newPlaylists.count
                if groups[name] == nil {
                    groups[name] = index
                    newPlaylists.append(Playlist(name: name))
                }
                if let track, !newPlaylists[index].tracks.contains(track.id) {
                    newPlaylists[index].tracks.append(track.id)
                }
            }
        }
        library.liked.insert(contentsOf: importedLikes, at: 0)
        for playlist in newPlaylists {
            if let index = library.playlists.firstIndex(where: { $0.name == playlist.name }) {
                for id in playlist.tracks where !library.playlists[index].tracks.contains(id) {
                    library.playlists[index].tracks.append(id)
                }
            } else {
                var imported = playlist
                imported.imported = true
                library.playlists.append(imported)
            }
        }
        return library
    }

    static func export(_ library: LibraryData) -> String {
        var rows = [["Type", "Playlist name", "Track name", "Artist name", "Album", "Duration (ms)", "Video ID", "Thumbnail"]]
        func row(_ type: String, _ playlist: String, _ track: Track?) -> [String] {
            let milliseconds = track?.duration.flatMap { value in
                value.isFinite && value > 0 && value < 1e12 ? String(Int(value * 1000)) : nil
            } ?? ""
            let video = track.flatMap { $0.source == .youtube ? String($0.id.dropFirst(3)) : nil } ?? ""
            return [type, playlist, track?.title ?? "", track?.artist ?? "", track?.album ?? "",
                    milliseconds, video, track?.artwork?.absoluteString ?? ""]
        }
        for id in library.liked {
            if let track = library.tracks[id] { rows.append(row("Favorite", "", track)) }
        }
        var names = Set<String>()
        for playlist in library.playlists {
            var name = playlist.name
            var suffix = 2
            while !names.insert(name).inserted {
                name = "\(playlist.name) (\(suffix))"
                suffix += 1
            }
            let tracks = playlist.tracks.compactMap { library.tracks[$0] }
            if tracks.isEmpty { rows.append(row("Playlist", name, nil)) }
            else { rows.append(contentsOf: tracks.map { row("Playlist", name, $0) }) }
        }
        return rows.map { fields in
            fields.map { field in "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }.joined(separator: ",")
        }.joined(separator: "\r\n") + "\r\n"
    }
}


// Public playlist metadata exposed by Spotify's share/embed page.
struct SpotifyPlaylistImport {
    let name: String
    let tracks: [Track]
    let skipped: Int

    static func playlistID(_ input: String) -> String? {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let id: String
        if text.hasPrefix("spotify:playlist:") {
            id = String(text.dropFirst("spotify:playlist:".count))
        } else {
            guard let url = URL(string: text), url.scheme == "https",
                  url.host?.lowercased() == "open.spotify.com" else { return nil }
            let parts = url.pathComponents
            guard let index = parts.firstIndex(of: "playlist"), parts.indices.contains(index + 1) else { return nil }
            id = parts[index + 1]
        }
        return id.range(of: #"^[A-Za-z0-9]{22}$"#, options: .regularExpression) != nil ? id : nil
    }

    static func fetch(_ input: String) async throws -> SpotifyPlaylistImport {
        let id: String
        if let direct = playlistID(input) {
            id = direct
        } else if let short = URL(string: input.trimmingCharacters(in: .whitespacesAndNewlines)),
                  short.scheme == "https", short.host?.lowercased() == "spotify.link" {
            let (_, result) = try await URLSession.shared.data(from: short)
            guard let resolved = result.url.flatMap({ playlistID($0.absoluteString) }) else { throw ImportError.invalidLink }
            id = resolved
        } else { throw ImportError.invalidLink }
        let url = URL(string: "https://open.spotify.com/embed/playlist/" + id)!
        var request = URLRequest(url: url)
        request.timeoutInterval = 25
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200,
              let html = String(data: data, encoding: .utf8) else { throw ImportError.unavailable }
        return try parse(html, expectedID: id)
    }

    static func parse(_ html: String, expectedID: String) throws -> SpotifyPlaylistImport {
        let pattern = #"(?s)<script\b[^>]*\bid=["']__NEXT_DATA__["'][^>]*>(.*?)</script>"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: html, range: NSRange(html.startIndex..., in: html)),
              let range = Range(match.range(at: 1), in: html),
              let data = String(html[range]).data(using: .utf8),
              let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let props = root["props"] as? [String: Any],
              let page = props["pageProps"] as? [String: Any],
              let state = page["state"] as? [String: Any],
              let body = state["data"] as? [String: Any],
              let entity = body["entity"] as? [String: Any],
              entity["id"] as? String == expectedID,
              entity["type"] as? String == "playlist",
              let name = (entity["name"] as? String)?.nonEmpty,
              let rows = entity["trackList"] as? [[String: Any]] else {
            throw ImportError.unavailable
        }
        let tracks = rows.compactMap { row -> Track? in
            guard let uri = row["uri"] as? String, uri.hasPrefix("spotify:track:"),
                  let title = (row["title"] as? String)?.nonEmpty,
                  let artist = (row["subtitle"] as? String)?.nonEmpty else { return nil }
            let duration = (row["duration"] as? Double).map { $0 / 1000 }
            return Track(id: uri, source: .metadata, title: title, artist: artist,
                         duration: duration.flatMap { $0.isFinite && $0 > 0 ? $0 : nil },
                         artwork: artwork(row))
        }
        guard !tracks.isEmpty else { throw ImportError.empty }
        return SpotifyPlaylistImport(name: name, tracks: tracks, skipped: rows.count - tracks.count)
    }

    static func accountPayload(_ payload: [String: Any]) throws -> SpotifyPlaylistImport {
        guard let name = (payload["name"] as? String)?.nonEmpty,
              let rows = payload["tracks"] as? [[String: Any]] else { throw ImportError.unavailable }
        let tracks = rows.compactMap { row -> Track? in
            guard let id = row["uri"] as? String,
                  id.hasPrefix("spotify:track:") || id.hasPrefix("spotify:local:"),
                  let title = (row["title"] as? String)?.nonEmpty else { return nil }
            let duration = (row["durationMs"] as? Double).map { $0 / 1000 }
            return Track(id: id, source: .metadata, title: title, artist: row["artist"] as? String ?? "",
                         album: row["album"] as? String,
                         duration: duration.flatMap { $0.isFinite && $0 > 0 ? $0 : nil },
                         artwork: artwork(row))
        }
        guard !tracks.isEmpty else { throw ImportError.empty }
        return SpotifyPlaylistImport(name: name, tracks: tracks,
                                     skipped: (payload["skipped"] as? Int ?? 0) + rows.count - tracks.count)
    }

    private static func artwork(_ row: [String: Any]) -> URL? {
        // Embed, GraphQL and Web API payloads use different names for the track's cover.
        func image(_ value: Any?) -> URL? {
            if let raw = value as? String {
                let address = raw.hasPrefix("spotify:image:")
                    ? "https://i.scdn.co/image/" + String(raw.dropFirst("spotify:image:".count)) : raw
                return secureURL(URL(string: address))
            }
            if let images = value as? [[String: Any]] {
                let ordered = images.sorted { ($0["width"] as? Int ?? 0) > ($1["width"] as? Int ?? 0) }
                return ordered.lazy.compactMap { image($0) }.first
            }
            if let fields = value as? [String: Any] {
                for key in ["url", "uri", "sources", "images", "coverArt"] {
                    if let result = image(fields[key]) { return result }
                }
            }
            return nil
        }
        for key in ["artwork", "image", "images", "coverArt", "albumOfTrack", "album"] {
            if let result = image(row[key]) { return result }
        }
        return nil
    }

    enum ImportError: LocalizedError {
        case invalidLink, unavailable, empty
        var errorDescription: String? {
            switch self {
            case .invalidLink: return "Paste a Spotify playlist share link or playlist URI."
            case .unavailable: return "Spotify could not return this public playlist. Check the link and playlist visibility."
            case .empty: return "No music tracks were available in this playlist."
            }
        }
    }
}

// Web login routing shared with the account importer.
enum SpotifyLoginNavigation {
    static let loginURL = URL(string: "https://accounts.spotify.com/login?continue=https%3A%2F%2Fopen.spotify.com%2F")!
    static let libraryURL = URL(string: "https://open.spotify.com/collection/tracks")!

    static func isSpotifyWebURL(_ url: URL) -> Bool {
        guard url.scheme == "https", let host = url.host?.lowercased() else { return false }
        return host == "spotify.com" || host.hasSuffix(".spotify.com") || host == "spotify.link"
    }

    static func isAppHandoff(_ url: URL) -> Bool {
        let scheme = url.scheme?.lowercased()
        return scheme == "spotify" || scheme == "spotify-auth" || scheme == "itms-apps" || scheme == "itms-appss"
    }

    static func isPostLogin(_ url: URL?) -> Bool {
        guard let url, isSpotifyWebURL(url), let host = url.host?.lowercased() else { return false }
        if host == "challenge.spotify.com" { return false }
        if host == "accounts.spotify.com" { return url.path == "/status" || url.path.hasSuffix("/status") }
        return host == "open.spotify.com" || host == "spotify.com"
    }
}
