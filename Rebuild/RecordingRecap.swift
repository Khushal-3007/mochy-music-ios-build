import SwiftUI

struct RecordingRecapData {
    let title: String
    let tracks: [Track]
    let counts: [String: Int]
    let seconds: Double

    init?(library: LibraryData, component: Calendar.Component, now: Date = Date()) {
        let calendar = Calendar.current
        guard let period = calendar.dateInterval(of: component, for: now) else { return nil }
        let events = library.history.filter { period.contains($0.date) && library.tracks[$0.trackID] != nil }
        guard !events.isEmpty else { return nil }
        let totals = Dictionary(grouping: events, by: \.trackID).mapValues(\.count)
        counts = totals
        tracks = totals.keys.sorted { first, second in
            let left = totals[first, default: 0]
            let right = totals[second, default: 0]
            return left == right ? first < second : left > right
        }.compactMap { library.tracks[$0] }
        seconds = events.reduce(0) { $0 + ($1.listeningSeconds ?? 0) }
        title = component == .year ? now.formatted(.dateTime.year()) : now.formatted(.dateTime.month(.wide))
    }

    var minutes: Int { Int(max(0, min(seconds / 60, Double(Int32.max)))) }
    var summary: String {
        var lines = ["My \(title) Music X recap"]
        if seconds > 0 { lines.append("\(minutes) minutes listened") }
        lines.append(contentsOf: tracks.prefix(5).map { "\($0.title) — \($0.artist)" })
        return lines.joined(separator: "\n")
    }
}

struct RecordingRecap: View {
    @AppStorage("username") private var username = ""
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var step = 0
    @State private var paused = false
    @State private var elapsed = 0.0
    let data: RecordingRecapData
    let close: () -> Void

    private let sceneSeconds = 5.0

    var body: some View {
        GeometryReader { viewport in
            ZStack {
                backdrop
                VStack(alignment: .leading, spacing: 16) {
                    progress
                    HStack {
                        Button(action: close) { Image(systemName: "xmark") }
                            .accessibilityLabel("Close recap")
                        Spacer()
                        Button { paused.toggle() } label: { Image(systemName: paused ? "play.fill" : "pause.fill") }
                            .accessibilityLabel(paused ? "Resume recap" : "Pause recap")
                    }.buttonStyle(.plain).padding(.horizontal, 25)
                    scene(width: viewport.size.width)
                        .id(step)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .transition(.opacity.combined(with: .offset(x: 24)))
                    HStack {
                        Button("Back") { move(-1) }.disabled(step == 0)
                        Spacer()
                        Button(step == 4 ? "Tap to finish" : "Next") {
                            if step == 4 { close() } else { move(1) }
                        }
                        Spacer()
                        ShareLink(item: data.summary) { Image(systemName: "square.and.arrow.up") }
                            .accessibilityLabel("Share recap")
                    }.font(.system(size: 13, weight: .semibold)).padding(.horizontal, 25).padding(.bottom, 14)
                }
            }
        }.preferredColorScheme(.dark)
            .task(id: step * 2 + (paused ? 1 : 0)) {
                guard !paused, step < 4 else { return }
                while !Task.isCancelled {
                    do { try await Task.sleep(for: .milliseconds(50)) } catch { return }
                    elapsed += 0.05
                    if elapsed >= sceneSeconds { move(1); return }
                }
            }
    }

    private var progress: some View {
        HStack(spacing: 5) {
            ForEach(0..<5) { item in
                GeometryReader { bar in
                    Capsule().fill(.white.opacity(0.25))
                        .overlay(alignment: .leading) {
                            Capsule().fill(.white.opacity(0.9))
                                .frame(width: bar.size.width * (item < step ? 1 : item > step ? 0 : min(1, elapsed / sceneSeconds)))
                        }
                }.frame(height: 2)
            }
        }.padding(.horizontal, 13).padding(.top, 8)
    }

    private var backdrop: some View {
        ZStack {
            Color(red: 0.05, green: 0.20, blue: 0.15)
            if let track = data.tracks.first, step == 2 {
                RecordingArt(url: track.artwork, fileName: track.filename, pixels: 180, fallbackTitle: track.title, track: track)
                    .blur(radius: 55).scaleEffect(1.55).opacity(0.66)
            }
            RadialGradient(colors: [.mint.opacity(0.47), .clear, .black.opacity(0.65)],
                           center: .trailing, startRadius: 16, endRadius: 570)
        }.ignoresSafeArea()
    }

    @ViewBuilder private func scene(width: CGFloat) -> some View {
        switch step {
        case 0:
            VStack(alignment: .leading, spacing: 15) {
                Text("Hey, \(username.nonEmpty ?? "Listener")")
                    .font(.system(size: 46, weight: .bold)).tracking(-2)
                Text("Here’s what you listened to.")
                    .font(.system(size: 24, weight: .semibold)).foregroundStyle(.white.opacity(0.65))
            }.frame(maxWidth: .infinity, alignment: .leading).padding(24)
        case 1:
            VStack(alignment: .leading, spacing: 12) {
                Text("This").font(.system(size: 30, weight: .semibold)).foregroundStyle(.white.opacity(0.69))
                Text(data.title).font(.system(size: 64, weight: .bold)).tracking(-3).lineLimit(1).minimumScaleFactor(0.55)
                if data.seconds > 0 {
                    Text("\(data.minutes) minutes").font(.system(size: 38, weight: .bold)).tracking(-1.7)
                } else {
                    Text("\(data.counts.values.reduce(0, +)) plays").font(.system(size: 38, weight: .bold)).tracking(-1.7)
                }
            }.frame(maxWidth: .infinity, alignment: .leading).padding(24)
        case 2:
            if let track = data.tracks.first {
                VStack(alignment: .leading, spacing: 11) {
                    RecordingArt(url: track.artwork, fileName: track.filename, pixels: 920, fallbackTitle: track.title, track: track)
                        .frame(width: width * 0.73, height: width * 0.73).clipShape(.rect(cornerRadius: 26))
                    Text(track.title).font(.system(size: 32, weight: .bold)).tracking(-1.3)
                    Text(track.artist).foregroundStyle(.white.opacity(0.65))
                    Text("\(data.counts[track.id, default: 0]) Plays")
                        .font(.system(size: 32, weight: .bold)).frame(maxWidth: .infinity, alignment: .trailing)
                }.padding(25)
            }
        case 3:
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Your top tracks").font(.system(size: 31, weight: .bold)).tracking(-1.4)
                    ForEach(Array(data.tracks.prefix(7).enumerated()), id: \.element.id) { index, track in
                        HStack(spacing: 7) {
                            Text("\(index + 1)").font(.system(size: 23, weight: .bold)).frame(width: 26)
                            RecordingTrackLabel(track: track)
                            Text("\(data.counts[track.id, default: 0])").foregroundStyle(.white.opacity(0.65))
                        }
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).padding(24)
            }
        default:
            VStack(alignment: .leading, spacing: 14) {
                Text("There you go").font(.system(size: 25, weight: .semibold)).foregroundStyle(.white.opacity(0.67))
                Label(username.nonEmpty ?? "Listener", systemImage: "person.crop.circle.fill")
                    .font(.system(size: 23, weight: .semibold))
                    .frame(maxWidth: .infinity, alignment: .leading).padding(20).recordingPanel(radius: 12)
                Text("That’s your \(data.title) recap!").font(.system(size: 34, weight: .bold)).tracking(-1.3)
            }.frame(maxWidth: .infinity, alignment: .leading).padding(24)
        }
    }

    private func move(_ delta: Int) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.32)) {
            elapsed = 0
            step = min(4, max(0, step + delta))
        }
    }
}



struct RecordingScratchCard: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("username") private var username = ""
    @State private var trail: [CGPoint] = []
    @State private var swept = Set<Int>()
    @State private var revealed = false
    @State private var board = false
    let recap: RecordingRecapData

    var body: some View {
        VStack(spacing: 14) {
            Text(revealed ? "Your recap is ready" : "Scratch to reveal")
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(revealed ? Color.green : Color.primary)
            GeometryReader { geometry in
                ZStack {
                    RoundedRectangle(cornerRadius: 16).fill(Color(white: 0.17))
                    barcode.padding(21)
                        .foregroundStyle(revealed ? Color.green : .white.opacity(0.85))
                    if !revealed {
                        Canvas { context, size in
                            let bounds = CGRect(origin: .zero, size: size)
                            context.fill(Path(roundedRect: bounds, cornerRadius: 13),
                                         with: .linearGradient(Gradient(colors: [.gray, .white, .gray]),
                                                               startPoint: .zero, endPoint: CGPoint(x: size.width, y: size.height)))
                            context.blendMode = .destinationOut
                            for center in trail {
                                let rect = CGRect(x: center.x - 14, y: center.y - 14, width: 28, height: 28)
                                context.fill(Path(ellipseIn: rect), with: .color(.black))
                            }
                        }
                        .padding(19)
                        .contentShape(Rectangle())
                        .gesture(DragGesture(minimumDistance: 0).onChanged { gesture in
                            scratch(gesture.location, size: geometry.size)
                        })
                    }
                }
            }.frame(height: 138)
            if revealed {
                Button("Open recap") { board = true }.buttonStyle(.borderedProminent)
            } else {
                Button("Reveal recap") { reveal() }.buttonStyle(.borderedProminent)
            }
        }
        .padding(20)
        .recordingPanel()
        .accessibilityAction(named: Text("Reveal recap card")) { reveal() }
        .fullScreenCover(isPresented: $board) {
            RecordingRecap(data: recap) { board = false }
                .environment(\.colorScheme, .dark)
        }
    }

    private var barcode: some View {
        let bytes = Array((username.nonEmpty ?? "Music X").utf8)
        return HStack(spacing: 2) {
            ForEach(0..<55) { index in
                Rectangle().frame(width: (Int(bytes[index % bytes.count]) + index) % 4 == 0 ? 3 : 1)
            }
        }.frame(height: 57).accessibilityHidden(true)
    }

    private func scratch(_ point: CGPoint, size: CGSize) {
        guard !revealed, size.width > 0, size.height > 0 else { return }
        if let last = trail.last, hypot(last.x - point.x, last.y - point.y) < 3 { return }
        let column = min(19, max(0, Int((point.x / size.width * 20).rounded(.down))))
        let row = min(6, max(0, Int((point.y / size.height * 7).rounded(.down))))
        for y in max(0, row - 1)...max(0, min(6, row + 1)) {
            for x in max(0, column - 1)...max(0, min(19, column + 1)) {
                swept.insert(y * 20 + x)
            }
        }
        if trail.count < 1200 { trail.append(point) }
        if swept.count >= 77 { reveal() }
    }

    private func reveal() {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.48)) { revealed = true }
    }
}
