import AppKit
import Combine
import SwiftUI

let args = CommandLine.arguments

// `Summerset --print-day` prints the schedule across a day without touching the screen.
if args.contains("--print-day") {
    let schedule = Schedule(Preferences.shared)
    for minute in stride(from: 0, to: 1440, by: 30) {
        let (level, phase) = schedule.level(atMinute: Double(minute))
        let t = ColorMath.tint(for: level)
        print(String(format: "%@  %-7@  warmth %.2f  dim %.2f  rgb %.2f %.2f %.2f",
                     minute.clockString, phase.rawValue, level.warmth, level.dim, t.red, t.green, t.blue))
    }
    exit(0)
}

// `Summerset --sun <latitude> <longitude>` prints sunrise and sunset for today and the solstices.
if let i = args.firstIndex(of: "--sun"), i + 2 < args.count,
   let lat = Double(args[i + 1]), let lon = Double(args[i + 2]) {
    let f = ISO8601DateFormatter()
    f.formatOptions = [.withFullDate]
    f.timeZone = .current
    for day in ["today", "2026-03-20", "2026-06-21", "2026-12-21"] {
        let date = day == "today" ? Date() : f.date(from: day)!
        switch SunTimes.compute(on: date, latitude: lat, longitude: lon) {
        case let .times(r, s): print("\(day)  sunrise \(r.clockString)  sunset \(s.clockString)")
        case .alwaysUp: print("\(day)  sun up all day")
        case .alwaysDown: print("\(day)  sun down all day")
        }
    }
    exit(0)
}

// `Summerset --find-city <name>` prints the places the city search finds.
if let i = args.firstIndex(of: "--find-city"), i + 1 < args.count {
    let locator = Locator.shared
    locator.searchCity(args[i + 1])
    let deadline = Date().addingTimeInterval(10)
    repeat { RunLoop.main.run(until: Date().addingTimeInterval(0.2)) } while locator.searching && Date() < deadline
    for p in locator.results { print(String(format: "%@  %.3f, %.3f", p.name, p.latitude, p.longitude)) }
    if locator.results.isEmpty { print("no results (\(locator.status))") }
    exit(0)
}

// `Summerset --snapshot <dir>` renders the panel pages to PNGs without touching the screen.
if let i = args.firstIndex(of: "--snapshot"), i + 1 < args.count {
    MainActor.assumeIsolated {
        let dir = URL(fileURLWithPath: args[i + 1])
        Engine.shared.preview()
        @MainActor func render<V: View>(_ view: V, _ name: String) {
            let renderer = ImageRenderer(content: view.background(Color(nsColor: .windowBackgroundColor)))
            renderer.scale = 2
            if let tiff = renderer.nsImage?.tiffRepresentation,
               let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
                try? png.write(to: dir.appendingPathComponent(name))
            }
        }
        render(PanelView(engine: Engine.shared, settings: Preferences.shared), "panel.png")
        render(PanelView(engine: Engine.shared, settings: Preferences.shared, page: .shortcuts), "shortcuts.png")
        HUD.shared.model.title = "Red"
        HUD.shared.model.warmth = 0.6
        render(HUDView(model: HUD.shared.model).frame(width: 240, height: 76), "hud.png")
    }
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory) // menu bar only, no Dock icon
app.run()

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let engine = Engine.shared
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let popover = NSPopover()
    private var cancellables = Set<AnyCancellable>()
    private var signalSources: [DispatchSourceSignal] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        popover.behavior = .transient
        let host = NSHostingController(
            rootView: PanelView(engine: engine, settings: engine.settings, onQuit: { NSApp.terminate(nil) })
        )
        host.sizingOptions = [.preferredContentSize] // the popover grows and shrinks with the page
        popover.contentViewController = host
        popover.animates = true

        if let button = statusItem.button {
            button.target = self
            button.action = #selector(togglePopover)
            button.toolTip = "Summerset"
        }

        engine.start()

        Hotkeys.shared.onPress = { [weak self] action in self?.handle(action) }
        Hotkeys.shared.start()
        Locator.shared.refreshIfAllowed() // pick up a new place after travel

        engine.objectWillChange
            .merge(with: engine.settings.objectWillChange)
            .receive(on: RunLoop.main)
            .sink { [weak self] in self?.refreshIcon() }
            .store(in: &cancellables)
        refreshIcon()

        // Put the screen back if we are told to stop from outside (logout, `kill`, Activity Monitor).
        for sig in [SIGTERM, SIGINT, SIGHUP] {
            signal(sig, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: sig, queue: .main)
            source.setEventHandler { NSApp.terminate(nil) }
            source.resume()
            signalSources.append(source)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        engine.stop()
    }

    @objc private func togglePopover() {
        guard let button = statusItem.button else { return }
        if popover.isShown {
            popover.performClose(nil)
        } else {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    private func handle(_ action: HotkeyAction) {
        switch action {
        case .moreRed:
            engine.stepRed(by: 0.1)
            HUD.shared.show(title: "Red", warmth: engine.level.warmth)
        case .lessRed:
            engine.stepRed(by: -0.1)
            HUD.shared.show(title: "Red", warmth: engine.level.warmth)
        case .toggle:
            engine.toggle()
            let on = engine.settings.enabled
            HUD.shared.show(title: on ? "Summerset on" : "Summerset off", warmth: on ? engine.level.warmth : nil, off: !on)
        }
    }

    private func refreshIcon() {
        Brand.markNSImage.size = NSSize(width: 18, height: 18)
        statusItem.button?.image = Brand.markNSImage
        // Faded while off or paused, so you can tell at a glance.
        statusItem.button?.appearsDisabled = !engine.settings.enabled || engine.pausedUntil != nil
    }
}
