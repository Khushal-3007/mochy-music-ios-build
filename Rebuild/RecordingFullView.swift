import SwiftUI

struct RecordingFullView: View {
    @EnvironmentObject private var player: Player
    @EnvironmentObject private var library: Library
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let track: Track
    let currentLyric: String?
    let safeArea: EdgeInsets
    let openOptions: () -> Void
    let openLyrics: () -> Void
    let openQueue: () -> Void
    let openStyles: () -> Void
    let close: () -> Void

    @State private var controlsShown = true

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
                        .contentShape(Rectangle())
                        .onTapGesture { toggleControls() }
                        .accessibilityHidden(true)

                    if !controlsShown {
                        Button("Show playback controls") { toggleControls() }
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.75))
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                            .padding(.top, 40)
                            .accessibilityIdentifier("rebuild-fullview-show-controls")
                            .transition(.opacity)
                    }

                    // Dimming scrim when controls are visible
                    Color.black.opacity(controlsShown ? 0.24 : 0.0)
                        .allowsHitTesting(false)

                    // Top bar (watermark artwork when hidden, full title + buttons when visible)
                    VStack(spacing: 0) {
                        HStack(alignment: .center, spacing: 14) {
                            RecordingArt(url: track.artwork, fileName: track.filename, pixels: 240, fallbackTitle: track.title, track: track)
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
                                .accessibilityAddTraits(.isButton)
                                .accessibilityLabel("Playback options")
                            }

                            Spacer(minLength: 16)

                            if controlsShown {
                                HStack(spacing: 10) {
                                    Button {
                                        library.change { $0.like(track) }
                                    } label: {
                                        Image(systemName: library.data.liked.contains(track.id) ? "heart.fill" : "heart")
                                            .font(.system(size: 15, weight: .semibold))
                                            .foregroundStyle(.white)
                                            .frame(width: 44, height: 44)
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel(library.data.liked.contains(track.id) ? "Unlike" : "Like")
                                    Button(action: openOptions) {
                                        Image(systemName: "ellipsis")
                                            .foregroundStyle(.white)
                                            .frame(width: 44, height: 44)
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("Playback options")
                                    Button(action: toggleControls) {
                                        Image(systemName: "eye.slash")
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundStyle(.white)
                                            .frame(width: 44, height: 44)
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("Hide playback controls")
                                    .accessibilityIdentifier("rebuild-fullview-hide-controls")
                                    Button(action: openStyles) {
                                        Image(systemName: "arrow.down.right.and.arrow.up.left")
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundStyle(.white)
                                            .frame(width: 30, height: 30)
                                            .background(.white.opacity(0.14), in: Circle())
                                            .frame(width: 44, height: 44)
                                            .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("Styles")

                                    Button(action: close) {
                                        Image(systemName: "xmark")
                                            .font(.system(size: 12, weight: .bold))
                                            .foregroundStyle(.white)
                                            .frame(width: 30, height: 30)
                                            .background(.white.opacity(0.14), in: Circle())
                                            .frame(width: 44, height: 44)
                                            .contentShape(Rectangle())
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
                                .accessibilityLabel("Previous track")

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
                                .accessibilityLabel("Next track")
                            }
                        }

                        Spacer()

                        // Bottom seek bar + lyrics chevron
                        if controlsShown {
                            VStack(spacing: 8) {
                                HStack {
                                    Button(action: openQueue) {
                                        Label("Queue", systemImage: "list.bullet")
                                            .font(.subheadline.weight(.semibold))
                                            .frame(minHeight: 44)
                                    }
                                    .buttonStyle(.plain)
                                    .foregroundStyle(.white)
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

                                RecordingSeekLine(barIdentifier: "rebuild-fullview-seek",
                                                  elapsedIdentifier: "rebuild-fullview-elapsed",
                                                  spacing: 5)
                            }
                            .padding(.leading, edgeStart)
                            .padding(.trailing, edgeEnd)
                            .padding(.bottom, 16)
                        }
                    }

                }
                .frame(width: landscapeWidth, height: landscapeHeight)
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
            RecordingArt(url: track.artwork, fileName: track.filename, pixels: 320, fallbackTitle: track.title, track: track)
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

    private func toggleControls() {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.22)) {
            controlsShown.toggle()
        }
    }
}
