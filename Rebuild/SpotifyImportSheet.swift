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
                    }.accessibilityIdentifier("spotify-account-import")
                    Button {
                        automaticallyImportLiked = false
                        accountImport = true
                    } label: {
                        Label("Choose my Spotify playlist", systemImage: "music.note.list")
                    }
                    Text("Sign in to Spotify to import Liked Songs or a playlist you can access.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section("Public playlist link") {
                    TextField("https://open.spotify.com/playlist/…", text: $link)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        .accessibilityIdentifier("spotify-playlist-link")
                    Text("In Spotify, open your public playlist, choose Share and copy its link.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Button {
                        importing = true
                        failure = nil
                        task = Task {
                            defer { importing = false }
                            do {
                                let result = try await library.importSpotifyPlaylist(link)
                                imported = result.0
                                skipped = result.1
                            } catch is CancellationError { }
                            catch { failure = error.localizedDescription }
                        }
                    } label: {
                        if importing { ProgressView("Importing playlist…") }
                        else { Label("Import playlist", systemImage: "arrow.down.circle") }
                    }.disabled(importing || link.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || imported != nil)
                }
                if let failure {
                    Section { Text(failure).foregroundStyle(.red) }
                }
                if let imported {
                    Section("Imported") {
                        Text(imported.name).font(.headline)
                        Text("\(imported.tracks.count) music tracks imported.")
                        if skipped > 0 { Text("\(skipped) unavailable or non-music entries skipped.") }
                        Button("Open playlist") {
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
