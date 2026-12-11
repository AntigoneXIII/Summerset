import AppKit
import SwiftUI

/// A small panel near the bottom of the screen that shows the new level after a shortcut,
/// like the volume and brightness overlays. It never takes focus or clicks.
final class HUD {
    static let shared = HUD()

    let model = HUDModel()
    private lazy var panel: NSPanel = {
        let size = NSSize(width: 240, height: 76)
        let p = NSPanel(contentRect: NSRect(origin: .zero, size: size),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        p.level = .statusBar
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.ignoresMouseEvents = true
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]

        let blur = NSVisualEffectView(frame: NSRect(origin: .zero, size: size))
        blur.material = .hudWindow
        blur.blendingMode = .behindWindow
        blur.state = .active
        blur.wantsLayer = true
        blur.layer?.cornerRadius = 16
        blur.layer?.masksToBounds = true
        let host = NSHostingView(rootView: HUDView(model: model))
        host.frame = blur.bounds
        host.autoresizingMask = [.width, .height]
        blur.addSubview(host)
        p.contentView = blur
        return p
    }()
    private var hideWork: DispatchWorkItem?

    func show(title: String, warmth: Double?, off: Bool = false) {
        model.title = title
        model.warmth = warmth
        model.off = off

        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        if let f = screen?.visibleFrame {
            panel.setFrameOrigin(NSPoint(x: f.midX - panel.frame.width / 2, y: f.minY + 120))
        }
        if !panel.isVisible {
            panel.alphaValue = 0
            panel.orderFrontRegardless()
        }
        NSAnimationContext.runAnimationGroup { $0.duration = 0.12; panel.animator().alphaValue = 1 }

        hideWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            NSAnimationContext.runAnimationGroup({ $0.duration = 0.35; self.panel.animator().alphaValue = 0 },
                                                 completionHandler: { self.panel.orderOut(nil) })
        }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.3, execute: work)
    }
}

final class HUDModel: ObservableObject {
    @Published var title = ""
    @Published var warmth: Double?
    @Published var off = false
}

struct HUDView: View {
    @ObservedObject var model: HUDModel

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                Brand.markImage
                    .resizable()
                    .frame(width: 18, height: 18)
                    .foregroundStyle(model.off ? Color.secondary : Brand.orange)
                Text(model.title)
                    .font(.system(size: 15, weight: .semibold))
                Spacer()
                if let w = model.warmth {
                    Text("\(Int((w * 100).rounded()))%")
                        .font(.system(size: 15, weight: .medium).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            if let w = model.warmth {
                WarmthBar(value: w)
                    .frame(height: 6)
            }
        }
        .padding(.horizontal, 18)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// A track filled with the actual colours the warmth scale produces, up to `value`.
struct WarmthBar: View {
    let value: Double

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.12))
                Capsule()
                    .fill(Brand.warmthGradient)
                    .mask(alignment: .leading) {
                        Capsule().frame(width: max(geo.size.width * value, geo.size.height))
                    }
            }
        }
    }
}
