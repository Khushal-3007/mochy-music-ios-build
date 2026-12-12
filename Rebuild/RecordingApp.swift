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
                        .accessibilityLabel("Devify")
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
            .preferredColorScheme(.dark)
        }
    }
}

enum RecordingTab: String, CaseIterable {
    case home = "Home", search = "Search", library = "Library", profile = "Profile"

    var icon: String {
        switch self {
        case .home: "house.fill"
        case .search: "magnifyingglass"
        case .library: "music.note.list"
        case .profile: "music.note"
        }
    }
}

struct RecordingBottomSpacer: View {
    @EnvironmentObject private var player: Player

    var body: some View {
        Color.clear
            .frame(height: player.track == nil ? 96 : 168)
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
    @State private var expanded = ProcessInfo.processInfo.environment["MOCHY_LYRICS_REVIEW"] == "1" || ProcessInfo.processInfo.environment["MOCHY_TURNTABLE_REVIEW"] == "1" || ProcessInfo.processInfo.environment["MOCHY_STYLES_REVIEW"] == "1" || ProcessInfo.processInfo.environment["MOCHY_FULLVIEW_REVIEW"] == "1" || ProcessInfo.processInfo.environment["MOCHY_IPOD_REVIEW"] == "1" || ProcessInfo.processInfo.environment["MOCHY_BEDSIDE_REVIEW"] == "1" || ProcessInfo.processInfo.environment["MOCHY_COVER_REVIEW"] == "1"
    @State private var safeInsets = EdgeInsets()
    @State private var linkError: String?
    @State private var linkTask: Task<Void, Never>?
    @Namespace private var coverMotion
    @Namespace private var tabMotion

    var body: some View {
        ZStack {
            GeometryReader { geometry in
                ZStack(alignment: .bottom) {
                    NavigationStack {
                        Group {
                            switch tab {
                            case .home: RecordingHome(revealStage: homeRevealStage, openProfile: { select(.profile) })
                            case .search: RecordingSearch(openProfile: { select(.profile) })
                            case .library: RecordingLibrary(openProfile: { select(.profile) })
                            case .profile: RecordingProfile()
                            }
                        }
                        .toolbar(.hidden, for: .navigationBar)
                    }
                    .id(tab)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    if !expanded { chrome }
                }
                .background(Color.black.ignoresSafeArea())
                .onAppear { safeInsets = geometry.safeAreaInsets }
                .onChange(of: geometry.safeAreaInsets, initial: true) { _, value in safeInsets = value }
            }
            .accessibilityHidden(expanded)

            if expanded, let track = player.track {
                RecordingPlayer(track: track, safeArea: safeInsets, coverMotion: coverMotion) { setPlayer(false) }
                    .ignoresSafeArea()
                    .transition(.opacity)
                    .zIndex(2)
            }
        }
        .tint(.white)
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
        .alert("Mochy Music", isPresented: Binding(
            get: { player.error != nil || library.error != nil },
            set: { if !$0 { player.error = nil; library.error = nil } }
        )) {
            Button("OK") { player.error = nil; library.error = nil }
        } message: {
            Text(player.error ?? library.error ?? "")
        }
        .alert("Couldn’t open this link", isPresented: Binding(
            get: { linkError != nil }, set: { if !$0 { linkError = nil } }
        )) {
            Button("OK") { linkError = nil }
        } message: {
            Text(linkError ?? "")
        }
    }

    private var chrome: some View {
        VStack(spacing: 7) {
            if let track = player.track, tab != .home || homeRevealStage != .chrome {
                HStack(spacing: 8) {
                    Button { setPlayer(true) } label: {
                        HStack(spacing: 10) {
                            RecordingArt(url: track.artwork, fileName: track.filename, pixels: 160)
                                .matchedGeometryEffect(id: "currentCover", in: coverMotion)
                                .frame(width: 45, height: 45)
                                .clipShape(.rect(cornerRadius: 9))
                            VStack(alignment: .leading, spacing: 3) {
                                Text(track.title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                                Text(track.artist).font(.system(size: 12)).foregroundStyle(.white.opacity(0.77)).lineLimit(1)
                            }
                            Spacer(minLength: 2)
                        }
                        .contentShape(Rectangle())
                    }
                    .accessibilityLabel("Open player")
                    .accessibilityValue(track.title)
                    Button { player.toggle() } label: {
                        Image(systemName: player.playing ? "pause.fill" : "play.fill")
                            .frame(width: 34, height: 44)
                    }
                    .accessibilityLabel(player.playing ? "Pause" : "Play")
                    Button { player.next() } label: {
                        Image(systemName: "forward.fill").frame(width: 32, height: 44)
                    }
                    .accessibilityLabel("Next track")
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 9)
                .frame(height: 60)
                .background(.regularMaterial, in: .rect(cornerRadius: 18))
                .environment(\.colorScheme, .dark)
                .gesture(DragGesture(minimumDistance: 20).onEnded { value in
                    if value.translation.height < -22 { setPlayer(true) }
                })
            }

            HStack(spacing: 0) {
                ForEach(RecordingTab.allCases, id: \.self) { item in
                    Button { select(item) } label: {
                        ZStack {
                            if item == tab {
                                Capsule()
                                    .fill(.ultraThinMaterial)
                                    .overlay {
                                        Capsule().fill(.linearGradient(colors: [.white.opacity(0.13), .white.opacity(0.025)],
                                                                        startPoint: .top, endPoint: .bottom))
                                    }
                                    .matchedGeometryEffect(id: "active-tab", in: tabMotion)
                            }
                            if tab == .home {
                                Image(navAsset(item, selected: item == tab))
                                    .renderingMode(.template).resizable().scaledToFit()
                                    .frame(width: 23, height: 23)
                                    .foregroundStyle(.white.opacity(item == tab ? 1 : 0.70))
                            } else {
                                Image(systemName: item.icon)
                                    .font(.system(size: 19, weight: item == tab ? .semibold : .regular))
                                    .foregroundStyle(.white.opacity(item == tab ? 1 : 0.76))
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: tab == .home ? 48 : 42)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(item.rawValue)
                    .accessibilityIdentifier("rebuild-tab-" + item.rawValue.lowercased())
                    .accessibilityAddTraits(item == tab ? .isSelected : [])
                }
            }
            .padding(tab == .home ? 7 : 6)
            .background {
                if tab == .home {
                    Capsule().fill(.ultraThinMaterial)
                    .overlay {
                        Capsule().fill(.linearGradient(colors: [.black.opacity(0.14), .black.opacity(0.42)],
                                                        startPoint: .top, endPoint: .bottom))
                    }
                    .overlay {
                        Capsule().strokeBorder(.linearGradient(colors: [.white.opacity(0.18), .white.opacity(0.04)],
                                                                 startPoint: .top, endPoint: .bottom), lineWidth: 1)
                    }
                    .shadow(color: .black.opacity(0.4), radius: 12, y: 3)
                } else {
                    Capsule().fill(.regularMaterial)
                        .overlay { Capsule().strokeBorder(.white.opacity(0.07)) }
                }
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 21)
        .padding(.bottom, 6)
    }

    private func navAsset(_ item: RecordingTab, selected: Bool) -> String {
        let suffix = selected ? "Filled" : ""
        switch item {
        case .home: return "NavHome" + suffix
        case .search: return "NavSearch" + suffix
        case .library: return "NavLibrary" + suffix
        case .profile: return "NavMochy" + suffix
        }
    }

    private func select(_ item: RecordingTab) {
        if item != .home { homeRevealStage = .content }
        withAnimation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.82)) { tab = item }
    }

    private func setPlayer(_ visible: Bool) {
        withAnimation(reduceMotion ? nil : .spring(response: 0.57, dampingFraction: 0.83)) {
            expanded = visible
        }
    }

    private func open(_ incoming: URL) {
        let value = incoming.scheme == "mochy-ios"
            ? URLComponents(url: incoming, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "url" })?.value
            : incoming.absoluteString
        guard let value, let url = URL(string: value), url.scheme == "https" else { return }
        let host = url.host?.lowercased()
        linkTask?.cancel()
        linkTask = Task {
            let candidate = host == "youtu.be" ? url.lastPathComponent :
                URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "v" })?.value
            if let candidate, ["youtu.be", "www.youtube.com", "music.youtube.com", "youtube.com"].contains(host ?? "") {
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

struct RecordingArt: View {
    @EnvironmentObject private var library: Library
    var url: URL?
    var fileName: String? = nil
    var pixels = 500
    @State private var image: UIImage?
    @State private var imageKey: String?

    private var key: String? {
        [fileName, url?.absoluteString].compactMap { $0 }.joined(separator: "|").nonEmpty
    }

    var body: some View {
        GeometryReader { bounds in
            ZStack {
                Color(white: 0.13)
                if let image, imageKey == key {
                    Image(uiImage: image)
                        .resizable().scaledToFill()
                        .frame(width: bounds.size.width, height: bounds.size.height)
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
            if let fileName, let cover = library.fileURL(fileName + ".cover") {
                result = UIImage(contentsOfFile: cover.path)
            } else if let url {
                result = await ArtworkLoader.image(for: url, pixels: pixels)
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

struct RecordingHeader: View {
    let title: String
    var openProfile: (() -> Void)? = nil

    var body: some View {
        HStack {
            Text(title)
                .font(.system(size: 31, weight: .bold)).tracking(-1.35)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            if let openProfile {
                Button(action: openProfile) {
                    Image(systemName: "person.crop.circle.fill")
                        .font(.system(size: 26)).foregroundStyle(.white.opacity(0.76))
                        .frame(width: 44, height: 42)
                }.buttonStyle(.plain).accessibilityLabel("Open profile")
            }
        }
    }
}

extension View {
    func recordingPanel(radius: CGFloat = 16) -> some View {
        background(Color(white: 0.105), in: .rect(cornerRadius: radius))
    }
}
