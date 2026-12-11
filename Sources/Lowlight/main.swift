import AppKit
import Combine
import SwiftUI

let args = CommandLine.arguments

// `Lowlight --print-day` prints the schedule across a day without touching the screen.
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

// `Lowlight --snapshot <dir>` renders the panel to a PNG without touching the screen.
if let i = args.firstIndex(of: "--snapshot"), i + 1 < args.count {
    MainActor.assumeIsolated {
        let view = PanelView(engine: Engine.shared, settings: Preferences.shared)
            .background(Color(nsColor: .windowBackgroundColor))
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        if let tiff = renderer.nsImage?.tiffRepresentation,
           let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
            try? png.write(to: URL(fileURLWithPath: args[i + 1]).appendingPathComponent("panel.png"))
        }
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
        popover.contentViewController = NSHostingController(
            rootView: PanelView(engine: engine, settings: engine.settings, onQuit: { NSApp.terminate(nil) })
        )

        if let button = statusItem.button {
            button.target = self
            button.action = #selector(togglePopover)
            button.toolTip = "Lowlight"
        }

        engine.start()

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

    private func refreshIcon() {
        let symbol: String
        if !engine.settings.enabled || engine.pausedUntil != nil {
            symbol = "sun.max"
        } else {
            switch engine.phase {
            case .day: symbol = "sun.max.fill"
            case .evening: symbol = "sunset.fill"
            case .night: symbol = "moon.fill"
            }
        }
        let image = NSImage(systemSymbolName: symbol, accessibilityDescription: "Lowlight")
        image?.isTemplate = true
        statusItem.button?.image = image
        statusItem.button?.appearsDisabled = !engine.settings.enabled
    }
}
