import SwiftUI
import UniformTypeIdentifiers
import UIKit

@main
struct MochyRebuildApp: App {
    @StateObject private var library: Library
    @StateObject private var player: Player
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showingLaunchMark = true

    init() {
        #if DEBUG
        if ProcessInfo.processInfo.environment["MUSICX_RESET_PLAYER_STYLE"] == "1" {
            UserDefaults.standard.set(RecordingPlayerStyle.flagship.rawValue, forKey: "recording.player.layout")
        }
        #endif
        let store = Library()
        _library = StateObject(wrappedValue: store)
        _player = StateObject(wrappedValue: Player(library: store))
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                RecordingShell(launchReady: !showingLaunchMark)
                    .allowsHitTesting(!showingLaunchMark)
                    .accessibilityHidden(showingLaunchMark)

                if showingLaunchMark {
                    Image("RecordingSplashMark")
                        .accessibilityLabel("Music X")
                        .accessibilityIdentifier("recording-launch-mark")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color.black)
                        .ignoresSafeArea()
                        .transition(.opacity)
                        .zIndex(1)
                        .task {
                            do { try await Task.sleep(for: .milliseconds(700)) }
                            catch { return }
                            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) {
                                showingLaunchMark = false
                            }
                        }
                }
            }
            .environmentObject(library)
            .environmentObject(player)
            .environmentObject(player.playbackClock)
        }
    }
}

enum RecordingTab: String, CaseIterable {
    case home = "Home", deck = "Mixes", search = "Search", library = "Library", profile = "Profile"
}

private struct MusicXDockHeightKey: EnvironmentKey {
    static let defaultValue: CGFloat = 0
}

private extension EnvironmentValues {
    var musicXDockHeight: CGFloat {
        get { self[MusicXDockHeightKey.self] }
        set { self[MusicXDockHeightKey.self] = newValue }
    }
}

struct RecordingBottomSpacer: View {
    @Environment(\.musicXDockHeight) private var dockHeight

    var body: some View {
        Color.clear
            .frame(height: dockHeight)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

enum HomeRevealStage {
    case chrome, placeholders, content
}

struct RecordingShell: View {
    let launchReady: Bool
    @State private var homeRevealStage = HomeRevealStage.chrome
    @EnvironmentObject private var player: Player
    @EnvironmentObject private var library: Library
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var tab = RecordingTab.home
    @State private var visitedTabs: Set<RecordingTab> = [.home]
    @StateObject private var velora = VeloraFeed()
    @State private var adding = false
    @State private var previousMixTab = RecordingTab.home
    @State private var previousProfileTab = RecordingTab.home
    @State private var searchEditing = false
    @State private var expanded = ProcessInfo.processInfo.environment["MOCHY_LYRICS_REVIEW"] == "1" || ProcessInfo.processInfo.environment["MOCHY_TURNTABLE_REVIEW"] == "1" || ProcessInfo.processInfo.environment["MOCHY_STYLES_REVIEW"] == "1" || ProcessInfo.processInfo.environment["MOCHY_FULLVIEW_REVIEW"] == "1" || ProcessInfo.processInfo.environment["MOCHY_IPOD_REVIEW"] == "1" || ProcessInfo.processInfo.environment["MOCHY_BEDSIDE_REVIEW"] == "1" || ProcessInfo.processInfo.environment["MOCHY_COVER_REVIEW"] == "1"
    @State private var safeInsets = EdgeInsets()
    private struct ErrorNotice: Identifiable, Equatable {
        enum Source: Equatable { case playback, library }
        let id = UUID()
        let source: Source
        let message: String
        let occurrence: UUID?
    }
    @State private var errorNotice: ErrorNotice?
    @State private var linkError: String?
    @State private var linkTask: Task<Void, Never>?
    @Namespace private var coverMotion
    @State private var systemTabHeight: CGFloat = 64

    var body: some View {
        ZStack {
            GeometryReader { geometry in
                ZStack(alignment: .bottom) {
                    ForEach(RecordingTab.allCases, id: \.self) { item in
                        if visitedTabs.contains(item) {
                            NavigationStack {
                                tabRoot(item)
                                    .toolbar(.hidden, for: .navigationBar)
                            }
                            .environment(\.colorScheme, .light)
                            .environment(\.musicXDockHeight, item == .search && searchEditing ? 0 : 8)
                            .tint(Color.indigo)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .padding(.bottom, item == .search && searchEditing ? 0 : systemTabHeight + (player.track == nil ? 8 : 76))
                            .opacity(item == tab ? 1 : 0)
                            .allowsHitTesting(item == tab)
                            .accessibilityHidden(item != tab)
                        }
                    }

                    if !expanded && !(tab == .search && searchEditing) {
                        chrome
                        NativeMusicTabBar(selection: tab == .profile ? previousProfileTab : tab, darkSurface: false, height: $systemTabHeight, onSelect: select)
                            .ignoresSafeArea(.container, edges: .all)
                    }
                }
                .background(Color(red: 0.98, green: 0.975, blue: 0.96).ignoresSafeArea())
                .onAppear { safeInsets = geometry.safeAreaInsets }
                .onChange(of: geometry.safeAreaInsets, initial: true) { _, value in safeInsets = value }
            }
            .accessibilityHidden(expanded)
            .allowsHitTesting(!expanded)

            if expanded, let track = player.track {
                RecordingPlayer(track: track, safeArea: safeInsets, coverMotion: coverMotion) { setPlayer(false) }
                    .ignoresSafeArea()
                    .transition(.opacity)
                    .zIndex(2)
            }
        }
        .tint(expanded ? Color.white : Color.indigo)
        .preferredColorScheme(!launchReady || expanded ? .dark : .light)
        .environmentObject(velora)
        .onChange(of: player.track?.id) { _, id in
            if id == nil && expanded { setPlayer(false) }
        }
        .task { await velora.load(library) }
        .sheet(isPresented: $adding) {
            NavigationStack {
                RecordingLibrary(openProfile: { adding = false; select(.profile) })
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { adding = false } } }
            }.preferredColorScheme(.light)
        }
        .task(id: launchReady) {
            guard launchReady, homeRevealStage == .chrome else { return }
            if reduceMotion || expanded {
                homeRevealStage = .content
                return
            }
            do {
                try await Task.sleep(for: .milliseconds(75))
                withAnimation(.easeOut(duration: 0.16)) { homeRevealStage = .placeholders }
                try await Task.sleep(for: .milliseconds(145))
                withAnimation(.easeOut(duration: 0.30)) { homeRevealStage = .content }
            } catch { return }
        }
        #if DEBUG
        .task { await RecordingPlaybackFixture.startIfRequested(library: library, player: player) }
        #endif
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { player.checkpoint() }
        }
        .onOpenURL { url in open(url) }
        .task(id: errorNotice?.id) {
            guard errorNotice == nil else { return }
            do { try await Task.sleep(for: .milliseconds(250)) } catch { return }
            showNextError()
        }
        .onChange(of: player.error, initial: true) { _, _ in showNextError() }
        .onChange(of: library.error, initial: true) { _, _ in showNextError() }
        .alert(item: $errorNotice) { notice in
            let dismiss = Alert.Button.cancel(Text("OK")) { clearError(notice) }
            if notice.source == .playback, let occurrence = notice.occurrence {
                return Alert(title: Text("Playback failed"), message: Text(notice.message),
                             primaryButton: .default(Text("Retry loading")) {
                                 clearError(notice)
                                 if player.currentOccurrenceID == occurrence { player.retryCurrent() }
                             }, secondaryButton: dismiss)
            }
            if notice.source == .library && !library.isReadable {
                return Alert(title: Text("Local library unavailable"), message: Text(notice.message),
                             primaryButton: .default(Text("Retry opening library")) {
                                 clearError(notice)
                                 if library.retryOpen() { player.restoreRecoveredLibraryQueue() }
                             }, secondaryButton: dismiss)
            }
            return Alert(title: Text("Music X"), message: Text(notice.message), dismissButton: dismiss)
        }
        .alert("Couldn’t open this link", isPresented: Binding(
            get: { linkError != nil }, set: { if !$0 { linkError = nil } }
        )) {
            Button("OK") { linkError = nil }
        } message: {
            Text(linkError ?? "")
        }
    }

    private func showNextError() {
        guard errorNotice == nil else { return }
        if let message = player.error {
            errorNotice = ErrorNotice(source: .playback, message: message, occurrence: player.currentOccurrenceID)
        } else if let message = library.error {
            errorNotice = ErrorNotice(source: .library, message: message, occurrence: nil)
        }
    }

    private func clearError(_ notice: ErrorNotice) {
        switch notice.source {
        case .playback:
            if player.error == notice.message && player.currentOccurrenceID == notice.occurrence { player.error = nil }
        case .library:
            if library.error == notice.message { library.error = nil }
        }
    }

    private var chrome: some View {
        VStack(spacing: 7) {
            if let track = player.track {
                HStack(spacing: 8) {
                    Button { setPlayer(true) } label: {
                        HStack(spacing: 10) {
                            RecordingArt(url: track.artwork, fileName: track.filename, pixels: 160, fallbackTitle: track.title, track: track)
                                .matchedGeometryEffect(id: "currentCover-" + track.id, in: coverMotion)
                                .frame(width: 45, height: 45)
                                .clipShape(.rect(cornerRadius: 9))
                            VStack(alignment: .leading, spacing: 3) {
                                Text(track.title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                                Text(track.artist).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
                            }
                            Spacer(minLength: 2)
                        }
                        .contentShape(Rectangle())
                    }
                    .accessibilityLabel("Open player")
                    .accessibilityValue(track.title)
                    Button { player.toggle() } label: {
                        MusicXTransportImage()
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel(player.wantsPlay ? "Pause" : "Play")
                    .accessibilityValue(player.transportStatus)
                    .accessibilityIdentifier("musicx-mini-transport")
                    Button { player.next() } label: {
                        Image(systemName: "forward.fill").frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Next track")
                    .disabled(!player.canAdvance)
                    .opacity(player.canAdvance ? 1 : 0.45)
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 9)
                .frame(height: 60)
                .modifier(MusicXMiniPlayerMaterial())
                .foregroundStyle(Color.primary)
                .overlay(alignment: .bottomLeading) {
                    RecordingMiniProgress(duration: player.duration, color: Color.indigo)
                        .padding(.horizontal, 13)
                        .allowsHitTesting(false)
                }
                .gesture(DragGesture(minimumDistance: 20).onEnded { value in
                    if value.translation.height < -22 { setPlayer(true) }
                })
            }

        }
        .foregroundStyle(.primary)
        .padding(.horizontal, 21)
        .padding(.bottom, systemTabHeight + 8)
        .environment(\.colorScheme, .light)
    }

    private func showMix(_ mix: VeloraMix) {
        if tab != .deck { previousMixTab = tab }
        velora.selection = VeloraSelection(mix)
        select(.deck)
    }

    @ViewBuilder private func tabRoot(_ item: RecordingTab) -> some View {
        switch item {
        case .home:
            VeloraHome(profile: { select(.profile) }, browseLibrary: { select(.library) }, browseSearch: { select(.search) }, open: showMix, isActive: { tab == .home && !expanded })
        case .deck:
            VeloraDeck(mix: velora.selectedMix(in: library), isActive: { tab == .deck && !expanded }, back: { select(previousMixTab) })
        case .search:
            RecordingSearch(openProfile: { select(.profile) }, onEditingChanged: { searchEditing = $0 })
        case .library: VeloraGrid(open: showMix, manage: { adding = true })
        case .profile: RecordingProfile(onBack: { select(previousProfileTab) })
        }
    }

    private func select(_ item: RecordingTab) {
        guard item != tab else { return }
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        searchEditing = false
        if item == .profile { previousProfileTab = tab }
        if item != .home { homeRevealStage = .content }
        visitedTabs.insert(item)
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) { tab = item }
    }

    private func setPlayer(_ visible: Bool) {
        withAnimation(reduceMotion ? nil : .spring(response: 0.57, dampingFraction: 0.83)) {
            expanded = visible
        }
    }

    private func open(_ incoming: URL) {
        linkTask?.cancel()
        let value = incoming.scheme == "mochy-ios"
            ? URLComponents(url: incoming, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "url" })?.value
            : incoming.absoluteString
        guard let value, let url = URL(string: value), url.scheme?.lowercased() == "https",
              let hostName = url.host, !hostName.isEmpty else {
            linkError = MusicError.invalidURL.localizedDescription
            return
        }
        let host = hostName.lowercased()
        linkTask = Task {
            let candidate = host == "youtu.be" ? url.lastPathComponent :
                URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "v" })?.value
            if ["youtu.be", "www.youtube.com", "music.youtube.com", "youtube.com"].contains(host) {
                guard let candidate = candidate?.nonEmpty else {
                    if !Task.isCancelled { linkError = MusicError.invalidURL.localizedDescription }
                    return
                }
                do {
                    guard let track = try await Catalog.linkedTrack(videoID: candidate) else { throw MusicError.invalidURL }
                    if !Task.isCancelled { player.startRadio(track, fromLink: true) }
                } catch {
                    if !Task.isCancelled { linkError = error.localizedDescription }
                }
            } else {
                player.start(Track(id: "link:" + url.absoluteString, source: .link,
                                   title: url.deletingPathExtension().lastPathComponent.nonEmpty ?? "Audio",
                                   artist: "", media: url))
            }
        }
    }
}

private struct RecordingMiniProgress: View {
    @EnvironmentObject private var playbackClock: PlaybackClock
    let duration: Double
    let color: Color

    var body: some View {
        let fraction = PlaybackDuration.valid(duration).map { min(1, max(0, playbackClock.position / $0)) } ?? 0
        GeometryReader { geometry in
            Capsule().fill(color)
                .frame(width: geometry.size.width * fraction, height: 2)
                .frame(maxHeight: .infinity, alignment: .bottom)
        }
    }
}

struct RecordingArt: View {
    @EnvironmentObject private var library: Library
    var url: URL?
    var fileName: String? = nil
    var pixels = 500
    var fallbackTitle: String? = nil
    var track: Track? = nil
    @State private var image: UIImage?
    @State private var imageKey: String?

    private var key: String? {
        [fileName, url?.absoluteString, track?.id, String(ArtworkLoader.renditionSize(pixels))]
            .compactMap { $0 }.joined(separator: "|")
    }

    var body: some View {
        GeometryReader { bounds in
            ZStack {
                Color(white: 0.13)
                if let image, imageKey == key {
                    Image(uiImage: image)
                        .resizable().scaledToFill()
                        .frame(width: bounds.size.width, height: bounds.size.height)
                } else if let title = fallbackTitle?.nonEmpty ?? track?.title.nonEmpty {
                    MusicXGeneratedCover(title: title)
                } else {
                    Image(systemName: "music.note").foregroundStyle(.white.opacity(0.5))
                }
            }
            .frame(width: bounds.size.width, height: bounds.size.height)
            .clipped()
        }
        .task(id: key) {
            let requested = key
            let result: UIImage?
            if let fileName, let cover = library.fileURL(fileName + ".cover"),
               let local = await ArtworkLoader.image(for: cover, pixels: pixels) {
                result = local
            } else if let url, let remote = await ArtworkLoader.image(for: url, pixels: pixels) {
                result = remote
            } else if let track {
                result = await ArtworkLoader.image(for: track, pixels: pixels)
            } else {
                result = nil
            }
            guard !Task.isCancelled else { return }
            imageKey = requested
            image = result
        }
        .accessibilityHidden(true)
    }
}

private struct MusicXMiniPlayerMaterial: ViewModifier {
    @ViewBuilder func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            content.glassEffect(.regular, in: RoundedRectangle(cornerRadius: 18))
        } else {
            content.background(.regularMaterial, in: .rect(cornerRadius: 18))
        }
        #else
        content.background(.regularMaterial, in: .rect(cornerRadius: 18))
        #endif
    }
}

struct MusicXTransportImage: View {
    @EnvironmentObject private var player: Player

    var body: some View {
        Image(systemName: player.wantsPlay ? "pause.fill" : "play.fill")
            .overlay(alignment: .topTrailing) {
                if player.waitingForPlayback {
                    ProgressView().controlSize(.mini).tint(.primary).offset(x: 10, y: -5)
                        .accessibilityHidden(true)
                }
            }
    }
}

/// One generated fallback identity used in every native artwork surface.
struct MusicXGeneratedCover: View {
    let title: String

    var body: some View {
        let seed = title.utf8.reduce(0) { ($0 * 31 + Int($1)) % 997 }
        let color = Color(hue: Double((seed * 73) % 360) / 360, saturation: 0.82, brightness: 0.89)
        GeometryReader { bounds in
            let size = min(bounds.size.width, bounds.size.height)
            ZStack {
                LinearGradient(colors: [color, .black], startPoint: .topLeading, endPoint: .bottomTrailing)
                ForEach(0..<10, id: \.self) { i in
                    Circle().stroke(.white.opacity(0.34), lineWidth: size * 0.009)
                        .frame(width: size * (0.45 + CGFloat(i) * 0.068))
                        .offset(x: size * (seed.isMultiple(of: 2) ? 0.25 : -0.25), y: size * 0.15)
                }
                if size >= 64 {
                    Text(title.uppercased()).font(.system(size: size * 0.15, weight: .black, design: .serif))
                        .multilineTextAlignment(.center).foregroundStyle(.white)
                        .lineLimit(2).minimumScaleFactor(0.6).padding(size * 0.1)
                }
            }.frame(width: bounds.size.width, height: bounds.size.height).clipped()
        }
    }
}

struct RecordingHeader: View {
    let title: String
    var openProfile: (() -> Void)? = nil

    var body: some View {
        HStack {
            Text(title)
                .font(.system(.title2, design: .rounded).weight(.bold)).tracking(-0.6)
                .foregroundStyle(.primary)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            if let openProfile {
                Button(action: openProfile) {
                    Image(systemName: "person.crop.circle.fill")
                        .font(.system(size: 21, weight: .medium)).foregroundStyle(Color.indigo)
                        .frame(width: 44, height: 44)
                        .background(Color(uiColor: .secondarySystemBackground), in: Circle())
                        .contentShape(Circle())
                }.buttonStyle(.plain).accessibilityLabel("Open profile")
            }
        }
    }
}

extension View {
    func recordingPanel(radius: CGFloat = 16) -> some View {
        background(Color(uiColor: .secondarySystemBackground), in: .rect(cornerRadius: radius))
    }
}
