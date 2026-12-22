import SwiftUI
import WebKit

/// The Spotify website owns the login session. Only playlist metadata is returned
/// to Swift; request headers never leave the webpage.
@MainActor
private final class SpotifyAccountBrowser: ObservableObject {
    let webView: WKWebView

    init() {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.defaultWebpagePreferences.preferredContentMode = .desktop
        config.userContentController.addUserScript(WKUserScript(
            source: Self.captureScript, injectionTime: .atDocumentStart, forMainFrameOnly: true
        ))
        webView = WKWebView(frame: .zero, configuration: config)
        openLikedSongs()
    }

    func openLikedSongs() {
        webView.load(URLRequest(url: URL(string: "https://open.spotify.com/collection/tracks")!))
    }

    func selectedPlaylist() async throws -> (SpotifyPlaylistImport, Bool) {
        guard webView.url?.host?.lowercased() == "open.spotify.com" else {
            throw SpotifyPlaylistImport.ImportError.unavailable
        }
        let value = try await webView.callAsyncJavaScript(
            "if (!window.musicXSpotifyImport) throw Error('Open Spotify and sign in first.'); return await window.musicXSpotifyImport();",
            arguments: [:], in: nil, contentWorld: .page
        )
        guard let payload = value as? [String: Any] else { throw SpotifyPlaylistImport.ImportError.unavailable }
        return (try SpotifyPlaylistImport.accountPayload(payload), payload["liked"] as? Bool == true)
    }

    private static let captureScript = #"""

(() => {
  if (location.hostname !== "open.spotify.com" || window.musicXSpotifyImport) return;
  const originalFetch = window.fetch.bind(window);
  const snapshots = new Map();
  const eligible = url => url.protocol === "https:" &&
    url.hostname === "api-partner.spotify.com" && /\/pathfinder\/v[12]\/query$/.test(url.pathname);
  const relevant = name => name === "fetchLibraryTracks" || /LibraryTracks|LikedSongs/.test(name) ||
    (name.startsWith("fetchPlaylist") && !name.includes("Metadata"));

  async function remember(request) {
    try {
      const url = new URL(request.url);
      if (!eligible(url)) return;
      const post = request.method === "POST";
      const body = post ? JSON.parse(await request.clone().text()) : {
        operationName: url.searchParams.get("operationName"),
        variables: JSON.parse(url.searchParams.get("variables") || "{}"),
        extensions: JSON.parse(url.searchParams.get("extensions") || "{}")
      };
      if (!body || !body.operationName || !relevant(body.operationName)) return;
      const key = body.operationName + ":" + (body.variables?.uri || "");
      snapshots.set(key, { request, body, post });
    } catch {}
  }

  window.fetch = function(input, init) {
    try { void remember(new Request(input instanceof Request ? input.clone() : input, init)); } catch {}
    return originalFetch(input, init);
  };
  const open = XMLHttpRequest.prototype.open;
  const header = XMLHttpRequest.prototype.setRequestHeader;
  const send = XMLHttpRequest.prototype.send;
  const xhr = new WeakMap();
  XMLHttpRequest.prototype.open = function(method, url, ...args) {
    try {
      const target = new URL(url, location.href);
      if (eligible(target)) xhr.set(this, {method, url:target.href, headers:new Headers()});
      else xhr.delete(this);
    } catch {}
    return open.call(this, method, url, ...args);
  };
  XMLHttpRequest.prototype.setRequestHeader = function(name, value) {
    try { xhr.get(this)?.headers.append(name, value); } catch {}
    return header.call(this, name, value);
  };
  XMLHttpRequest.prototype.send = function(body) {
    try {
      const info = xhr.get(this);
      if (info) void remember(new Request(info.url, {method:info.method,headers:info.headers,body:body || undefined}));
    } catch {}
    return send.call(this, body);
  };

  function collect(value, inherited, out) {
    if (Array.isArray(value)) { value.forEach(v => collect(v, null, out)); return; }
    if (!value || typeof value !== "object") return;
    const uri = value.uri || inherited || value._uri;
    if (value.__typename === "Episode" || String(uri).startsWith("spotify:episode:")) return;
    const local = String(uri).startsWith("spotify:local:");
    if ((String(uri).startsWith("spotify:track:") || local) && typeof value.name === "string") {
      const artists = value.artists?.items || value.artists || [];
      const artist = Array.isArray(artists) ? artists.map(a => a.profile?.name || a.data?.profile?.name || a.name).filter(Boolean).join(", ") : "";
      out.push({uri, title:value.name, artist:artist || value.artistName || "",
        album:value.albumOfTrack?.name || value.album?.name || value.albumName || "",
        durationMs:value.trackDuration?.totalMilliseconds || value.duration?.totalMilliseconds ||
          value.localTrackDuration?.totalMilliseconds || value.duration_ms || 0});
      return;
    }
    for (const [key, child] of Object.entries(value)) collect(child, key === "data" ? uri : null, out);
  }

  async function page(snapshot, offset, limit) {
    const body = {...snapshot.body, variables:{...snapshot.body.variables, offset, limit}};
    for (let attempt=0; attempt<3; attempt++) {
      const url = new URL(snapshot.request.url);
      const options = {method:snapshot.request.method,headers:new Headers(snapshot.request.headers),
        credentials:snapshot.request.credentials};
      if (snapshot.post) options.body = JSON.stringify(body);
      else url.searchParams.set("variables", JSON.stringify(body.variables));
      const response = await originalFetch(url.href, options);
      if (response.status === 429 && attempt < 2) {
        const seconds = Math.min(30, Math.max(1, Number(response.headers.get("Retry-After")) || 3));
        await new Promise(resolve => setTimeout(resolve, seconds * 1000));
        continue;
      }
      if (!response.ok) throw Error("Spotify returned " + response.status + ". Sign in again or retry.");
      const result = await response.json();
      if (!result.data) throw Error("Spotify did not return playlist data. Open the playlist again.");
      return result.data;
    }
    throw Error("Spotify is busy. Try again shortly.");
  }

  async function importCurrent() {
    const path = location.pathname;
    const liked = /\/collection\/tracks\/?$/.test(path);
    const playlistID = path.match(/\/playlist\/([A-Za-z0-9]{22})(?:\/|$)/)?.[1];
    if (!liked && !playlistID) throw Error("Open Liked Songs or a playlist in Spotify first.");
    const candidates = [...snapshots.values()].filter(s => {
      const op = s.body.operationName;
      return liked ? op === "fetchLibraryTracks" || /LibraryTracks|LikedSongs/.test(op) :
        op.startsWith("fetchPlaylist") && String(s.body.variables?.uri || "").endsWith(":" + playlistID);
    });
    if (!candidates.length) throw Error("Wait for the Spotify track list to load, then retry. If needed, reload this page.");
    let lastError;
    for (const snap of candidates.reverse()) {
      try {
        const tracks = [];
        let name = liked ? "Liked Songs" : document.title.replace(/\s*[|\-]\s*Spotify.*$/i, "").trim();
        let offset = 0, skipped = 0, previous = "";
        const limit = Math.max(10, Math.min(100, Number(snap.body.variables?.limit) || 50));
        for (let i=0; i<400; i++) {
          const data = await page(snap, offset, limit);
          const root = data.playlistV2 || data.playlist;
          if (!liked && root?.name) name = root.name;
          const list = liked ? data.me?.library?.tracks || data.me?.libraryV3?.tracks || data.me?.tracks :
            root?.content || root?.tracks;
          if (!Array.isArray(list?.items)) throw Error("Spotify changed the playlist response. Reload and try again.");
          if (!list.items.length) {
            if (list.totalCount > offset) throw Error("Spotify returned an incomplete page. Retry.");
            return {name, liked, tracks, skipped};
          }
          const signature = JSON.stringify(list.items);
          if (signature === previous) throw Error("Spotify repeated a page. Retry to avoid missing songs.");
          previous = signature;
          for (const item of list.items) {
            const found = [];
            collect(item, null, found);
            if (found.length) tracks.push(...found); else skipped++;
          }
          offset += list.items.length;
          if (Number.isFinite(list.totalCount) && offset >= list.totalCount) return {name, liked, tracks, skipped};
        }
        throw Error("Playlist exceeds the import limit. No incomplete playlist was saved.");
      } catch (error) { lastError = error; }
    }
    throw lastError || Error("Could not read playlist.");
  }
  Object.defineProperty(window, "musicXSpotifyImport", {value:importCurrent});
})();

"""#
}

private struct SpotifyBrowserView: UIViewRepresentable {
    let webView: WKWebView
    func makeUIView(context: Context) -> WKWebView { webView }
    func updateUIView(_ view: WKWebView, context: Context) {}
}

struct SpotifyAccountImportView: View {
    @EnvironmentObject private var library: Library
    @Environment(\.dismiss) private var dismiss
    @StateObject private var browser = SpotifyAccountBrowser()
    @State private var busy = false
    @State private var error: String?
    @State private var result: Playlist?
    @State private var skipped = 0
    @State private var task: Task<Void, Never>?
    let onImported: (UUID) -> Void

    var body: some View {
        NavigationStack {
            VStack(spacing: 8) {
                Text("Sign in on Spotify's website. Open Liked Songs or one of your playlists, then import it here.")
                    .font(.footnote).foregroundStyle(.secondary).padding(.horizontal)
                SpotifyBrowserView(webView: browser.webView)
                    .frame(maxHeight: .infinity)
                if let error { Text(error).font(.footnote).foregroundStyle(.red).padding(.horizontal) }
                if let result {
                    Text("\(result.name) · \(result.tracks.count) imported" + (skipped > 0 ? " · \(skipped) skipped" : ""))
                        .font(.subheadline.weight(.semibold))
                    Button("Open imported playlist") { onImported(result.id); dismiss() }
                        .buttonStyle(.borderedProminent)
                } else {
                    HStack {
                        Button("Liked Songs") { browser.openLikedSongs() }
                        Button("Reload") { browser.webView.reload() }
                        Spacer()
                        Button {
                            busy = true
                            error = nil
                            task = Task {
                                defer { busy = false }
                                do {
                                    let (source, liked) = try await browser.selectedPlaylist()
                                    try Task.checkCancellation()
                                    let saved = try library.saveSpotifyPlaylist(source, liked: liked)
                                    result = saved.0
                                    skipped = saved.1
                                } catch is CancellationError { }
                                catch { self.error = error.localizedDescription }
                            }
                        } label: {
                            if busy { ProgressView("Importing…") }
                            else { Text("Import playlist") }
                        }.buttonStyle(.borderedProminent)
                    }.padding(.horizontal).disabled(busy)
                }
            }.padding(.bottom, 8)
            .navigationTitle("Spotify account")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") {
                        task?.cancel()
                        if let result { onImported(result.id) }
                        dismiss()
                    }
                }
            }
        }
        .onDisappear { task?.cancel() }
        .interactiveDismissDisabled(busy)
    }
}

