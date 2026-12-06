import Foundation

// Countdown and transition behavior from playback/SleepTimer.kt.
struct SleepTimerState: Equatable {
    enum Phase: Equatable {
        case idle
        case running(until: Date)
        case paused(remaining: TimeInterval)
        case endOfSong
    }

    private(set) var phase: Phase = .idle
    private(set) var duration: TimeInterval = 0

    var deadline: Date? {
        guard case .running(let until) = phase else { return nil }
        return until
    }

    var isCounting: Bool {
        switch phase {
        case .running, .paused: return true
        case .idle, .endOfSong: return false
        }
    }

    func remaining(at now: Date) -> TimeInterval {
        switch phase {
        case .running(let until): return max(0, until.timeIntervalSince(now))
        case .paused(let remaining): return remaining
        case .idle, .endOfSong: return 0
        }
    }

    mutating func start(seconds: TimeInterval, at now: Date) {
        guard seconds.isFinite && seconds > 0 else { clear(); return }
        duration = seconds
        phase = .running(until: now.addingTimeInterval(seconds))
    }

    mutating func togglePause(at now: Date) {
        switch phase {
        case .running:
            phase = .paused(remaining: remaining(at: now))
        case .paused(let remaining) where remaining > 0:
            phase = .running(until: now.addingTimeInterval(remaining))
        default:
            break
        }
    }

    mutating func adjust(seconds delta: TimeInterval, at now: Date) -> Bool {
        guard isCounting else { return false }
        let newRemaining = remaining(at: now) + delta
        if newRemaining <= 0 {
            let stopPlayback = deadline != nil
            clear()
            return stopPlayback
        }
        duration = max(duration, newRemaining)
        phase = deadline != nil ? .running(until: now.addingTimeInterval(newRemaining)) : .paused(remaining: newRemaining)
        return false
    }

    mutating func endAfterSong() {
        duration = 0
        phase = .endOfSong
    }

    mutating func songTransition() -> Bool {
        guard phase == .endOfSong else { return false }
        clear()
        return true
    }

    mutating func expire(at now: Date) -> Bool {
        guard let deadline, now >= deadline else { return false }
        clear()
        return true
    }

    mutating func clear() { self = SleepTimerState() }
}
