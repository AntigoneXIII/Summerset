import CoreGraphics
import Foundation

/// Writes a tint to every connected display's gamma curve, with smooth transitions.
/// macOS drops the curve when the app exits, so the screen returns to normal on quit or crash.
final class Gamma {
    private(set) var applied = Tint.neutral
    private var from = Tint.neutral
    private var target = Tint.neutral
    private var started = Date()
    private var duration: TimeInterval = 0
    private var timer: Timer?

    func set(_ tint: Tint, over seconds: TimeInterval) {
        guard tint != target || timer != nil || tint != applied else { return }
        target = tint
        if seconds <= 0 {
            timer?.invalidate(); timer = nil
            write(tint)
            return
        }
        from = applied
        started = Date()
        duration = seconds
        if timer == nil {
            let t = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in self?.step() }
            RunLoop.main.add(t, forMode: .common)
            timer = t
        }
    }

    /// Re-sends the current tint, after a display is plugged in or the Mac wakes and macOS has reset the curve.
    func reapply() { write(applied) }

    func restore() {
        timer?.invalidate(); timer = nil
        CGDisplayRestoreColorSyncSettings()
        applied = .neutral
        target = .neutral
    }

    private func step() {
        let t = min(Date().timeIntervalSince(started) / duration, 1)
        let e = t * t * (3 - 2 * t)
        write(Tint(red: from.red + (target.red - from.red) * e,
                   green: from.green + (target.green - from.green) * e,
                   blue: from.blue + (target.blue - from.blue) * e))
        if t >= 1 { timer?.invalidate(); timer = nil }
    }

    private func write(_ tint: Tint) {
        applied = tint
        if tint == .neutral {
            CGDisplayRestoreColorSyncSettings()
            return
        }
        for display in Self.onlineDisplays() {
            guard let base = baseline(for: display) else { continue }
            let r = base.red.map { $0 * CGGammaValue(tint.red) }
            let g = base.green.map { $0 * CGGammaValue(tint.green) }
            let b = base.blue.map { $0 * CGGammaValue(tint.blue) }
            CGSetDisplayTransferByTable(display, UInt32(r.count), r, g, b)
        }
    }

    // MARK: Calibrated curves

    private struct Curve {
        let red: [CGGammaValue], green: [CGGammaValue], blue: [CGGammaValue]
    }

    private var baselines: [CGDirectDisplayID: Curve] = [:]

    /// Forget saved curves, e.g. after displays change, so the next write reads them fresh.
    func forgetDisplays() {
        baselines.removeAll()
    }

    /// The display's own (ColorSync-calibrated) curve, read once with no tint applied, so the tint scales it
    /// instead of replacing it.
    private func baseline(for display: CGDirectDisplayID) -> Curve? {
        if let curve = baselines[display] { return curve }
        CGDisplayRestoreColorSyncSettings()
        let capacity = CGDisplayGammaTableCapacity(display)
        guard capacity > 0 else { return nil }
        var r = [CGGammaValue](repeating: 0, count: Int(capacity))
        var g = r, b = r
        var count: UInt32 = 0
        guard CGGetDisplayTransferByTable(display, capacity, &r, &g, &b, &count) == .success, count > 1 else { return nil }
        let curve = Curve(red: Array(r.prefix(Int(count))), green: Array(g.prefix(Int(count))), blue: Array(b.prefix(Int(count))))
        baselines[display] = curve
        return curve
    }

    private static func onlineDisplays() -> [CGDirectDisplayID] {
        var count: UInt32 = 0
        CGGetOnlineDisplayList(0, nil, &count)
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        CGGetOnlineDisplayList(count, &ids, &count)
        return Array(ids.prefix(Int(count)))
    }
}
