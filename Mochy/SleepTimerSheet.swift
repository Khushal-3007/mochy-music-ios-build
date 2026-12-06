import SwiftUI

// Controls, presets and sheet detents from ui/player/menu/SleepTimerSheet.kt.
struct SleepTimerSheet: View {
    private enum TimeField: String, Hashable {
        case hours = "Hours"
        case minutes = "Minutes"
        case seconds = "Seconds"
    }

    @EnvironmentObject private var player: Player
    @Environment(\.dismiss) private var dismiss
    @Environment(\.mochyMotion) private var motion
    @State private var idleMinutes = 30
    @State private var hours = ""
    @State private var minutes = "30"
    @State private var seconds = "00"
    @FocusState private var editingTime: TimeField?
    private let presets = [1, 5, 10, 15, 25, 30, 45, 60]
    private let surface = Color(hex: 0x1C1C1E)

    private var timer: SleepTimerState { player.sleepTimer }
    private var customSeconds: Int {
        (Int(hours) ?? 0) * 3600 + (Int(minutes) ?? 0) * 60 + (Int(seconds) ?? 0)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Sleep timer")
                    .font(MochyUI.font(15, .semibold)).accessibilityAddTraits(.isHeader)
                if timer.deadline != nil {
                    TimelineView(.animation(minimumInterval: motion.enabled ? 1.0 / 20 : 1)) { context in
                        countdown(at: context.date)
                    }
                } else {
                    countdown(at: .now)
                }
                controls.padding(.vertical, 4)
                quickSet
                customTime
                Toggle("End after this song", isOn: Binding(
                    get: { timer.phase == .endOfSong },
                    set: { player.setSleepAtSongEnd($0) }
                ))
                .font(MochyUI.font(14, .semibold)).tint(.gray).padding(16)
                .background(surface, in: RoundedRectangle(cornerRadius: 18))
                .accessibilityIdentifier("sleep-timer-end-of-song")
                Button("CANCEL TIMER") {
                    player.clearSleepTimer()
                    dismiss()
                }
                .buttonStyle(.plain)
                .font(MochyUI.font(13, .semibold))
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(surface, in: Capsule())
                .opacity(timer.phase == .idle ? 0.45 : 1)
                .disabled(timer.phase == .idle)
            }
            .padding(.horizontal, 24).padding(.top, 26).padding(.bottom, 28)
        }
        .foregroundStyle(.white)
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .presentationDetents([.fraction(0.72), .fraction(0.94)])
        .presentationDragIndicator(.visible)
        .presentationBackground(Color(hex: 0x111112))
    }

    private func countdown(at now: Date) -> some View {
        let remain = timer.isCounting ? timer.remaining(at: now) : Double(idleMinutes * 60)
        let total = timer.isCounting ? timer.duration : Double(idleMinutes * 60)
        let clock = clockText(Int(remain.rounded(.up)), showHours: total >= 3600)
        let pulse = (timer.deadline != nil && motion.enabled) ?
            0.625 + 0.375 * cos(now.timeIntervalSinceReferenceDate * 2 * Double.pi * motion.rate) : 0.4
        return VStack(spacing: 12) {
            HStack(spacing: 4) {
                ForEach(Array(clock.split(separator: ":").enumerated()), id: \.offset) { index, part in
                    if index > 0 { Text(":").opacity(pulse) }
                    Text(part)
                }
            }
            .font(.system(size: 50, weight: .light).monospacedDigit())
            .lineLimit(1).minimumScaleFactor(0.5)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(clock)
            .accessibilityIdentifier("sleep-timer-countdown")
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.12))
                    Capsule().fill(.white)
                        .frame(width: geometry.size.width * min(1, max(0, remain / max(1, total))))
                }
            }.frame(height: 6)
                .accessibilityHidden(true)
            Text(status).font(MochyUI.font(12, .medium)).foregroundStyle(.white.opacity(0.64))
                .accessibilityIdentifier("sleep-timer-status")
        }
        .frame(maxWidth: .infinity).padding(.horizontal, 16).padding(.vertical, 24)
        .background(surface, in: RoundedRectangle(cornerRadius: 24))
    }

    private var status: String {
        switch timer.phase {
        case .idle: return "Ready"
        case .running: return "Running"
        case .paused: return "Paused"
        case .endOfSong: return "Stops when this song ends"
        }
    }

    private var primaryAction: String {
        switch timer.phase {
        case .running: return "Pause"
        case .paused: return "Resume"
        case .idle, .endOfSong: return "Start"
        }
    }

    private var controls: some View {
        HStack(spacing: 10) {
            nudge("−1 min", by: -1)
            Button {
                if timer.isCounting { player.toggleSleepTimerPause() }
                else { player.setSleepTimer(seconds: Double(idleMinutes * 60)) }
            } label: {
                Text(primaryAction).font(MochyUI.font(15, .bold))
                    .foregroundStyle(.black).padding(.horizontal, 30).frame(height: 56)
                    .background(.white, in: Capsule())
            }
            .buttonStyle(.plain).accessibilityIdentifier("sleep-timer-primary")
            nudge("+1 min", by: 1)
        }.frame(maxWidth: .infinity)
    }

    private func nudge(_ title: String, by minutes: Int) -> some View {
        Button {
            if timer.isCounting { player.adjustSleepTimer(seconds: Double(minutes * 60)) }
            else { idleMinutes = max(1, idleMinutes + minutes) }
        } label: {
            Text(title).font(MochyUI.font(13, .medium)).padding(.horizontal, 16)
                .frame(height: 48)
                .background { Capsule().strokeBorder(.white.opacity(0.34)) }
        }.buttonStyle(.plain)
    }

    private var quickSet: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("Quick set").font(MochyUI.font(12, .semibold)).foregroundStyle(.white.opacity(0.64))
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                ForEach(presets, id: \.self) { value in
                    let selected = timer.phase != .endOfSong && (timer.isCounting ? Int(timer.duration / 60) : idleMinutes) == value
                    Button {
                        idleMinutes = value
                        player.setSleepTimer(seconds: Double(value * 60))
                    } label: {
                        Text(value == 60 ? "1 hour" : "\(value) min")
                            .font(MochyUI.font(12, selected ? .bold : .regular))
                            .foregroundStyle(selected ? .black : .white)
                            .frame(maxWidth: .infinity).frame(height: 38)
                            .background(selected ? Color.white : surface, in: RoundedRectangle(cornerRadius: 10))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .accessibilityIdentifier("sleep-timer-preset-\(value)")
                }
            }
        }
    }

    private var customTime: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Custom time").font(MochyUI.font(15, .semibold))
                Text("Type your own hours, minutes and seconds")
                    .font(MochyUI.font(11)).foregroundStyle(.white.opacity(0.64))
            }
            HStack(spacing: 8) {
                timeField(.hours, value: $hours, limit: 99)
                Text(":").foregroundStyle(.secondary)
                timeField(.minutes, value: $minutes, limit: 59)
                Text(":").foregroundStyle(.secondary)
                timeField(.seconds, value: $seconds, limit: 59)
            }
            Button {
                editingTime = nil
                player.setSleepTimer(seconds: Double(customSeconds))
            } label: {
                Text(customSeconds > 0 ? "Set \(clockText(customSeconds))" : "Enter a time")
                    .font(MochyUI.font(13, .bold)).foregroundStyle(customSeconds > 0 ? .black : .gray)
                    .frame(maxWidth: .infinity).frame(height: 46)
                    .background(customSeconds > 0 ? Color.white : Color(hex: 0x26262B), in: Capsule())
            }.buttonStyle(.plain).disabled(customSeconds == 0)
        }
        .padding(18).background(surface, in: RoundedRectangle(cornerRadius: 22))
    }

    private func timeField(_ field: TimeField, value: Binding<String>, limit: Int) -> some View {
        VStack(spacing: 5) {
            TextField("00", text: value)
                .font(.system(size: 23, weight: .medium).monospacedDigit())
                .keyboardType(.numberPad).multilineTextAlignment(.center)
                .focused($editingTime, equals: field)
                .frame(height: 46)
                .background(.black.opacity(0.26), in: RoundedRectangle(cornerRadius: 8))
                .accessibilityLabel(field.rawValue)
                .onChange(of: value.wrappedValue) { _, new in
                    let digits = new.compactMap(\.wholeNumberValue).prefix(2).map(String.init).joined()
                    value.wrappedValue = (Int(digits) ?? 0) > limit ? String(limit) : digits
                }
            Text(field.rawValue).font(MochyUI.font(11)).foregroundStyle(.white.opacity(0.64))
                .accessibilityHidden(true)
        }
    }

    private func clockText(_ seconds: Int, showHours: Bool = false) -> String {
        if showHours || seconds >= 3600 {
            return String(format: "%02d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60)
        }
        return String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }
}
