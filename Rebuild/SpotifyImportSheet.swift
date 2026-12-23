import SwiftUI

struct SpotifyImportSheet: View {
    @EnvironmentObject private var library: Library
    @Environment(\.dismiss) private var dismiss
    @State private var accountImport = false
    @State private var automaticallyImportLiked = true
    @State private var link = ""
    @State private var importing = false
    @State private var failure: String?
    @State private var imported: Playlist?
    @State private var skipped = 0
    @State private var task: Task<Void, Never>?
    let onImported: (UUID) -> Void

    var body: some View {
        NavigationStack {
            Form {
                Section("Your Spotify account") {
                    Button {
                        automaticallyImportLiked = true
                        accountImport = true
                    } label: {
                        Label("Import Liked Songs", systemImage: "heart.fill")
                            .frame(minHeight: 44)
                    }.accessibilityIdentifier("spotify-account-import")
                    Button {
                        automaticallyImportLiked = false
                        accountImport = true
                    } label: {
                        Label("Choose my Spotify playlist", systemImage: "music.note.list")
                            .frame(minHeight: 44)
                    }
                    Text("Sign in to Spotify to import Liked Songs or a playlist you can access.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                .disabled(importing || imported != nil)
                Section("Public playlist link") {
                    TextField("https://open.spotify.com/playlist/…", text: $link)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        .accessibilityIdentifier("spotify-playlist-link")
                        .disabled(importing || imported != nil)
                    Text("In Spotify, open your public playlist, choose Share and copy its link.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Button {
                        let requestedLink = link
                        importing = true
                        failure = nil
                        task = Task {
                            defer { importing = false }
                            do {
                                let result = try await library.importSpotifyPlaylist(requestedLink)
                                imported = result.0
                                skipped = result.1
                            } catch is CancellationError { }
                            catch { failure = error.localizedDescription }
                        }
                    } label: {
                        if importing { ProgressView("Importing playlist…") }
                        else { Label(failure == nil ? "Import playlist" : "Retry playlist import", systemImage: "arrow.down.circle.fill") }
                    }.disabled(importing || link.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || imported != nil)
                }
                if let failure {
                    Section { Label(failure, systemImage: "exclamationmark.circle").foregroundStyle(.red) }
                }
                if let imported {
                    Section("Imported") {
                        SpotifyImportResultCard(playlist: imported, skipped: skipped) {
                            onImported(imported.id)
                            dismiss()
                        }
                    }
                }
                Section {
                    Text("Import uses the publicly shared track list that Spotify exposes. Use account import above for Liked Songs and playlists you can access. Music X resolves playback using its existing sources.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .sheet(isPresented: $accountImport) {
                SpotifyAccountImportView(automaticallyImportLiked: automaticallyImportLiked) { id in
                    onImported(id)
                    accountImport = false
                    dismiss()
                }
            }
            .navigationTitle("Import from Spotify")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(imported == nil ? "Cancel" : "Done") {
                        task?.cancel()
                        if let imported { onImported(imported.id) }
                        dismiss()
                    }
                }
            }
        }
        .interactiveDismissDisabled(importing)
        .onDisappear { task?.cancel() }
    }
}

/// Uses the first imported song's cover as a collection preview.
struct SpotifyImportResultCard: View {
    @EnvironmentObject private var library: Library
    let playlist: Playlist
    let skipped: Int
    let open: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 14) {
                if let track = playlist.tracks.lazy.compactMap({ library.data.tracks[$0] }).first {
                    RecordingArt(url: track.artwork, fileName: track.filename, pixels: 200, fallbackTitle: track.title, track: track)
                        .frame(width: 72, height: 72)
                        .clipShape(.rect(cornerRadius: 12))
                } else {
                    Image(systemName: "music.note.list")
                        .font(.title2)
                        .foregroundStyle(Color.indigo)
                        .frame(width: 72, height: 72)
                        .background(Color.indigo.opacity(0.09), in: .rect(cornerRadius: 12))
                }
                VStack(alignment: .leading, spacing: 4) {
                    Label("Imported", systemImage: "checkmark.circle.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.green)
                    Text(playlist.name).font(.headline)
                    Text("\(playlist.tracks.count) music tracks")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            if skipped > 0 {
                Text("\(skipped) unavailable or non-music entries skipped.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Button(action: open) {
                Label("Open playlist", systemImage: "arrow.right")
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
        }
    }
}
