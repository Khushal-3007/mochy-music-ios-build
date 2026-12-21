import SwiftUI

struct RecordingBedsideView: View {
    @EnvironmentObject private var player: Player
    @EnvironmentObject private var library: Library

    let track: Track
    let safeArea: EdgeInsets
    let openStyles: () -> Void
    let openLyrics: () -> Void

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
        .onLongPressGesture { openStyles() }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("rebuild-bedside-page")
    }

    private var bedsideCard: some View {
        let duration = max(player.duration, track.duration ?? 0, 1)
        let current = scrub ?? player.position
        let progress = min(max(current / duration, 0), 1)
        let isLiked = library.data.liked.contains(track.id)

        return ZStack(alignment: .bottom) {
            RecordingArt(url: track.artwork, fileName: track.filename, pixels: 900, fallbackTitle: track.title)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay {
                    LinearGradient(
                        colors: [.clear, .black.opacity(0.28), .black.opacity(0.84)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                }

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
                }

                VStack(spacing: 4) {
                    GeometryReader { bar in
                        let barWidth = max(1, bar.size.width)
                        ZStack(alignment: .leading) {
                            Capsule().fill(.white.opacity(0.25)).frame(height: 4)
                            Capsule().fill(.white).frame(width: barWidth * progress, height: 4)
                        }
                        .frame(height: 16)
                        .contentShape(Rectangle())
                        .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                            scrub = min(max(value.location.x / barWidth, 0), 1) * duration
                        }.onEnded { value in
                            let fraction = min(max(value.location.x / barWidth, 0), 1)
                            scrub = nil
                            player.seek(fraction * duration)
                        })
                    }
                    .frame(height: 16)

                    HStack {
                        Text(clock(current))
                        Spacer()
                        Text(clock(duration))
                    }
                    .font(.system(size: 10, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.70))
                }

                HStack(spacing: 36) {
                    Button { player.previous() } label: {
                        Image(systemName: "backward.fill").font(.system(size: 20, weight: .semibold))
                    }
                    Button { player.toggle() } label: {
                        Image(systemName: player.wantsPlay ? "pause.fill" : "play.fill").font(.system(size: 26, weight: .bold))
                    }
                    Button { player.next() } label: {
                        Image(systemName: "forward.fill").font(.system(size: 20, weight: .semibold))
                    }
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
        .onTapGesture { openLyrics() }
    }

    private func clock(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0, seconds < Double(Int32.max) else { return "0:00" }
        let value = Int(seconds)
        return String(format: "%d:%02d", value / 60, value % 60)
    }
}
