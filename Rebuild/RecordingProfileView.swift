import SwiftUI

struct RecordingProfile: View {
    @EnvironmentObject private var player: Player
    @EnvironmentObject private var library: Library
    @AppStorage("username") private var username = ""
    @AppStorage("profile.code") private var profileCode = ""
    @State private var editingProfile = false
    @State private var draftName = ""
    let onBack: () -> Void

    private var recentTracks: [Track] {
        var seen = Set<String>()
        return library.data.history.compactMap { item in
            guard seen.insert(item.trackID).inserted else { return nil }
            return library.data.tracks[item.trackID]
        }
    }

    private var uniqueSongsCount: Int {
        Set(library.data.history.map(\.trackID)).count
    }

    private var listeningMinutes: Int {
        let seconds = library.data.listeningSeconds ?? 0
        guard seconds.isFinite, seconds >= 0, seconds < Double(Int32.max) else { return 0 }
        return Int(seconds / 60)
    }

    private var listeningTime: String {
        if listeningMinutes < 60 { return "\(listeningMinutes)m" }
        return "\(listeningMinutes / 60)h \(listeningMinutes % 60)m"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack {
                    Button(action: onBack) {
                        Image(systemName: "chevron.left")
                            .font(.headline)
                            .foregroundStyle(Color.indigo)
                            .frame(width: 44, height: 44)
                            .background(Color(uiColor: .secondarySystemBackground), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Back to previous tab")
                    .accessibilityIdentifier("musicx-profile-back")
                    Text("Profile").font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                    Spacer()
                }

                HStack(alignment: .center, spacing: 16) {
                    Image(systemName: "person.crop.circle.fill")
                        .font(.system(size: 72))
                        .foregroundStyle(Color.indigo.opacity(0.86))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(username.nonEmpty ?? "Listener")
                            .font(.title2.bold())
                        Text("Local profile")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        if !profileCode.isEmpty {
                            Text("USR#\(profileCode)")
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                        }
                        Button {
                            draftName = username
                            editingProfile = true
                        } label: {
                            Label("Edit profile", systemImage: "pencil")
                                .font(.subheadline.weight(.semibold))
                                .frame(minHeight: 44)
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(Color.indigo)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 4)

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) {
                        historyCard
                        libraryCard
                    }
                    VStack(spacing: 12) {
                        historyCard
                        libraryCard
                    }
                }

                VStack(spacing: 0) {
                    NavigationLink { RecordingAudioLabView() } label: {
                        navigationRow(title: "Audio Lab", subtitle: "Speed and audio format", icon: "waveform")
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("rebuild-open-audiolab")

                    Divider().padding(.leading, 64)

                    NavigationLink { RecordingSettingsView() } label: {
                        navigationRow(title: "Settings", subtitle: "Playback, lyrics and history", icon: "gearshape")
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("rebuild-open-settings")
                }
                .recordingPanel(radius: 20)

                if !recentTracks.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Recently played")
                            .font(.headline)
                            .accessibilityAddTraits(.isHeader)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(alignment: .top, spacing: 12) {
                                ForEach(recentTracks.prefix(10)) { track in
                                    Button { player.start(track, in: recentTracks) } label: {
                                        VStack(alignment: .leading, spacing: 5) {
                                            RecordingArt(url: track.artwork, fileName: track.filename, pixels: 320, fallbackTitle: track.title, track: track)
                                                .frame(width: 118, height: 118)
                                                .clipShape(.rect(cornerRadius: 14))
                                            Text(track.title).font(.subheadline.weight(.semibold)).lineLimit(2)
                                            Text(track.artist).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                                        }
                                        .frame(width: 118, alignment: .leading)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }

                if let recap = RecordingRecapData(library: library.data, component: .month) {
                    RecordingScratchCard(recap: recap)
                }
                RecordingBottomSpacer()
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
        }
        .foregroundStyle(.primary)
        .accessibilityIdentifier("rebuild-profile-screen")
        .onAppear {
            if profileCode.isEmpty {
                profileCode = String(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(12)).uppercased()
            }
        }
        .alert("Edit profile", isPresented: $editingProfile) {
            TextField("Display name", text: $draftName)
            Button("Save") {
                username = draftName.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your display name is stored on this device. Leave it empty to use Listener.")
        }
    }

    private var historyCard: some View {
        statCard(title: "Listening", icon: "clock", first: "\(uniqueSongsCount)", firstLabel: "Songs played",
                 second: listeningTime, secondLabel: "Listening time")
    }

    private var libraryCard: some View {
        statCard(title: "Library", icon: "square.stack", first: "\(library.data.saved.count)", firstLabel: "Saved songs",
                 second: "\(library.data.liked.count)", secondLabel: "Liked songs")
    }

    private func statCard(title: String, icon: String, first: String, firstLabel: String,
                          second: String, secondLabel: String) -> some View {
        VStack(alignment: .leading, spacing: 13) {
            Label(title, systemImage: icon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.indigo)
            stat(value: first, label: firstLabel)
            stat(value: second, label: secondLabel)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .recordingPanel(radius: 20)
    }

    private func stat(value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.title2.bold().monospacedDigit())
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityElement(children: .combine)
    }

    private func navigationRow(title: String, subtitle: String, icon: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.headline)
                .foregroundStyle(Color.indigo)
                .frame(width: 40, height: 40)
                .background(Color.indigo.opacity(0.08), in: .rect(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
        }
        .padding(12)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

struct RecordingAudioLabView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var player: Player

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    Button { dismiss() } label: {
                        Image(systemName: "chevron.left")
                            .font(.headline)
                            .foregroundStyle(Color.indigo)
                            .frame(width: 44, height: 44)
                            .background(Color(uiColor: .secondarySystemBackground), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Back to Profile")
                    Text("Audio Lab")
                        .font(.largeTitle.bold())
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                }
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Label("Playback speed", systemImage: "speedometer")
                            .font(.headline)
                        Spacer()
                        Text(player.speed.formatted() + "×")
                            .font(.title3.weight(.semibold).monospacedDigit())
                            .foregroundStyle(Color.indigo)
                            .accessibilityIdentifier("musicx-current-playback-speed")
                    }
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 5) {
                            ForEach(Player.supportedSpeeds, id: \.self) { rate in
                                speedButton(rate)
                            }
                        }
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 70))], spacing: 8) {
                            ForEach(Player.supportedSpeeds, id: \.self) { rate in
                                speedButton(rate)
                            }
                        }
                    }
                    Text("Applies to the current song and future playback. Choose 1× for normal speed.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .padding(16)
                .recordingPanel(radius: 20)

                HStack(spacing: 14) {
                    if let track = player.track {
                        RecordingArt(url: track.artwork, fileName: track.filename, pixels: 180, fallbackTitle: track.title, track: track)
                            .frame(width: 60, height: 60)
                            .clipShape(.rect(cornerRadius: 10))
                    } else {
                        Image(systemName: "waveform")
                            .font(.title2)
                            .foregroundStyle(Color.indigo)
                            .frame(width: 44, height: 44)
                    }
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Current audio format").font(.headline)
                        if let track = player.track {
                            Text(track.title).font(.subheadline).lineLimit(2)
                            Text(player.streamCodec ?? "Format unavailable").font(.subheadline).foregroundStyle(.secondary)
                        } else {
                            Text("No song selected").font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                }
                .padding(16)
                .recordingPanel(radius: 20)
                VStack(alignment: .leading, spacing: 8) {
                    Label("Audio processing", systemImage: "info.circle")
                        .font(.subheadline.weight(.semibold))
                    Text("Equalizer, room simulation, spatial effects, bass boost, reverb, quality selection and crossfade are unavailable.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 4)
                RecordingBottomSpacer()
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
        }
        .foregroundStyle(.primary)
        .toolbar(.hidden, for: .navigationBar)
        .accessibilityIdentifier("rebuild-audiolab-screen")
    }

    private func speedButton(_ rate: Float) -> some View {
        Button { player.speed = rate } label: {
            Text(rate.formatted() + "×")
                .font(.subheadline.weight(.semibold))
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 6)
                .frame(maxWidth: .infinity)
                .frame(minHeight: 44)
                .foregroundStyle(player.speed == rate ? Color.white : Color.primary)
                .background(player.speed == rate ? Color.indigo : Color(uiColor: .systemBackground), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(rate.formatted() + "× playback speed")
        .accessibilityIdentifier("musicx-speed-" + String(rate))
        .accessibilityAddTraits(player.speed == rate ? .isSelected : [])
    }
}

struct RecordingSettingsView: View {
    @EnvironmentObject private var player: Player
    @EnvironmentObject private var library: Library
    @AppStorage("recording.lyrics.romanizeAsMain") private var romanizeAsMain = true

    var body: some View {
        List {
            Section("Playback") {
                Toggle(isOn: $player.autoplay) {
                    VStack(alignment: .leading, spacing: 4) {
                        Label("Autoplay", systemImage: "infinity")
                        Text("Continue when the queue ends")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                Toggle(isOn: $player.shuffle) {
                    Label("Shuffle", systemImage: "shuffle")
                }
                Picker(selection: $player.repeatMode) {
                    Text("Off").tag(Player.RepeatMode.off)
                    Text("Queue").tag(Player.RepeatMode.all)
                    Text("One song").tag(Player.RepeatMode.one)
                } label: {
                    Label("Repeat", systemImage: "repeat")
                }
                .accessibilityIdentifier("musicx-settings-repeat")
            }
            Section("Lyrics") {
                Toggle("Romanize Hindi lyrics as main line", isOn: $romanizeAsMain)
            }
            Section("Library") {
                NavigationLink {
                    RecordingTrackList(title: "History", tracks: library.data.history.compactMap { library.data.tracks[$0.trackID] })
                } label: {
                    Label("History", systemImage: "clock")
                }
            }
            Section("About") {
                Link(destination: URL(string: "https://github.com/realidkroo/mochy-music")!) {
                    Label("Music X · Mochy source and credits", systemImage: "link")
                }
            }
            Section {
                RecordingBottomSpacer()
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }
        }
        .navigationTitle("Settings")
        .toolbar(.visible, for: .navigationBar)
    }
}
