import SwiftUI

enum RecordingPlayerStyle: String, CaseIterable, Identifiable {
    case flagship = "Flagship"
    case turntable = "Turntable"
    case fullView = "Full view"
    case ipod = "iPod"
    case bedside = "Bedside"
    case cover = "Cover"

    var id: String { rawValue }

    var isEditable: Bool {
        switch self {
        case .flagship, .cover: false
        case .turntable, .fullView, .ipod, .bedside: true
        }
    }
}

struct RecordingStyleSelector: View {
    let track: Track
    let currentLyric: String?
    let safeArea: EdgeInsets
    let currentStyle: RecordingPlayerStyle
    let onSelect: (RecordingPlayerStyle) -> Void
    let onClose: () -> Void

    @State private var focusedStyle: RecordingPlayerStyle?
    @State private var showEditNotice = false

    init(
        track: Track,
        currentLyric: String?,
        safeArea: EdgeInsets,
        currentStyle: RecordingPlayerStyle,
        onSelect: @escaping (RecordingPlayerStyle) -> Void,
        onClose: @escaping () -> Void
    ) {
        self.track = track
        self.currentLyric = currentLyric
        self.safeArea = safeArea
        self.currentStyle = currentStyle
        self.onSelect = onSelect
        self.onClose = onClose
        _focusedStyle = State(initialValue: currentStyle)
    }

    private var activeStyle: RecordingPlayerStyle {
        focusedStyle ?? currentStyle
    }

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let height = proxy.size.height
            let cardScale: CGFloat = 0.725
            let cardWidth = width * cardScale
            let cardHeight = height * cardScale
            let sideInset = max(0, (width - cardWidth) / 2)

            ZStack {
                Color.black.ignoresSafeArea()

                VStack(spacing: 0) {
                    header
                        .padding(.top, safeArea.top + 8)
                        .padding(.horizontal, 22)

                    Spacer(minLength: 10)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 14) {
                            ForEach(RecordingPlayerStyle.allCases) { item in
                                previewCard(
                                    for: item,
                                    fullWidth: width,
                                    fullHeight: height,
                                    cardWidth: cardWidth,
                                    cardHeight: cardHeight,
                                    scale: cardScale
                                )
                                .id(item)
                                .onTapGesture {
                                    withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
                                        focusedStyle = item
                                    }
                                }
                            }
                        }
                        .scrollTargetLayout()
                    }
                    .scrollTargetBehavior(.viewAligned)
                    .scrollPosition(id: $focusedStyle)
                    .contentMargins(.horizontal, sideInset, for: .scrollContent)
                    .frame(height: cardHeight)

                    pageDots
                        .padding(.top, 18)

                    actionButtons
                        .padding(.top, 18)
                        .padding(.horizontal, 30)
                        .padding(.bottom, max(16, safeArea.bottom + 8))
                }
            }
        }
        .ignoresSafeArea()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("rebuild-styles-selector")
        .alert("Style customization", isPresented: $showEditNotice) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("\(activeStyle.rawValue) customization options will follow in its dedicated screen.")
        }
    }

    private var header: some View {
        ZStack {
            HStack {
                Button(action: onClose) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 30, height: 30)
                        .background(.white.opacity(0.12), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close styles")
                Spacer()
            }

            VStack(spacing: 1) {
                Text("Styles")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(.white)
                Text(activeStyle.rawValue)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white.opacity(0.60))
                    .contentTransition(.numericText())
            }
        }
        .frame(height: 40)
    }

    private var pageDots: some View {
        HStack(spacing: 6) {
            ForEach(RecordingPlayerStyle.allCases) { item in
                Circle()
                    .fill(.white.opacity(item == activeStyle ? 1.0 : 0.32))
                    .frame(width: 5, height: 5)
            }
        }
    }

    private var actionButtons: some View {
        HStack(spacing: 8) {
            Button {
                if activeStyle.isEditable { showEditNotice = true }
            } label: {
                Text("Edit")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white.opacity(activeStyle.isEditable ? 1.0 : 0.35))
                    .frame(maxWidth: .infinity)
                    .frame(height: 40)
                    .background(.white.opacity(activeStyle.isEditable ? 0.15 : 0.06), in: Capsule())
            }
            .buttonStyle(.plain)
            .disabled(!activeStyle.isEditable)

            Button {
                onSelect(activeStyle)
            } label: {
                Text("Set")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 40)
                    .background(.white.opacity(0.15), in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("rebuild-styles-set")
        }
    }

    @ViewBuilder
    private func previewCard(
        for style: RecordingPlayerStyle,
        fullWidth: CGFloat,
        fullHeight: CGFloat,
        cardWidth: CGFloat,
        cardHeight: CGFloat,
        scale: CGFloat
    ) -> some View {
        ZStack {
            stylePreviewContent(for: style, width: fullWidth, height: fullHeight)
                .frame(width: fullWidth, height: fullHeight)
                .scaleEffect(scale)
                .allowsHitTesting(false)
        }
        .frame(width: cardWidth, height: cardHeight)
        .clipShape(.rect(cornerRadius: 28))
        .overlay {
            RoundedRectangle(cornerRadius: 28)
                .strokeBorder(.white.opacity(0.16), lineWidth: 1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(style.rawValue)
    }

    @ViewBuilder
    private func stylePreviewContent(for style: RecordingPlayerStyle, width: CGFloat, height: CGFloat) -> some View {
        switch style {
        case .flagship:
            flagshipPreview(width: width, height: height, cornerRadius: 0)
        case .turntable:
            ZStack {
                backdrop
                RecordingTurntableView(
                    track: track,
                    currentLyric: currentLyric,
                    safeArea: safeArea,
                    openOptions: {},
                    openLyrics: {},
                    openStyles: {}
                )
            }
        case .cover:
            flagshipPreview(width: width, height: height, cornerRadius: 55)
        case .fullView:
            ZStack(alignment: .bottom) {
                Color.black
                RecordingArt(url: track.artwork, fileName: track.filename, pixels: 900)
                    .frame(width: width, height: height)
                    .overlay {
                        LinearGradient(
                            colors: [.clear, .black.opacity(0.22), .black.opacity(0.75)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    }
                VStack(alignment: .leading, spacing: 14) {
                    Text(track.title)
                        .font(.system(size: 24, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(track.artist)
                        .font(.system(size: 16))
                        .foregroundStyle(.white.opacity(0.75))
                        .lineLimit(1)
                    Capsule().fill(.white.opacity(0.35)).frame(height: 4)
                    HStack(spacing: 42) {
                        Image(systemName: "backward.fill").font(.system(size: 26))
                        Image(systemName: "pause.fill").font(.system(size: 38))
                        Image(systemName: "forward.fill").font(.system(size: 26))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 8)
                }
                .padding(.horizontal, 26)
                .padding(.bottom, max(28, safeArea.bottom + 20))
            }
        case .ipod:
            ZStack {
                Color(white: 0.14)
                VStack(spacing: 26) {
                    VStack(spacing: 12) {
                        RecordingArt(url: track.artwork, fileName: track.filename, pixels: 500)
                            .frame(width: width * 0.62, height: width * 0.62)
                            .clipShape(.rect(cornerRadius: 12))
                        Text(track.title)
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text(track.artist)
                            .font(.system(size: 13))
                            .foregroundStyle(.white.opacity(0.65))
                            .lineLimit(1)
                    }
                    .padding(18)
                    .frame(width: width * 0.82)
                    .background(Color.black.opacity(0.78), in: .rect(cornerRadius: 18))

                    ZStack {
                        Circle()
                            .fill(Color(white: 0.22))
                            .frame(width: width * 0.56, height: width * 0.56)
                        Circle()
                            .fill(Color(white: 0.12))
                            .frame(width: width * 0.21, height: width * 0.21)
                    }
                }
            }
        case .bedside:
            ZStack {
                backdrop
                VStack(spacing: 18) {
                    Text("01:56")
                        .font(.system(size: 72, weight: .thin).monospacedDigit())
                        .foregroundStyle(.white)
                    RecordingArt(url: track.artwork, fileName: track.filename, pixels: 500)
                        .frame(width: width * 0.44, height: width * 0.44)
                        .clipShape(.rect(cornerRadius: 20))
                    Text(track.title)
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(track.artist)
                        .font(.system(size: 14))
                        .foregroundStyle(.white.opacity(0.68))
                        .lineLimit(1)
                }
                .padding(.horizontal, 24)
            }
        }
    }

    private var backdrop: some View {
        ZStack {
            Color.black
            RecordingArt(url: track.artwork, fileName: track.filename, pixels: 320)
                .scaleEffect(1.25)
                .blur(radius: 45)
                .saturation(1.15)
                .overlay {
                    LinearGradient(
                        colors: [.black.opacity(0.10), .black.opacity(0.26), .black.opacity(0.42)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                }
        }
    }

    private func flagshipPreview(width: CGFloat, height: CGFloat, cornerRadius: CGFloat) -> some View {
        ZStack {
            backdrop
            VStack(spacing: 0) {
                RecordingArt(url: track.artwork, fileName: track.filename, pixels: 900)
                    .frame(width: width, height: min(width * 1.30 + safeArea.top, height * 0.62))
                    .clipShape(.rect(bottomLeadingRadius: cornerRadius, bottomTrailingRadius: cornerRadius))
                    .mask {
                        LinearGradient(
                            stops: [.init(color: .black, location: 0.78), .init(color: .clear, location: 1)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    }

                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .center, spacing: 10) {
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 8) {
                                Text(track.title)
                                    .font(.system(size: 22, weight: .bold))
                                    .lineLimit(1)
                                Text("FLAC · 44.1 kHz")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(.white.opacity(0.8))
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3)
                                    .overlay {
                                        RoundedRectangle(cornerRadius: 5)
                                            .strokeBorder(.white.opacity(0.28), lineWidth: 1)
                                    }
                            }
                            Text(track.artist)
                                .font(.system(size: 14))
                                .foregroundStyle(.white.opacity(0.68))
                                .lineLimit(1)
                        }
                        Spacer()
                        HStack(spacing: 8) {
                            Circle().fill(.white.opacity(0.12)).frame(width: 34, height: 34)
                                .overlay { Image(systemName: "heart").font(.system(size: 13, weight: .semibold)) }
                            Circle().fill(.white.opacity(0.12)).frame(width: 34, height: 34)
                                .overlay { Image(systemName: "ellipsis").font(.system(size: 13, weight: .semibold)) }
                        }
                    }

                    VStack(spacing: 6) {
                        Capsule()
                            .fill(.white.opacity(0.22))
                            .frame(height: 4)
                            .overlay(alignment: .leading) {
                                Capsule().fill(.white).frame(width: (width - 48) * 0.28, height: 4)
                            }
                        HStack {
                            Text("0:57")
                            Spacer()
                            Text("3:30")
                        }
                        .font(.system(size: 11, weight: .medium).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.62))
                    }
                    .padding(.top, 8)
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 24)
                .padding(.top, 10)

                Spacer(minLength: 12)

                HStack(spacing: 46) {
                    Image(systemName: "backward.fill").font(.system(size: 28))
                    Image(systemName: "pause.fill").font(.system(size: 42))
                    Image(systemName: "forward.fill").font(.system(size: 28))
                }
                .foregroundStyle(.white)

                Spacer(minLength: 14)

                if let currentLyric, !currentLyric.isEmpty {
                    HStack {
                        Text(currentLyric)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(.white.opacity(0.88))
                            .lineLimit(1)
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(.white.opacity(0.08), in: .rect(cornerRadius: 14))
                    .padding(.horizontal, 20)
                    .padding(.bottom, max(16, safeArea.bottom + 8))
                } else {
                    Spacer().frame(height: max(28, safeArea.bottom + 14))
                }
            }
        }
    }
}
