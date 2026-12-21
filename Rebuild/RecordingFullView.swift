import SwiftUI

struct RecordingFullView: View {
    @EnvironmentObject private var player: Player
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let track: Track
    let currentLyric: String?
    let safeArea: EdgeInsets
    let openOptions: () -> Void
    let openLyrics: () -> Void
    let openStyles: () -> Void
    let close: () -> Void

    @State private var controlsShown = true
    @State private var scrub: Double?

    var body: some View {
        GeometryReader { proxy in
            let portraitWidth = proxy.size.width
            let portraitHeight = proxy.size.height
            let landscapeWidth = portraitHeight
            let landscapeHeight = portraitWidth
            let edgeStart = max(24, safeArea.top + 12)
            let edgeEnd = max(24, safeArea.bottom + 12)

            ZStack {
                Color.black

                ZStack {
                    backdrop(width: landscapeWidth, height: landscapeHeight)

                    if !controlsShown {
                        Text("No video for this song. The lyrics still play here.")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.75))
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                            .padding(.top, 40)
                            .transition(.opacity)
                    }

                    // Dimming scrim when controls are visible
                    Color.black.opacity(controlsShown ? 0.24 : 0.0)
                        .allowsHitTesting(false)

                    // Top bar (watermark artwork when hidden, full title + buttons when visible)
                    VStack(spacing: 0) {
                        HStack(alignment: .center, spacing: 14) {
                            RecordingArt(url: track.artwork, fileName: track.filename, pixels: 240, fallbackTitle: track.title)
                                .frame(width: 48, height: 48)
                                .clipShape(.rect(cornerRadius: 12))
                                .scaleEffect(controlsShown ? 1.0 : (28.0 / 48.0), anchor: .topLeading)
                                .opacity(controlsShown ? 1.0 : 0.60)

                            if controlsShown {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(track.title)
                                        .font(.system(size: 18, weight: .bold))
                                        .foregroundStyle(.white)
                                        .lineLimit(1)
                                    Text(track.artist)
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(.white.opacity(0.72))
                                        .lineLimit(1)
                                }
                                .onTapGesture { openOptions() }
                            }

                            Spacer(minLength: 16)

                            if controlsShown {
                                HStack(spacing: 10) {
                                    Button(action: openStyles) {
                                        Image(systemName: "arrow.down.right.and.arrow.up.left")
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundStyle(.white)
                                            .frame(width: 30, height: 30)
                                            .background(.white.opacity(0.14), in: Circle())
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("Styles")

                                    Button(action: close) {
                                        Image(systemName: "xmark")
                                            .font(.system(size: 12, weight: .bold))
                                            .foregroundStyle(.white)
                                            .frame(width: 30, height: 30)
                                            .background(.white.opacity(0.14), in: Circle())
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("Close player")
                                }
                            }
                        }
                        .padding(.top, 26)
                        .padding(.leading, edgeStart)
                        .padding(.trailing, edgeEnd)

                        Spacer()

                        // Center transport
                        if controlsShown {
                            HStack(spacing: 52) {
                                Button { player.previous() } label: {
                                    Image(systemName: "backward.fill")
                                        .font(.system(size: 26, weight: .semibold))
                                        .foregroundStyle(.white)
                                        .frame(width: 44, height: 44)
                                }
                                .buttonStyle(.plain)

                                Button { player.toggle() } label: {
                                    Image(systemName: player.wantsPlay ? "pause.fill" : "play.fill")
                                        .font(.system(size: 26, weight: .bold))
                                        .foregroundStyle(.white)
                                        .frame(width: 64, height: 64)
                                        .background(.white.opacity(0.16), in: Circle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(player.wantsPlay ? "Pause" : "Play")

                                Button { player.next() } label: {
                                    Image(systemName: "forward.fill")
                                        .font(.system(size: 26, weight: .semibold))
                                        .foregroundStyle(.white)
                                        .frame(width: 44, height: 44)
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        Spacer()

                        // Bottom seek bar + lyrics chevron
                        if controlsShown {
                            VStack(spacing: 8) {
                                HStack {
                                    Spacer()
                                    Button(action: openLyrics) {
                                        Image(systemName: "chevron.up")
                                            .font(.system(size: 12, weight: .bold))
                                            .foregroundStyle(.white)
                                            .frame(width: 30, height: 30)
                                            .background(.white.opacity(0.14), in: Circle())
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("Lyrics")
                                }

                                let duration = max(player.duration, track.duration ?? 0, 1)
                                let current = scrub ?? player.position
                                let progress = min(max(current / duration, 0), 1)

                                VStack(spacing: 5) {
                                    GeometryReader { bar in
                                        let barWidth = max(1, bar.size.width)
                                        ZStack(alignment: .leading) {
                                            Capsule()
                                                .fill(.white.opacity(0.28))
                                                .frame(height: 5)
                                            Capsule()
                                                .fill(.white)
                                                .frame(width: barWidth * progress, height: 5)
                                            Circle()
                                                .fill(.white)
                                                .frame(width: 10, height: 10)
                                                .offset(x: max(0, min(barWidth - 10, barWidth * progress - 5)))
                                        }
                                        .frame(height: 22)
                                        .contentShape(Rectangle())
                                        .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                                            let fraction = min(max(value.location.x / barWidth, 0), 1)
                                            scrub = fraction * duration
                                        }.onEnded { value in
                                            let fraction = min(max(value.location.x / barWidth, 0), 1)
                                            scrub = nil
                                            player.seek(fraction * duration)
                                        })
                                    }
                                    .frame(height: 22)

                                    HStack {
                                        Text(clock(current))
                                        Spacer()
                                        Text(clock(duration))
                                    }
                                    .font(.system(size: 11, weight: .semibold).monospacedDigit())
                                    .foregroundStyle(.white.opacity(0.82))
                                }
                            }
                            .padding(.leading, edgeStart)
                            .padding(.trailing, edgeEnd)
                            .padding(.bottom, 16)
                        }
                    }

                    // Left-edge volume indicator (matches Android Full View)
                    if controlsShown {
                        Capsule()
                            .fill(.white.opacity(0.45))
                            .frame(width: 4, height: 100)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                            .padding(.leading, edgeStart - 8)
                            .allowsHitTesting(false)
                    }

                    // Top-left 3 status dots when controls are hidden
                    if !controlsShown {
                        HStack(spacing: 6) {
                            Circle().fill(.white).frame(width: 6, height: 6)
                            Circle().fill(.white.opacity(0.35)).frame(width: 6, height: 6)
                            Circle().fill(.white.opacity(0.35)).frame(width: 6, height: 6)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                        .padding(.leading, edgeStart)
                        .padding(.bottom, 22)
                        .allowsHitTesting(false)
                    }
                }
                .frame(width: landscapeWidth, height: landscapeHeight)
                .contentShape(Rectangle())
                .onTapGesture {
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.22)) {
                        controlsShown.toggle()
                    }
                }
                .rotationEffect(.degrees(90))
                .frame(width: portraitWidth, height: portraitHeight)
            }
        }
        .ignoresSafeArea()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("rebuild-fullview-page")
    }

    private func backdrop(width: CGFloat, height: CGFloat) -> some View {
        ZStack {
            Color.black
            RecordingArt(url: track.artwork, fileName: track.filename, pixels: 320, fallbackTitle: track.title)
                .frame(width: width, height: height)
                .scaleEffect(1.25)
                .blur(radius: 45)
                .saturation(1.15)
                .overlay {
                    LinearGradient(
                        colors: [.black.opacity(0.14), .black.opacity(0.28), .black.opacity(0.44)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                }
        }
        .clipped()
    }

    private func clock(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0, seconds < Double(Int32.max) else { return "0:00" }
        let value = Int(seconds)
        return String(format: "%d:%02d", value / 60, value % 60)
    }
}
