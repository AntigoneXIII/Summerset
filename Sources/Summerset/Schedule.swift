import Foundation

enum Phase: String {
    case day = "Day"
    case evening = "Evening"
    case night = "Night"
}

enum Mode: String, CaseIterable {
    /// Follow the day, evening and night times.
    case schedule
    /// Hold one level all day.
    case always
}

/// The user's settings, saved to UserDefaults as they change.
final class Preferences: ObservableObject {
    static let shared = Preferences()
    private let defaults = UserDefaults.standard

    @Published var enabled: Bool { didSet { save(enabled, "enabled") } }
    @Published var mode: Mode { didSet { save(mode.rawValue, "mode") } }
    /// The level used in Always on mode.
    @Published var alwaysWarmth: Double { didSet { save(alwaysWarmth, "alwaysWarmth") } }
    @Published var alwaysDim: Double { didSet { save(alwaysDim, "alwaysDim") } }
    /// Times are minutes after midnight.
    @Published var morning: Int { didSet { save(morning, "morning") } }
    @Published var evening: Int { didSet { save(evening, "evening") } }
    @Published var night: Int { didSet { save(night, "night") } }
    @Published var fadeMinutes: Int { didSet { save(fadeMinutes, "fadeMinutes") } }
    @Published var eveningWarmth: Double { didSet { save(eveningWarmth, "eveningWarmth") } }
    @Published var nightWarmth: Double { didSet { save(nightWarmth, "nightWarmth") } }
    @Published var nightDim: Double { didSet { save(nightDim, "nightDim") } }

    /// Use sunrise and sunset for the start of day and evening, instead of the set times.
    @Published var followSun: Bool { didSet { save(followSun, "followSun") } }
    /// The place sunrise and sunset are worked out for. Nil until the user gives one.
    @Published var place: Place? { didSet { savePlace() } }

    struct Place: Codable, Equatable {
        var latitude: Double
        var longitude: Double
        /// "Cape Town", or empty if the name is not known.
        var name: String
    }

    private init() {
        defaults.register(defaults: [
            "enabled": true,
            "mode": Mode.schedule.rawValue,
            "alwaysWarmth": 0.6,
            "alwaysDim": 0.0,
            "morning": 7 * 60,
            "evening": 19 * 60,
            "night": 22 * 60,
            "fadeMinutes": 40,
            "eveningWarmth": 0.45,
            "nightWarmth": 0.85,
            "nightDim": 0.15,
            "followSun": false,
        ])
        enabled = defaults.bool(forKey: "enabled")
        mode = Mode(rawValue: defaults.string(forKey: "mode") ?? "") ?? .schedule
        alwaysWarmth = defaults.double(forKey: "alwaysWarmth")
        alwaysDim = defaults.double(forKey: "alwaysDim")
        morning = defaults.integer(forKey: "morning")
        evening = defaults.integer(forKey: "evening")
        night = defaults.integer(forKey: "night")
        fadeMinutes = defaults.integer(forKey: "fadeMinutes")
        eveningWarmth = defaults.double(forKey: "eveningWarmth")
        nightWarmth = defaults.double(forKey: "nightWarmth")
        nightDim = defaults.double(forKey: "nightDim")
        followSun = defaults.bool(forKey: "followSun")
        place = defaults.data(forKey: "place").flatMap { try? JSONDecoder().decode(Place.self, from: $0) }
    }

    private func savePlace() {
        if let place, let data = try? JSONEncoder().encode(place) {
            defaults.set(data, forKey: "place")
        } else {
            defaults.removeObject(forKey: "place")
        }
    }

    // MARK: Times in use

    /// Today's sun times, when following the sun and a place is known.
    var sun: SunTimes.Result? {
        guard followSun, let place else { return nil }
        return SunTimes.compute(on: Date(), latitude: place.latitude, longitude: place.longitude)
    }

    /// True when following the sun but today has no sunrise or sunset there, so the set times are used.
    var sunFallback: Bool {
        if let sun, case .times = sun { return false }
        return followSun && place != nil
    }

    var effectiveMorning: Int {
        if case let .times(rise, _)? = sun { return rise }
        return morning
    }

    var effectiveEvening: Int {
        guard case let .times(_, set)? = sun else { return evening }
        // Night is the user's bedtime and stays put. If the sun sets later than that (summer, far north
        // or south), start evening a little before night so the order day, evening, night still holds.
        let gap = (night - set + 1440) % 1440
        return (gap < 30 || gap > 720) ? (night - 30 + 1440) % 1440 : set
    }

    private func save(_ value: Any, _ key: String) { defaults.set(value, forKey: key) }
}

/// Works out the scheduled level for any time of day. Pure, so it can be checked without a screen.
struct Schedule {
    struct Mark {
        let minute: Int
        let phase: Phase
        let level: Level
    }

    let marks: [Mark]
    let fadeMinutes: Double

    init(_ s: Preferences) {
        marks = [
            Mark(minute: s.effectiveMorning, phase: .day, level: .off),
            Mark(minute: s.effectiveEvening, phase: .evening, level: Level(warmth: s.eveningWarmth, dim: 0)),
            Mark(minute: s.night, phase: .night, level: Level(warmth: s.nightWarmth, dim: s.nightDim)),
        ].sorted { $0.minute < $1.minute }
        fadeMinutes = Double(max(s.fadeMinutes, 0))
    }

    /// The level at `minute` (0..<1440). Each change fades in over `fadeMinutes` starting at its time.
    func level(atMinute minute: Double) -> (level: Level, phase: Phase) {
        let i = currentIndex(atMinute: minute)
        let mark = marks[i]
        let previous = marks[(i + marks.count - 1) % marks.count]
        let elapsed = (minute - Double(mark.minute)).truncatingRemainder(dividingBy: 1440)
        let sinceMark = elapsed < 0 ? elapsed + 1440 : elapsed
        let t = fadeMinutes == 0 ? 1 : min(sinceMark / fadeMinutes, 1)
        let eased = t * t * (3 - 2 * t)
        return (previous.level.mixed(with: mark.level, eased), mark.phase)
    }

    func nextMark(afterMinute minute: Double) -> Mark {
        marks[(currentIndex(atMinute: minute) + 1) % marks.count]
    }

    private func currentIndex(atMinute minute: Double) -> Int {
        marks.lastIndex { Double($0.minute) <= minute } ?? marks.count - 1
    }

    /// Minutes after midnight in the user's clock style, e.g. "19:30" or "7:30 PM".
    static func timeString(_ minutes: Int) -> String {
        let date = Calendar.current.date(byAdding: .minute, value: minutes, to: Calendar.current.startOfDay(for: Date()))!
        return date.formatted(date: .omitted, time: .shortened)
    }

    static func minuteOfDay(_ date: Date) -> Double {
        let c = Calendar.current.dateComponents([.hour, .minute, .second], from: date)
        return Double((c.hour ?? 0) * 60 + (c.minute ?? 0)) + Double(c.second ?? 0) / 60
    }

    /// The next time the clock reads `minute`, strictly after `date`.
    static func nextDate(atMinute minute: Int, after date: Date) -> Date {
        let start = Calendar.current.startOfDay(for: date)
        var candidate = Calendar.current.date(byAdding: .minute, value: minute, to: start)!
        if candidate <= date { candidate = Calendar.current.date(byAdding: .day, value: 1, to: candidate)! }
        return candidate
    }
}

extension Int {
    /// 1170 → "19:30"
    var clockString: String { String(format: "%02d:%02d", self / 60, self % 60) }
}
