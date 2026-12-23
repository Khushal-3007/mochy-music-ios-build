import SwiftUI
import WebKit

/// The Spotify website owns the login session. Only playlist metadata is returned
/// to Swift; request headers never leave the webpage.
@MainActor
private final class SpotifyAccountBrowser: NSObject, ObservableObject, WKNavigationDelegate, WKUIDelegate {
    let webView: WKWebView
    @Published private(set) var status = "Sign in to your Spotify account"
    @Published private(set) var selection: Selection?
    @Published private(set) var selectionReady = false
    var readyForLikedImport: Bool { selection == .liked && selectionReady }

    enum Selection: Equatable {
        case liked, playlist
        var title: String { self == .liked ? "Liked Songs" : "playlist" }
    }
    private var desktopLibrary = false
    private var handoffPending = false
    private var cookieCheckPending = false
    private var evaluatedURL: URL?
    private var observer: Task<Void, Never>?

    override init() {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.defaultWebpagePreferences.preferredContentMode = .mobile
        config.userContentController.addUserScript(WKUserScript(
            source: Self.captureScript, injectionTime: .atDocumentStart, forMainFrameOnly: true
        ))
        webView = WKWebView(frame: .zero, configuration: config)
        super.init()
        webView.navigationDelegate = self
        webView.uiDelegate = self
        // Match the Android sign-in entry point. The continue target is a web URL.
        handoffPending = true
        webView.load(URLRequest(url: SpotifyLoginNavigation.loginURL))
        checkSession()
        observer = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(1500))
                guard let self, !Task.isCancelled else { return }
                self.checkSession()
            }
        }
    }

    func stop() {
        observer?.cancel()
        observer = nil
        webView.stopLoading()
    }

    func reload() {
        selectionReady = false
        webView.reload()
    }

    func openLikedSongs() {
        // A manual retry always reaches the web library, even if Spotify has
        // changed its session-cookie name. The website will request login if needed.
        desktopLibrary = true
        handoffPending = false
        selection = nil
        selectionReady = false
        status = "Opening Spotify Liked Songs…"
        webView.load(URLRequest(url: SpotifyLoginNavigation.libraryURL))
    }

    func resumeAfterHandoff() {
        // Returning from a universal link or verification app must not leave
        // the in-app web view waiting on an unsupported deep link.
        if !desktopLibrary { handoffPending = true }
        checkSession()
    }

    private func checkSession() {
        if desktopLibrary, let url = webView.url, url.host == "open.spotify.com" {
            let selected: Selection?
            if url.path.hasSuffix("/collection/tracks") || url.path.hasSuffix("/collection/tracks/") {
                selected = .liked
            } else if url.pathComponents.contains("playlist") {
                selected = .playlist
            } else {
                selected = nil
            }
            if evaluatedURL != url || selection != selected {
                evaluatedURL = url
                selection = selected
                selectionReady = false
            }
            guard let selected else {
                status = "Open Liked Songs or a playlist in Spotify."
                return
            }
            guard !webView.isLoading else { return }
            webView.evaluateJavaScript("Boolean(window.musicXSpotifyImportReady && window.musicXSpotifyImportReady())") { [weak self] value, _ in
                guard let self, self.webView.url == url, !self.webView.isLoading else { return }
                let ready = (value as? Bool) == true
                self.selectionReady = ready
                self.status = ready ? "\(selected.title.capitalized) ready to import" : "Loading \(selected.title)…"
            }
            return
        }
        guard !cookieCheckPending else { return }
        cookieCheckPending = true
        webView.configuration.websiteDataStore.httpCookieStore.getAllCookies { [weak self] cookies in
            guard let self else { return }
            self.cookieCheckPending = false
            // Test session presence only. Cookie values never leave WebKit.
            let signedIn = cookies.contains {
                ($0.domain == "spotify.com" || $0.domain.hasSuffix(".spotify.com") || $0.domain == ".spotify.com") &&
                $0.name == "sp_dc" && !$0.value.isEmpty &&
                ($0.expiresDate.map { $0 > Date() } ?? true)
            }
            guard signedIn else { return }
            guard self.handoffPending || SpotifyLoginNavigation.isPostLogin(self.webView.url) else { return }
            self.desktopLibrary = true
            self.handoffPending = false
            self.selection = nil
            self.selectionReady = false
            self.status = "Signed in. Loading Liked Songs…"
            self.webView.load(URLRequest(url: SpotifyLoginNavigation.libraryURL))
        }
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 preferences: WKWebpagePreferences,
                 decisionHandler: @escaping (WKNavigationActionPolicy, WKWebpagePreferences) -> Void) {
        guard let url = action.request.url else {
            decisionHandler(.cancel, preferences)
            return
        }
        if SpotifyLoginNavigation.isAppHandoff(url) {
            decisionHandler(.cancel, preferences)
            handoffPending = true
            status = "Completing sign-in inside Music X…"
            checkSession()
            return
        }
        guard url.scheme == "https" || url.scheme == "about" else {
            decisionHandler(.cancel, preferences)
            return
        }
        if url.host == "accounts.spotify.com" && url.path.contains("/login") {
            desktopLibrary = false
            selection = nil
            selectionReady = false
            status = "Sign in to your Spotify account"
        }
        preferences.preferredContentMode = desktopLibrary && url.host == "open.spotify.com" ? .desktop : .mobile
        // Reissue tapped Spotify links as browser navigations to keep iOS
        // universal links from launching the installed Spotify application.
        if SpotifyLoginNavigation.isSpotifyWebURL(url),
           (action.navigationType == .linkActivated || action.targetFrame == nil) {
            decisionHandler(.cancel, preferences)
            selectionReady = false
            webView.load(action.request)
            return
        }
        decisionHandler(.allow, preferences)
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        selectionReady = false
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        checkSession()
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        // External app handoffs can finish as cancelled navigations. Cookies
        // are still checked and a signed-in session is sent to the web library.
        if (error as NSError).code != NSURLErrorCancelled {
            status = "If sign-in finished, tap Liked Songs to continue."
        }
        checkSession()
    }

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = navigationAction.request.url {
            if SpotifyLoginNavigation.isAppHandoff(url) {
                handoffPending = true
                checkSession()
            } else if url.scheme == "https" {
                webView.load(navigationAction.request)
            }
        }
        return nil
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
      const album = value.albumOfTrack || value.album || {};
      const images = album.coverArt?.sources || album.images || value.coverArt?.sources || value.images || [];
      const artwork = Array.isArray(images) ? [...images].sort((a, b) => (b.width || 0) - (a.width || 0)).find(a => a.url)?.url : undefined;
      out.push({uri, title:value.name, artist:artist || value.artistName || "",
        album:value.albumOfTrack?.name || value.album?.name || value.albumName || "",
        artwork:artwork || "",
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
  Object.defineProperty(window, "musicXSpotifyImportReady", {value:() => {
    const liked = /\/collection\/tracks\/?$/.test(location.pathname);
    const id = location.pathname.match(/\/playlist\/([A-Za-z0-9]{22})(?:\/|$)/)?.[1];
    if (!liked && !id) return false;
    return [...snapshots.values()].some(s => {
      const op = s.body.operationName;
      return liked ? op === "fetchLibraryTracks" || /LibraryTracks|LikedSongs/.test(op) :
        op.startsWith("fetchPlaylist") && String(s.body.variables?.uri || "").endsWith(":" + id);
    });
  }});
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
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var browser = SpotifyAccountBrowser()
    @State private var busy = false
    @State private var attemptedAutomaticImport = false
    @State private var error: String?
    @State private var result: Playlist?
    @State private var skipped = 0
    @State private var task: Task<Void, Never>?
    let automaticallyImportLiked: Bool
    let onImported: (UUID) -> Void

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    if busy || (browser.selection != nil && !browser.selectionReady) {
                        ProgressView()
                    } else {
                        Image(systemName: browser.selectionReady ? "checkmark.circle.fill" : "person.crop.circle")
                            .foregroundStyle(Color.indigo)
                    }
                    Text(busy ? "Importing tracks from Spotify…" : browser.status)
                        .font(.subheadline.weight(.medium))
                    Spacer()
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(uiColor: .secondarySystemBackground))

                if let result {
                    SpotifyImportResultCard(playlist: result, skipped: skipped) {
                        onImported(result.id)
                        dismiss()
                    }
                    .padding(20)
                    Spacer()
                } else {
                    SpotifyBrowserView(webView: browser.webView)
                        .frame(maxHeight: .infinity)
                    VStack(alignment: .leading, spacing: 12) {
                        if let error {
                            Label(error, systemImage: "exclamationmark.circle")
                                .font(.footnote).foregroundStyle(.red)
                                .accessibilityLabel("Import failed. " + error)
                        }
                        HStack {
                            Button { browser.openLikedSongs() } label: {
                                Label("Liked Songs", systemImage: "heart")
                                    .frame(minHeight: 44)
                            }
                            Spacer()
                            Button { browser.reload() } label: {
                                Label("Reload", systemImage: "arrow.clockwise")
                                    .frame(minHeight: 44)
                            }
                        }
                        .buttonStyle(.bordered)
                        .disabled(busy)
                        Button(action: importSelected) {
                            if busy {
                                HStack {
                                    ProgressView().tint(.white)
                                    Text("Importing…")
                                }.frame(maxWidth: .infinity, minHeight: 44)
                            } else {
                                Label(importActionTitle, systemImage: "arrow.down.circle.fill")
                                    .frame(maxWidth: .infinity, minHeight: 44)
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(busy || !browser.selectionReady)
                    }
                    .padding(16)
                    .background(.regularMaterial)
                }
            }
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
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { browser.resumeAfterHandoff() }
        }
        .onChange(of: browser.readyForLikedImport) { _, ready in
            if automaticallyImportLiked && ready && !attemptedAutomaticImport && !busy && result == nil {
                attemptedAutomaticImport = true
                importSelected()
            }
        }
        .onDisappear { task?.cancel(); browser.stop() }
        .interactiveDismissDisabled(busy)
    }

    private var importActionTitle: String {
        guard browser.selectionReady, let selection = browser.selection else { return "Waiting for track list" }
        if error != nil { return "Retry " + selection.title + " import" }
        return "Import " + selection.title
    }

    private func importSelected() {
        guard !busy, browser.selectionReady, result == nil else { return }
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
    }
}

