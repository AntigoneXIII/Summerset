import Foundation

/// Sunrise and sunset for a place and day, worked out locally (no network).
/// Uses the US Naval Observatory almanac method, accurate to a minute or two at most latitudes.
enum SunTimes {
    enum Result: Equatable {
        /// Minutes after local midnight.
        case times(sunrise: Int, sunset: Int)
        /// The sun stays up all day (summer near the poles).
        case alwaysUp
        /// The sun stays down all day (winter near the poles).
        case alwaysDown
    }

    static func compute(on date: Date, latitude: Double, longitude: Double,
                        timeZone: TimeZone = .current) -> Result {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let dayOfYear = Double(cal.ordinality(of: .day, in: .year, for: date) ?? 1)
        let offsetMinutes = Double(timeZone.secondsFromGMT(for: date)) / 60

        func event(rising: Bool) -> Result? {
            let rad = Double.pi / 180
            let lngHour = longitude / 15
            let t = dayOfYear + ((rising ? 6 : 18) - lngHour) / 24
            let m = 0.9856 * t - 3.289
            var l = m + 1.916 * sin(m * rad) + 0.020 * sin(2 * m * rad) + 282.634
            l = normalize(l, 360)
            var ra = normalize(atan(0.91764 * tan(l * rad)) / rad, 360)
            ra += floor(l / 90) * 90 - floor(ra / 90) * 90
            ra /= 15
            let sinDec = 0.39782 * sin(l * rad)
            let cosDec = cos(asin(sinDec))
            let zenith = 90.833 // the sun's upper edge on the horizon, allowing for refraction
            let cosH = (cos(zenith * rad) - sinDec * sin(latitude * rad)) / (cosDec * cos(latitude * rad))
            if cosH > 1 { return .alwaysDown }
            if cosH < -1 { return .alwaysUp }
            let h = (rising ? 360 - acos(cosH) / rad : acos(cosH) / rad) / 15
            let localMeanTime = h + ra - 0.06571 * t - 6.622
            let utcHours = normalize(localMeanTime - lngHour, 24)
            let minutes = Int(normalize(utcHours * 60 + offsetMinutes, 1440).rounded()) % 1440
            return .times(sunrise: minutes, sunset: minutes)
        }

        guard let rise = event(rising: true), let set = event(rising: false) else { return .alwaysDown }
        switch (rise, set) {
        case let (.times(r, _), .times(s, _)): return .times(sunrise: r, sunset: s)
        case (.alwaysUp, _), (_, .alwaysUp): return .alwaysUp
        default: return .alwaysDown
        }
    }

    private static func normalize(_ v: Double, _ range: Double) -> Double {
        let r = v.truncatingRemainder(dividingBy: range)
        return r < 0 ? r + range : r
    }
}
