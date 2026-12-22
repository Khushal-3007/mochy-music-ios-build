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
        return library.data.history.compactMap { item -> Track? in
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
        if listeningMinutes < 60 { return "\(listeningMinutes)" }
        return "\(listeningMinutes / 60)h \(listeningMinutes % 60)m"
    }

    private var listeningUnit: String {
        if listeningMinutes >= 60 { return "total" }
        return listeningMinutes == 1 ? "minute total" : "min total"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    Button(action: onBack) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 20, weight: .semibold))
                            .frame(width: 44, height: 44)
                            .background(.white.opacity(0.10), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Back to previous tab")
                    .accessibilityIdentifier("musicx-profile-back")
                    Spacer()
                    Text("Profile").font(.headline).accessibilityAddTraits(.isHeader)
                    Spacer()
                    Color.clear.frame(width: 44, height: 44).accessibilityHidden(true)
                }

                // Avatar + Display name + Profile ID + Edit profile pill
                VStack(alignment: .leading, spacing: 10) {
                    Image(systemName: "person.crop.circle.fill")
                        .resizable()
                        .scaledToFill()
                        .frame(width: 76, height: 76)
                        .foregroundStyle(.white.opacity(0.85))
                        .background(Color(white: 0.14), in: Circle())

                    Text(username.nonEmpty ?? "Listener")
                        .font(.system(size: 30, weight: .bold))
                        .tracking(-0.9)
                        .foregroundStyle(.white)

                    Text("LOCAL PROFILE USR#\(profileCode)")
                        .font(.system(size: 10, weight: .medium).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.55))

                    Button {
                        draftName = username
                        editingProfile = true
                    } label: {
                        Text("Edit profile")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .background(.white.opacity(0.12), in: Capsule())
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.top, 12)

                Divider().overlay(.white.opacity(0.08))

                // Horizontal stats cards
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        statCard(
                            title: "Listening history",
                            badge: "RECORDED",
                            primaryValue: "\(uniqueSongsCount)",
                            primaryUnit: uniqueSongsCount == 1 ? "song" : "songs",
                            secondaryValue: listeningTime,
                            secondaryUnit: listeningUnit
                        )
                        statCard(
                            title: "Library",
                            badge: "SAVED",
                            primaryValue: "\(library.data.saved.count)",
                            primaryUnit: "Saved",
                            secondaryValue: "\(library.data.liked.count)",
                            secondaryUnit: "Liked"
                        )
                    }
                }

                // Listening to rail
                if !recentTracks.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Recently played")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.white)

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 12) {
                                ForEach(recentTracks.prefix(10)) { track in
                                    Button { player.start(track, in: recentTracks) } label: {
                                        VStack(alignment: .leading, spacing: 6) {
                                            RecordingArt(url: track.artwork, fileName: track.filename, pixels: 320, fallbackTitle: track.title, track: track)
                                                .frame(width: 118, height: 118)
                                                .clipShape(.rect(cornerRadius: 14))
                                            Text(track.title)
                                                .font(.system(size: 13, weight: .semibold))
                                                .foregroundStyle(.white)
                                                .lineLimit(1)
                                            Text(track.artist)
                                                .font(.system(size: 11))
                                                .foregroundStyle(.white.opacity(0.60))
                                                .lineLimit(1)
                                        }
                                        .frame(width: 118, alignment: .leading)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }

                // Monthly Scratch Card / Recap
                if let recap = RecordingRecapData(library: library.data, component: .month) {
                    RecordingScratchCard(recap: recap)
                }

                // Audio Lab & Settings Navigation
                VStack(spacing: 10) {
                    NavigationLink { RecordingAudioLabView() } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Audio Lab")
                                    .font(.system(size: 18, weight: .bold))
                                Text("Playback speed and current audio format")
                                    .font(.system(size: 12))
                                    .foregroundStyle(.white.opacity(0.62))
                            }
                            Spacer()
                            Image(systemName: "waveform.path.ecg")
                                .font(.system(size: 20, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.75))
                        }
                        .padding(16)
                        .recordingPanel(radius: 18)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("rebuild-open-audiolab")

                    NavigationLink { RecordingSettingsView() } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Settings")
                                    .font(.system(size: 18, weight: .bold))
                                Text("Playback, History, Lyrics & About")
                                    .font(.system(size: 12))
                                    .foregroundStyle(.white.opacity(0.62))
                            }
                            Spacer()
                            Image(systemName: "gearshape.fill")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.75))
                        }
                        .padding(16)
                        .recordingPanel(radius: 18)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("rebuild-open-settings")
                }
                RecordingBottomSpacer()
            }
            .padding(.horizontal, 23)
            .padding(.top, 5)
        }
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

    private func statCard(
        title: String,
        badge: String,
        primaryValue: String,
        primaryUnit: String,
        secondaryValue: String,
        secondaryUnit: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text(title)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.white)
                Text(badge)
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.55))
            }
            HStack(alignment: .firstTextBaseline, spacing: 14) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(primaryValue)
                        .font(.system(size: 32, weight: .bold).monospacedDigit())
                        .foregroundStyle(.white)
                    Text(primaryUnit)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.60))
                }
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(secondaryValue)
                        .font(.system(size: 32, weight: .bold).monospacedDigit())
                        .foregroundStyle(.white)
                    Text(secondaryUnit)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.60))
                }
            }
        }
        .padding(16)
        .frame(minWidth: 256, alignment: .leading)
        .recordingPanel(radius: 18)
    }
}

struct RecordingAudioLabView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var player: Player

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Button { dismiss() } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 32, height: 32)
                            .background(.white.opacity(0.14), in: Circle())
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Back to Profile")
                    Spacer()
                    Text("Audio Lab")
                        .font(.headline)
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    Color.clear.frame(width: 44, height: 44)
                        .accessibilityHidden(true)
                }
                .padding(.top, 4)

                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("Playback speed")
                            .font(.system(size: 17, weight: .bold))
                        Spacer()
                        Text(player.speed.formatted() + "×")
                            .font(.system(size: 17, weight: .semibold).monospacedDigit())
                            .accessibilityIdentifier("musicx-current-playback-speed")
                    }
                    HStack(spacing: 4) {
                        ForEach(Player.supportedSpeeds, id: \.self) { rate in
                            Button { player.speed = rate } label: {
                                Text(rate.formatted() + "×")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(player.speed == rate ? .black : .white)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 44)
                                    .background(player.speed == rate ? Color.white : Color.white.opacity(0.10), in: Capsule())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(rate.formatted() + "× playback speed")
                            .accessibilityIdentifier("musicx-speed-" + String(rate))
                            .accessibilityAddTraits(player.speed == rate ? .isSelected : [])
                        }
                    }
                    Text("Select 1× for normal playback. The selected rate applies to the current song and future playback.")
                        .font(.footnote)
                        .foregroundStyle(.white.opacity(0.66))
                }
                .padding(16)
                .recordingPanel(radius: 22)

                compactLabCard(title: "Current audio format",
                               subtitle: player.track == nil ? "No song selected" : (player.streamCodec ?? "Format unavailable"),
                               icon: "waveform")

                VStack(alignment: .leading, spacing: 12) {
                    Label("Audio processing", systemImage: "slider.vertical.3")
                        .font(.system(size: 17, weight: .bold))
                    Text("Equalizer, room simulation, spatial effects, bass boost, reverb, quality selection and crossfade are unavailable in this version.")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.72))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(18)
                .recordingPanel(radius: 22)
                RecordingBottomSpacer()
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 20)
        }
        .background(Color.black.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .accessibilityIdentifier("rebuild-audiolab-screen")
    }

    private func compactLabCard(title: String, subtitle: String, icon: String) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(.white)
                Text(subtitle)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.55))
            }
            Spacer()
            Image(systemName: icon)
                .font(.system(size: 26, weight: .light))
                .foregroundStyle(.white.opacity(0.30))
        }
        .padding(18)
        .recordingPanel(radius: 20)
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
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Autoplay")
                        Text("Continue when the queue ends")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                Toggle("Shuffle", isOn: $player.shuffle)
                Picker("Repeat", selection: $player.repeatMode) {
                    Text("Off").tag(Player.RepeatMode.off)
                    Text("Queue").tag(Player.RepeatMode.all)
                    Text("One song").tag(Player.RepeatMode.one)
                }
                .accessibilityIdentifier("musicx-settings-repeat")
            }
            Section("Lyrics") {
                Toggle("Romanize Hindi lyrics as main line", isOn: $romanizeAsMain)
            }
            Section("Library") {
                NavigationLink("History") {
                    RecordingTrackList(title: "History", tracks: library.data.history.compactMap { library.data.tracks[$0.trackID] })
                }
            }
            Section("About") {
                Link("Music X · Mochy source and credits", destination: URL(string: "https://github.com/realidkroo/mochy-music")!)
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
