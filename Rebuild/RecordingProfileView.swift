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

    private var totalHours: Int {
        Int(max(0, library.data.listeningSeconds ?? 0) / 3600)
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

                    Text("PROFILE USR#\(profileCode)")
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
                    }
                    .buttonStyle(.plain)
                }
                .padding(.top, 12)

                Divider().overlay(.white.opacity(0.08))

                // Horizontal stats cards
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        statCard(
                            title: "Total listens",
                            badge: "ALL TIME",
                            primaryValue: "\(max(uniqueSongsCount, library.data.saved.count))",
                            primaryUnit: "Songs",
                            secondaryValue: "\(totalHours)",
                            secondaryUnit: totalHours == 1 ? "Hour" : "Hours"
                        )
                        statCard(
                            title: "Library",
                            badge: "SAVED",
                            primaryValue: "\(library.data.playlists.count)",
                            primaryUnit: "Playlists",
                            secondaryValue: "\(library.data.liked.count)",
                            secondaryUnit: "Liked"
                        )
                    }
                }

                // Listening to rail
                if !recentTracks.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Listening to")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.white)

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 12) {
                                ForEach(recentTracks.prefix(10)) { track in
                                    Button { player.start(track, in: recentTracks) } label: {
                                        VStack(alignment: .leading, spacing: 6) {
                                            RecordingArt(url: track.artwork, fileName: track.filename, pixels: 320, fallbackTitle: track.title)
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
                                Text("Live Sound, Equalizer, Effects & Quality")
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
                if let clean = draftName.nonEmpty { username = clean }
            }
            Button("Cancel", role: .cancel) {}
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

    @AppStorage("audiolab.livesound.enabled") private var liveSoundEnabled = true
    @AppStorage("audiolab.livesound.room") private var liveRoom = "Acoustic Room"
    @AppStorage("audiolab.livesound.intensity") private var liveIntensity = 1.0
    @AppStorage("audiolab.livesound.active") private var liveModeActive = true
    @AppStorage("audiolab.eq.enabled") private var eqEnabled = false
    @AppStorage("audiolab.fx.spatial") private var fxSpatial = true
    @AppStorage("audiolab.fx.sims") private var fxSims = true
    @AppStorage("audiolab.fx.bass") private var fxBass = true
    @AppStorage("audiolab.fx.reverb") private var fxReverb = true
    @AppStorage("audiolab.quality") private var quality = "MONOCHROME · LOSSLESS"
    @AppStorage("audiolab.transition") private var transition = "MANUAL"

    @State private var showingEQ = false
    @State private var showingFX = false

    private let rooms = ["Studio", "Acoustic Room", "Front Row"]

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
                    }
                    .buttonStyle(.plain)
                    Spacer()
                }
                .padding(.top, 4)

                // Live Sound Card
                VStack(alignment: .leading, spacing: 14) {
                    Toggle(isOn: $liveSoundEnabled) {
                        Text("Live Sound")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                    .tint(.white.opacity(0.7))

                    HStack(spacing: 8) {
                        ForEach(rooms, id: \.self) { room in
                            Button { liveRoom = room } label: {
                                Text(room)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(liveRoom == room ? .black : .white.opacity(0.85))
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 8)
                                    .background(liveRoom == room ? Color.white : Color.clear, in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    VStack(spacing: 6) {
                        HStack {
                            Text("Intensity")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(.white.opacity(0.75))
                            Spacer()
                            Text("\(Int(liveIntensity * 100))%")
                                .font(.system(size: 12, weight: .semibold).monospacedDigit())
                                .foregroundStyle(.white.opacity(0.85))
                        }
                        Slider(value: $liveIntensity, in: 0...1)
                            .tint(.white)
                    }

                    HStack(spacing: 0) {
                        Button { liveModeActive = false } label: {
                            Text("Original")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(liveModeActive ? .white.opacity(0.75) : .black)
                                .frame(maxWidth: .infinity)
                                .frame(height: 36)
                                .background(liveModeActive ? Color.clear : Color.white, in: Capsule())
                        }
                        Button { liveModeActive = true } label: {
                            Text("Live Sound")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(liveModeActive ? .black : .white.opacity(0.75))
                                .frame(maxWidth: .infinity)
                                .frame(height: 36)
                                .background(liveModeActive ? Color.white : Color.clear, in: Capsule())
                        }
                    }
                    .buttonStyle(.plain)
                    .background(.white.opacity(0.08), in: Capsule())
                }
                .padding(16)
                .recordingPanel(radius: 22)

                // Equalizer Card
                Button { showingEQ = true } label: {
                    audioLabFeatureCard(
                        dotColor: eqEnabled ? .green : .gray,
                        status: eqEnabled ? "ON" : "OFF",
                        title: "Equalizer",
                        icon: "slider.vertical.3"
                    )
                }
                .buttonStyle(.plain)

                // Audio Effect Card
                Button { showingFX = true } label: {
                    let activeCount = [fxSims, fxSpatial, fxBass, fxReverb].filter { $0 }.count
                    audioLabFeatureCard(
                        dotColor: activeCount > 0 ? .green : .gray,
                        status: activeCount > 0 ? "3D SIMS, SPATIAL and \(max(0, activeCount - 2)) more" : "OFF",
                        title: "Audio Effect",
                        icon: "fx"
                    )
                }
                .buttonStyle(.plain)

                // Audio Quality Card
                Button {
                    quality = quality == "MONOCHROME · LOSSLESS" ? "HIGH · 320 KBPS" : "MONOCHROME · LOSSLESS"
                } label: {
                    compactLabCard(title: "Audio Quality", subtitle: quality, icon: "waveform")
                }
                .buttonStyle(.plain)

                // Transition Card
                Button {
                    transition = transition == "MANUAL" ? "CROSSFADE · 4S" : "MANUAL"
                } label: {
                    compactLabCard(title: "Transition", subtitle: transition, icon: "shuffle")
                }
                .buttonStyle(.plain)
                RecordingBottomSpacer()
            }
            .padding(.horizontal, 20)
        }
        .background(Color.black.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .accessibilityIdentifier("rebuild-audiolab-screen")
        .sheet(isPresented: $showingEQ) {
            NavigationStack {
                Form {
                    Toggle("Enable Equalizer", isOn: $eqEnabled)
                    Text("10-band studio curve active when enabled.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .navigationTitle("Equalizer")
                .toolbar { Button("Done") { showingEQ = false } }
            }
            .presentationDetents([.medium])
        }
        .sheet(isPresented: $showingFX) {
            NavigationStack {
                Form {
                    Toggle("3D Sims", isOn: $fxSims)
                    Toggle("Spatial Audio", isOn: $fxSpatial)
                    Toggle("Bass Boost", isOn: $fxBass)
                    Toggle("Acoustic Reverb", isOn: $fxReverb)
                }
                .navigationTitle("Audio Effect")
                .toolbar { Button("Done") { showingFX = false } }
            }
            .presentationDetents([.medium])
        }
    }

    private func audioLabFeatureCard(dotColor: Color, status: String, title: String, icon: String) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 24) {
                HStack(spacing: 6) {
                    Circle().fill(dotColor).frame(width: 6, height: 6)
                    Text(status)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.65))
                }
                Text(title)
                    .font(.system(size: 26, weight: .bold))
                    .foregroundStyle(.white)
            }
            Spacer()
            if icon == "fx" {
                Text("FX")
                    .font(.system(size: 56, weight: .black, design: .rounded))
                    .foregroundStyle(.white.opacity(0.18))
            } else {
                Image(systemName: icon)
                    .font(.system(size: 54, weight: .thin))
                    .foregroundStyle(.white.opacity(0.22))
            }
        }
        .padding(18)
        .recordingPanel(radius: 22)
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
                Toggle("Autoplay", isOn: $player.autoplay)
                Toggle("Shuffle", isOn: $player.shuffle)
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
    }
}
