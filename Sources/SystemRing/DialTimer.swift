import AppKit

enum TimerPreset {
    case focus, shortBreak
    var minutes: Int { self == .focus ? 25 : 5 }
    var title: String { self == .focus ? "Focus" : "Break" }
}

@MainActor
final class DialTimer {
    private var timer: Timer?
    private var deadline: Date?
    private(set) var seconds = 0
    private(set) var paused = false
    private(set) var title = "Timer"
    var didChange: () -> Void = {}
    var didFinish: (String) -> Void = { _ in }
    var remaining: String { String(format: "%d:%02d", seconds / 60, seconds % 60) }

    func start(minutes: Int, title: String = "Timer") {
        stop()
        self.title = title
        seconds = min(240, max(0, minutes)) * 60
        if seconds > 0 { resumeClock() }
        didChange()
    }

    func togglePause() {
        guard seconds > 0 else { return }
        if paused {
            paused = false
            resumeClock()
        } else {
            update()
            guard seconds > 0 else { return }
            stop()
            paused = true
        }
        didChange()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        deadline = nil
        paused = false
    }

    private func resumeClock() {
        deadline = Date().addingTimeInterval(Double(seconds))
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.update() }
        }
        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func update() {
        guard let deadline else { return }
        let remaining = max(0, Int(ceil(deadline.timeIntervalSinceNow)))
        guard remaining != seconds else { return }
        seconds = remaining
        if remaining == 0 {
            stop()
            didFinish(title)
        }
        didChange()
    }
}
