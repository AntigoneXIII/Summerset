import AppKit
import SwiftUI

enum Brand {
    /// The orange from the logo, #FF6B10.
    static let orange = Color(red: 1, green: 107 / 255, blue: 16 / 255)

    /// The sun mark as a template image (takes the colour it is given).
    static let markNSImage: NSImage = {
        let image = NSImage(named: "MenuBarIcon") ?? devImage() ?? NSImage(systemSymbolName: "sun.max.fill", accessibilityDescription: nil)!
        image.isTemplate = true
        image.accessibilityDescription = "Summerset"
        return image
    }()

    static var markImage: Image { Image(nsImage: markNSImage).renderingMode(.template) }

    /// When run from `swift build` there is no app bundle, so read the icon from the source tree.
    private static func devImage() -> NSImage? {
        let resources = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Resources")
        guard let image = NSImage(contentsOf: resources.appendingPathComponent("MenuBarIcon@3x.png")) else { return nil }
        image.size = NSSize(width: 18, height: 18)
        return image
    }

    static func color(_ t: Tint) -> Color { Color(red: t.red, green: t.green, blue: t.blue) }

    /// The real colours of the Red scale from 0% to 100%.
    static let warmthGradient = LinearGradient(
        stops: stride(from: 0.0, through: 1.0, by: 0.1).map {
            .init(color: color(ColorMath.tint(for: Level(warmth: $0, dim: 0))), location: $0)
        },
        startPoint: .leading, endPoint: .trailing
    )

    static let dimGradient = LinearGradient(
        colors: [Color(white: 0.92), Color(white: 0.25)],
        startPoint: .leading, endPoint: .trailing
    )
}
