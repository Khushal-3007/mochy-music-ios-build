import SwiftUI

struct RecordingBedsideView: View {
    @EnvironmentObject private var player: Player
    @EnvironmentObject private var library: Library

    let track: Track
    let safeArea: EdgeInsets
    let openStyles: () -> Void
    let openOptions: () -> Void
    let openLyrics: () -> Void
    let openQueue: () -> Void

    let close: () -> Void

    var body: some View {
        GeometryReader { proxy in
            let portraitWidth = proxy.size.width
            let portraitHeight = proxy.size.height
            let landscapeWidth = portraitHeight
            let landscapeHeight = portraitWidth
            let edgeStart = max(24, safeArea.top + 12)
            let edgeEnd = max(24, safeArea.bottom + 12)

            ZStack {
                Color.black.onLongPressGesture { openStyles() }

                HStack(spacing: 24) {
                    // Left half: Giant stacked digital clock + day/date
                    TimelineView(.periodic(from: .now, by: 15)) { context in
                        let components = Calendar.current.dateComponents([.hour, .minute], from: context.date)
                        let hour = String(format: "%02d", components.hour ?? 2)
                        let minute = String(format: "%02d", components.minute ?? 44)
                        let dayLabel = context.date.formatted(.dateTime.weekday(.abbreviated).day()).lowercased()

                        VStack(spacing: 0) {
                            HStack {
                                Spacer()
                                Text(dayLabel)
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(.white.opacity(0.65))
                            }
                            .padding(.trailing, 18)

                            Text(hour)
                                .font(.system(size: 92, weight: .bold, design: .rounded).monospacedDigit())
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            Text(minute)
                                .font(.system(size: 92, weight: .bold, design: .rounded).monospacedDigit())
                                .foregroundStyle(.white)
                                .lineLimit(1)
                        }
                        .frame(maxWidth: landscapeWidth * 0.42)
                        .onLongPressGesture { openStyles() }
                    }

                    // Right half: Ambient artwork card with controls
                    bedsideCard
                        .frame(maxWidth: .infinity, maxHeight: landscapeHeight - 44)
                }
                .padding(.leading, edgeStart)
                .padding(.trailing, edgeEnd)
                .padding(.vertical, 22)
                .frame(width: landscapeWidth, height: landscapeHeight)
                .rotationEffect(.degrees(90))
                .frame(width: portraitWidth, height: portraitHeight)
            }
        }
        .ignoresSafeArea()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("rebuild-bedside-page")
    }

    private var bedsideCard: some View {
        let isLiked = library.data.liked.contains(track.id)

        return ZStack(alignment: .bottom) {
            RecordingArt(url: track.artwork, fileName: track.filename, pixels: 900, fallbackTitle: track.title, track: track)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay {
                    LinearGradient(
                        colors: [.clear, .black.opacity(0.28), .black.opacity(0.84)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                }

            HStack(spacing: 6) {
                topButton("square.stack", label: "Styles", action: openStyles)
                topButton("text.alignleft", label: "Lyrics", action: openLyrics)
                topButton("list.bullet", label: "Queue", action: openQueue)
                topButton("ellipsis", label: "Playback options", action: openOptions)
                topButton("xmark", label: "Close player", action: close)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            .padding(10)

            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .center, spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(track.title)
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text(track.artist)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.white.opacity(0.72))
                            .lineLimit(1)
                    }
                    Spacer()
                    Button { library.change { $0.like(track) } } label: {
                        Image(systemName: isLiked ? "heart.fill" : "heart")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(isLiked ? .pink : .white)
                            .frame(width: 34, height: 34)
                            .background(.white.opacity(0.14), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(isLiked ? "Unlike" : "Like")
                }

                RecordingSeekLine(barIdentifier: "rebuild-bedside-seek",
                                  elapsedIdentifier: "rebuild-bedside-elapsed",
                                  spacing: 4)

                HStack(spacing: 36) {
                    Button { player.previous() } label: {
                        Image(systemName: "backward.fill").font(.system(size: 20, weight: .semibold)).frame(width: 44, height: 44)
                    }.accessibilityLabel("Previous track").accessibilityIdentifier("rebuild-bedside-previous")
                    Button { player.toggle() } label: {
                        Image(systemName: player.wantsPlay ? "pause.fill" : "play.fill").font(.system(size: 26, weight: .bold)).frame(width: 44, height: 44)
                    }.accessibilityLabel(player.wantsPlay ? "Pause" : "Play")
                    Button { player.next() } label: {
                        Image(systemName: "forward.fill").font(.system(size: 20, weight: .semibold)).frame(width: 44, height: 44)
                    }.accessibilityLabel("Next track")
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .buttonStyle(.plain)
            }
            .padding(18)
        }
        .clipShape(.rect(cornerRadius: 24))
        .overlay {
            RoundedRectangle(cornerRadius: 24)
                .strokeBorder(.white.opacity(0.14), lineWidth: 1)
        }
    }

    private func topButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(.black.opacity(0.40), in: Circle())
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
