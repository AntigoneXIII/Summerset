import Foundation

/// Channel multipliers applied to the display, each 0...1.
struct Tint: Equatable {
    var red: Double
    var green: Double
    var blue: Double

    static let neutral = Tint(red: 1, green: 1, blue: 1)
}

/// What the screen should look like at a moment: how far toward red, and how much darker.
struct Level: Equatable {
    /// 0 = normal screen, 0.7 ≈ candlelight (1900 K), 1 = pure red.
    var warmth: Double
    /// 0 = full brightness, 0.6 = 60% darker.
    var dim: Double

    static let off = Level(warmth: 0, dim: 0)

    func mixed(with other: Level, _ t: Double) -> Level {
        Level(warmth: warmth + (other.warmth - warmth) * t,
              dim: dim + (other.dim - dim) * t)
    }
}

enum ColorMath {
    /// Where the warmth scale stops following colour temperature and starts pulling green out toward pure red.
    static let candleWarmth = 0.7
    static let coolKelvin = 6500.0
    static let candleKelvin = 1900.0

    static func tint(for level: Level) -> Tint {
        let w = min(max(level.warmth, 0), 1)
        var tint: Tint
        if w <= candleWarmth {
            // Step evenly in mireds (1e6 / K), which is closer to how the eye sees the change than kelvin.
            let coolMired = 1e6 / coolKelvin, candleMired = 1e6 / candleKelvin
            let mired = coolMired + (candleMired - coolMired) * (w / candleWarmth)
            tint = kelvin(1e6 / mired)
        } else {
            // Past candlelight: keep red, drain the remaining green and blue.
            let candle = kelvin(candleKelvin)
            let t = (w - candleWarmth) / (1 - candleWarmth)
            tint = Tint(red: 1, green: candle.green * (1 - t), blue: candle.blue * (1 - t))
        }
        let keep = 1 - min(max(level.dim, 0), 0.9)
        return Tint(red: tint.red * keep, green: tint.green * keep, blue: tint.blue * keep)
    }

    /// Colour temperature to RGB (Tanner Helland's fit to blackbody data), scaled so 6500 K is white.
    static func kelvin(_ k: Double) -> Tint {
        let raw = rawKelvin(k), white = rawKelvin(coolKelvin)
        return Tint(red: min(raw.red / white.red, 1),
                    green: min(raw.green / white.green, 1),
                    blue: min(raw.blue / white.blue, 1))
    }

    private static func rawKelvin(_ k: Double) -> Tint {
        let t = k / 100
        let r = t <= 66 ? 255 : 329.698727446 * pow(t - 60, -0.1332047592)
        let g = t <= 66 ? 99.4708025861 * log(t) - 161.1195681661 : 288.1221695283 * pow(t - 60, -0.0755148492)
        let b: Double = t >= 66 ? 255 : (t <= 19 ? 0 : 138.5177312231 * log(t - 10) - 305.0447927307)
        func clamp(_ v: Double) -> Double { min(max(v, 0), 255) / 255 }
        return Tint(red: clamp(r), green: clamp(g), blue: clamp(b))
    }
}
