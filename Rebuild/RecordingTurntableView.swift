import SwiftUI

/// Turntable player layout matching Android TurntableArt.kt, TurntableArm.kt, and TurntableControls.kt.
struct RecordingTurntableView: View {
    @EnvironmentObject private var player: Player
    @EnvironmentObject private var playbackClock: PlaybackClock
    @EnvironmentObject private var library: Library
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let track: Track
    let currentLyric: String?
    var safeArea: EdgeInsets = EdgeInsets()
    let openOptions: () -> Void
    let openLyrics: () -> Void
    let openQueue: () -> Void
    let openStyles: () -> Void
    let close: () -> Void

    @State private var dragProgress: Double?
    @State private var armHeld = false
    @State private var scrubOccurrence: UUID?
    @State private var invalidated = false
    @GestureState private var dragging = false

    private var liked: Bool { library.data.liked.contains(track.id) }
    private var progress: Double {
        guard let dur = PlaybackDuration.valid(player.duration) else { return 0 }
        return min(1, max(0, (dragProgress ?? playbackClock.position) / dur))
    }

    var body: some View {
        GeometryReader { viewport in
            let w = viewport.size.width
            ZStack(alignment: .bottom) {
                // Top: Spinning vinyl record + interactive tonearm
                ZStack(alignment: .topLeading) {
                    vinylDisc(width: w)
                        .background(Color.clear.contentShape(Rectangle()).onLongPressGesture { openStyles() })
                    tonearm(width: w)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

                HStack {
                    Button(action: openStyles) {
                        Image(systemName: "square.stack").frame(width: 44, height: 44)
                    }.accessibilityLabel("Styles")
                    Button(action: close) {
                        Image(systemName: "chevron.down").frame(width: 44, height: 44)
                    }.accessibilityLabel("Close player")
                    Spacer()
                    Button(action: openQueue) {
                        Image(systemName: "list.bullet").frame(width: 44, height: 44)
                    }.accessibilityLabel("Queue")
                }
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .buttonStyle(.plain)
                .padding(.horizontal, 20)
                .padding(.top, safeArea.top + 12)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

                // Bottom: 4 stacked pills + chevron/title row + bottom lyrics card
                VStack(spacing: 0) {
                    HStack {
                        Spacer(minLength: 0)
                        pills
                    }
                    .padding(.horizontal, 30)

                    HStack(spacing: 14) {
                        Button(action: openOptions) {
                            Image(systemName: "chevron.up")
                                .font(.system(size: 14, weight: .semibold))
                                .frame(width: 43, height: 43)
                                .background(.white.opacity(0.08), in: Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Playback options")

                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Text(track.title)
                                    .font(.system(size: 20, weight: .bold))
                                    .tracking(-0.7)
                                    .lineLimit(1)
                                    .accessibilityIdentifier("rebuild-track-title")
                                if let codec = player.streamCodec {
                                    Text(codec)
                                        .font(.system(size: 8, weight: .semibold))
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 2)
                                        .overlay { Capsule().strokeBorder(.white.opacity(0.5)) }
                                }
                            }
                            Text(track.artist)
                                .font(.system(size: 13))
                                .foregroundStyle(.white.opacity(0.71))
                                .lineLimit(1)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 30)
                    .padding(.top, 15)

                    bottomLyricsCard
                        .padding(.top, 20)
                }
                .foregroundStyle(.white)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityIdentifier("rebuild-turntable-page")
        .onChange(of: player.currentOccurrenceID) { _, _ in
            if dragging { invalidated = true }
            dragProgress = nil
            scrubOccurrence = nil
            armHeld = false
        }
        .onChange(of: dragging) { _, active in
            if !active {
                dragProgress = nil
                scrubOccurrence = nil
                armHeld = false
                invalidated = false
            }
        }
    }

    // MARK: Vinyl Disc (DiscCover.kt TURNTABLE: diameter = 1.406w, centerX = 0.162w, centerY = 0.703w, art = 0.526)

    private func vinylDisc(width w: CGFloat) -> some View {
        let diameter = w * 1.406
        let centerX = w * 0.162
        let centerY = w * 0.703
        let artSize = diameter * 0.526

        return TimelineView(.animation(paused: !player.playing || reduceMotion)) { _ in
            let angle = reduceMotion ? 0 : (playbackClock.position.truncatingRemainder(dividingBy: 1.8) / 1.8) * 360
            ZStack {
                Circle()
                    .fill(Color(red: 0.04, green: 0.04, blue: 0.045))
                    .shadow(color: .black.opacity(0.65), radius: 22, x: 8, y: 12)

                // Concentric vinyl grooves
                ForEach(0..<18, id: \.self) { ring in
                    let inset = CGFloat(10 + ring * 6)
                    Circle()
                        .strokeBorder(.white.opacity(ring % 3 == 0 ? 0.055 : 0.025), lineWidth: 0.8)
                        .padding(inset)
                }

                // Specular vinyl sheen
                Circle()
                    .fill(
                        AngularGradient(
                            colors: [.clear, .white.opacity(0.06), .clear, .clear, .white.opacity(0.05), .clear],
                            center: .center,
                            angle: .degrees(-35)
                        )
                    )

                // Center album label
                RecordingArt(url: track.artwork, fileName: track.filename, pixels: 800, fallbackTitle: track.title, track: track)
                    .frame(width: artSize, height: artSize)
                    .clipShape(Circle())
                    .overlay { Circle().strokeBorder(.black.opacity(0.45), lineWidth: 1.5) }

                // Spindle dot + lead-in cue dot
                Circle()
                    .fill(Color(white: 0.08))
                    .frame(width: 10, height: 10)
                    .overlay { Circle().strokeBorder(.white.opacity(0.2), lineWidth: 0.8) }
            }
            .frame(width: diameter, height: diameter)
            .rotationEffect(.degrees(angle))
            .position(x: centerX, y: centerY)
        }
        .allowsHitTesting(false)
    }

    // MARK: Tonearm (TurntableArm.kt & TurntableArt.kt)

    private func tonearm(width w: CGFloat) -> some View {
        let pivotX = w * 0.895
        let pivotY = w * 0.125
        let armLen = w * 0.876
        let headLen = w * 0.145
        let stylusAlong = w * 0.115
        let headBendDeg: Double = 27

        let recordX = w * 0.162
        let recordY = w * 0.703
        let recordR = (w * 1.406) / 2.0

        func tubeDegrees(fraction: Double) -> Double {
            let vx = recordX - pivotX
            let vy = recordY - pivotY
            let v = hypot(vx, vy)
            let bx = armLen + stylusAlong * cos(headBendDeg * .pi / 180)
            let by = stylusAlong * sin(headBendDeg * .pi / 180)
            let reach = hypot(bx, by)
            let stylusDeg = atan2(by, bx) * 180 / .pi
            let r = fraction * recordR
            let cosTurn = min(1, max(-1, (reach * reach + v * v - r * r) / (2 * reach * v)))
            let turn = acos(cosTurn)
            return atan2(vy, vx) * 180 / .pi - turn * 180 / .pi - stylusDeg
        }

        let startDeg = tubeDegrees(fraction: 0.94)
        let endDeg = tubeDegrees(fraction: 0.526 + 0.075)
        let currentDeg = startDeg + (endDeg - startDeg) * progress

        let baseW = w * 0.20
        let baseH = w * 0.38
        let baseCenterX = w * 0.885
        let baseTop = w * 0.02

        let artwork = ZStack(alignment: .topLeading) {
            // Arm base slab
            RoundedRectangle(cornerRadius: baseW / 2)
                .fill(LinearGradient(colors: [Color(white: 0.11), Color(white: 0.04)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay {
                    RoundedRectangle(cornerRadius: baseW / 2)
                        .strokeBorder(LinearGradient(colors: [.white.opacity(0.12), .clear], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
                }
                .shadow(color: .black.opacity(0.55), radius: 12, x: 4, y: 8)
                .frame(width: baseW, height: baseH)
                .position(x: baseCenterX, y: baseTop + baseH / 2)

            // Seeking arc & time label when dragging
            if armHeld {
                let reach = hypot(armLen + stylusAlong * cos(headBendDeg * .pi / 180), stylusAlong * sin(headBendDeg * .pi / 180))
                let arcR = reach * 1.03
                let stylusDeg = atan2(stylusAlong * sin(headBendDeg * .pi / 180), armLen + stylusAlong * cos(headBendDeg * .pi / 180)) * 180 / .pi
                Path { path in
                    path.addArc(center: CGPoint(x: pivotX, y: pivotY), radius: arcR,
                                startAngle: .degrees(startDeg + stylusDeg),
                                endAngle: .degrees(endDeg + stylusDeg), clockwise: true)
                }
                .stroke(.white.opacity(0.28), style: StrokeStyle(lineWidth: 2, lineCap: .round))

                Path { path in
                    path.addArc(center: CGPoint(x: pivotX, y: pivotY), radius: arcR,
                                startAngle: .degrees(startDeg + stylusDeg),
                                endAngle: .degrees(currentDeg + stylusDeg), clockwise: true)
                }
                .stroke(.white.opacity(0.85), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
            }

            // Tonearm assembly rotated around pivot
            Canvas { ctx, _ in
                ctx.translateBy(x: pivotX, y: pivotY)
                ctx.rotate(by: .degrees(currentDeg))

                // Pivot housing
                let capRect = CGRect(x: -w * 0.055, y: -w * 0.048, width: w * 0.11, height: w * 0.096)
                ctx.fill(Path(roundedRect: capRect, cornerRadius: w * 0.025),
                         with: .color(Color(white: 0.12)))

                // Aluminium tube
                let tubeRect = CGRect(x: 0, y: -w * 0.014, width: armLen - w * 0.03, height: w * 0.028)
                ctx.fill(Path(roundedRect: tubeRect, cornerRadius: w * 0.014),
                         with: .linearGradient(Gradient(colors: [Color(white: 0.45), Color(white: 0.85), Color(white: 0.42)]),
                                               startPoint: CGPoint(x: 0, y: -w * 0.014),
                                               endPoint: CGPoint(x: 0, y: w * 0.014)))

                // Headshell angled inward
                ctx.translateBy(x: armLen - w * 0.02, y: 0)
                ctx.rotate(by: .degrees(headBendDeg))
                let headRect = CGRect(x: -w * 0.01, y: -w * 0.032, width: headLen, height: w * 0.064)
                ctx.fill(Path(roundedRect: headRect, cornerRadius: w * 0.014),
                         with: .color(Color(white: 0.10)))

                // Stylus tip
                let stylusRect = CGRect(x: stylusAlong - w * 0.01, y: -w * 0.008, width: w * 0.032, height: w * 0.016)
                ctx.fill(Path(roundedRect: stylusRect, cornerRadius: 2), with: .color(.white.opacity(0.82)))
            }
            .shadow(color: .black.opacity(armHeld ? 0.45 : 0.65), radius: armHeld ? 14 : 7, x: 4, y: 6)
            .allowsHitTesting(false)
        }
        let hitShape = Path { path in
            path.move(to: CGPoint(x: pivotX, y: pivotY))
            let angle = currentDeg * .pi / 180
            path.addLine(to: CGPoint(x: pivotX + (armLen + headLen) * cos(angle),
                                     y: pivotY + (armLen + headLen) * sin(angle)))
        }.strokedPath(StrokeStyle(lineWidth: 44, lineCap: .round))
        let seekGesture = DragGesture(minimumDistance: 8)
                .updating($dragging) { _, state, _ in state = true }
                .onChanged { value in
                    guard !invalidated, let duration = PlaybackDuration.valid(player.duration),
                          let occurrence = player.currentOccurrenceID else { return }
                    if scrubOccurrence == nil { scrubOccurrence = occurrence }
                    guard scrubOccurrence == occurrence else { return }
                    armHeld = true
                    let dx = value.location.x - pivotX
                    let dy = value.location.y - pivotY
                    let touchDeg = atan2(dy, dx) * 180 / .pi
                    let span = endDeg - startDeg
                    let frac = span != 0 ? min(1, max(0, (touchDeg - startDeg) / span)) : 0
                    dragProgress = frac * duration
                }
                .onEnded { _ in
                    if !invalidated, let target = dragProgress, let occurrence = scrubOccurrence,
                       occurrence == player.currentOccurrenceID, PlaybackDuration.valid(player.duration) != nil { player.seek(target) }
                    dragProgress = nil
                    scrubOccurrence = nil
                    armHeld = false
                }
        return artwork.contentShape(hitShape).gesture(seekGesture)
        .accessibilityLabel("Playback position")
        .accessibilityIdentifier("rebuild-turntable-seek")
        .accessibilityValue(PlaybackDuration.valid(player.duration).map { _ in "\(Int(progress * 100)) percent" } ?? "Duration unavailable")
        .accessibilityAdjustableAction { direction in
            guard PlaybackDuration.valid(player.duration) != nil else { return }
            switch direction {
            case .increment: player.seek(playbackClock.position + 5)
            case .decrement: player.seek(playbackClock.position - 5)
            @unknown default: break
            }
        }
    }

    // MARK: 4 Stacked Pills (TurntableControls.kt: 59x42, 11pt gap, white 0.08)

    private var pills: some View {
        VStack(spacing: 11) {
            pillButton(liked ? "heart.fill" : "heart", label: liked ? "Unlike" : "Like") {
                library.change { $0.like(track) }
            }
            pillButton("backward.fill", label: "Previous track") { player.previous() }
            pillButton(player.wantsPlay ? "pause.fill" : "play.fill", label: player.wantsPlay ? "Pause" : "Play",
                       id: "rebuild-player-transport") { player.toggle() }
            pillButton("forward.fill", label: "Next track") { player.next() }
        }
    }

    private func pillButton(_ icon: String, label: String, id: String? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .bold))
                .frame(width: 59, height: 42)
                .background(.white.opacity(0.08), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .modifier(OptionalIdentifier(id: id))
    }

    // MARK: Bottom Lyrics Card

    private var bottomLyricsCard: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: 24, bottomLeadingRadius: 0,
                                           bottomTrailingRadius: 0, topTrailingRadius: 24)
        return Button(action: openLyrics) {
            HStack {
                Text(currentLyric?.nonEmpty ?? "Lyrics")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.88))
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 18)
            .padding(.top, 14)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .frame(height: 46 + max(16, safeArea.bottom), alignment: .top)
            .background(.white.opacity(0.025), in: shape)
            .overlay { shape.strokeBorder(.white.opacity(0.08), lineWidth: 1.15) }
            .padding(.horizontal, 26)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Lyrics")
    }
}

private struct OptionalIdentifier: ViewModifier {
    let id: String?
    func body(content: Content) -> some View {
        if let id { content.accessibilityIdentifier(id) } else { content }
    }
}
