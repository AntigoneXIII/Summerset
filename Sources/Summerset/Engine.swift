import AppKit
import Combine

/// Decides what the screen should look like right now and keeps it that way.
final class Engine: ObservableObject {
    static let shared = Engine()

    let settings = Preferences.shared
    private let gamma = Gamma()

    /// What is on screen now (after any fade), for the panel.
    @Published private(set) var level = Level.off
    @Published private(set) var phase = Phase.day
    /// Set when the user moves the "Now" slider. Lasts until the next scheduled change.
    @Published private(set) var manual: Level?
    @Published private(set) var manualUntil: Date?
    @Published private(set) var pausedUntil: Date?

    private var timer: Timer?
    private var cancellables = Set<AnyCancellable>()

    private init() {}

    func start() {
        settings.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] in self?.update(fade: 0.6) }
            .store(in: &cancellables)

        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.update(fade: 0)
            self?.gamma.reapply()
        }
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            self?.gamma.forgetDisplays()
            self?.gamma.reapply()
        }

        // The schedule fades over tens of minutes, so a step every 15 s is smooth. Re-applying also
        // undoes anything that reset the curve behind our back (some games and display settings do).
        let t = Timer(timeInterval: 15, repeats: true) { [weak self] _ in
            self?.update(fade: 2)
            self?.gamma.reapply()
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t

        update(fade: 1.5)
    }

    /// Fill in what the panel shows without touching the screen (for `--snapshot`).
    func preview() {
        let scheduled = scheduledNow
        phase = scheduled.phase
        level = settings.mode == .always ? Level(warmth: settings.alwaysWarmth, dim: settings.alwaysDim) : scheduled.level
    }

    func stop() {
        timer?.invalidate()
        gamma.restore()
    }

    // MARK: User actions

    /// Move the screen to `warmth` right away, holding it until the next scheduled change.
    func setManual(warmth: Double, dim: Double? = nil) {
        pausedUntil = nil
        if !settings.enabled { settings.enabled = true }
        if settings.mode == .always {
            // In Always on mode the sliders set the fixed level itself.
            settings.alwaysWarmth = warmth
            if let dim { settings.alwaysDim = dim }
            update(fade: 0)
            return
        }
        let now = Date()
        let schedule = Schedule(settings)
        let next = schedule.nextMark(afterMinute: Schedule.minuteOfDay(now))
        manual = Level(warmth: warmth, dim: dim ?? (manual?.dim ?? level.dim))
        manualUntil = Schedule.nextDate(atMinute: next.minute, after: now)
        pausedUntil = nil
        if !settings.enabled { settings.enabled = true }
        update(fade: 0)
    }

    /// Change red by `delta` (e.g. +0.1) from wherever it is now. Used by the keyboard shortcuts.
    func stepRed(by delta: Double) {
        let base = (settings.enabled && pausedUntil == nil) ? level.warmth : 0
        let next = (min(max(base + delta, 0), 1) * 20).rounded() / 20 // land on 5% steps
        setManual(warmth: next)
    }

    func toggle() {
        if pausedUntil != nil {
            resume()
        } else {
            settings.enabled.toggle()
        }
    }

    func followSchedule() {
        manual = nil
        manualUntil = nil
        update(fade: 1)
    }

    func pause(for seconds: TimeInterval) {
        pausedUntil = Date().addingTimeInterval(seconds)
        update(fade: 1)
    }

    func resume() {
        pausedUntil = nil
        update(fade: 1)
    }

    // MARK: Core

    var scheduledNow: (level: Level, phase: Phase) {
        Schedule(settings).level(atMinute: Schedule.minuteOfDay(Date()))
    }

    var nextChange: (phase: Phase, at: Date) {
        let now = Date()
        let mark = Schedule(settings).nextMark(afterMinute: Schedule.minuteOfDay(now))
        return (mark.phase, Schedule.nextDate(atMinute: mark.minute, after: now))
    }

    private func update(fade: TimeInterval) {
        let now = Date()
        if let until = manualUntil, now >= until { manual = nil; manualUntil = nil }
        if let until = pausedUntil, now >= until { pausedUntil = nil }

        let scheduled = scheduledNow
        phase = scheduled.phase

        let target: Level
        if !settings.enabled || pausedUntil != nil {
            target = .off
        } else if settings.mode == .always {
            target = Level(warmth: settings.alwaysWarmth, dim: settings.alwaysDim)
        } else {
            target = manual ?? scheduled.level
        }
        if target != level { level = target }
        gamma.set(ColorMath.tint(for: target), over: fade)
    }
}
