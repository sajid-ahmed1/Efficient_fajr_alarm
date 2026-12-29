import Foundation

enum AlarmKind: String, Codable {
    case fajr
    case tahajjud

    var name: String { self == .fajr ? "Fajr" : "Tahajjud" }
}

/// One alarm: the watch looks for light sleep from `windowStart` and rings
/// at `deadline` at the latest.
struct AlarmPlan: Codable, Equatable {
    var kind: AlarmKind = .fajr
    /// Started with the Test alarm button.
    var isTest = false
    let fajr: Date
    let sunrise: Date
    let windowStart: Date
    let deadline: Date

    /// The next alarm, Tahajjud or Fajr, whose window hasn't started yet.
    static func next(after now: Date = Date(), settings: AppSettings) -> AlarmPlan? {
        upcoming(after: now, days: 3, settings: settings).first
    }

    /// The next Fajr alarm, skipping any Tahajjud alarm before it.
    static func nextFajrAlarm(after now: Date = Date(), settings: AppSettings) -> AlarmPlan? {
        upcoming(after: now, days: 3, settings: settings).first { $0.kind == .fajr }
    }

    /// Every alarm over the next `days` mornings, in order.
    static func upcoming(after now: Date = Date(), days: Int, settings: AppSettings) -> [AlarmPlan] {
        guard let lat = settings.latitude, let lon = settings.longitude else { return [] }
        let cal = Calendar.current
        let window = TimeInterval(min(settings.smartWindowMinutes, AppSettings.maxSmartWindow) * 60)
        var plans: [AlarmPlan] = []

        for dayOffset in 0..<days {
            guard let day = cal.date(byAdding: .day, value: dayOffset, to: now),
                  let t = PrayerCalculator.times(on: day, latitude: lat, longitude: lon,
                                                 fajrAngle: settings.method.fajrAngle)
            else { continue }

            if settings.tahajjud.enabled,
               let night = Self.night(endingOn: day, fajr: t.fajr, settings: settings),
               settings.tahajjud.nights.contains(cal.component(.weekday, from: night.eveningDay)) {
                let w = night.night.wakeWindow(for: settings.tahajjud, windowMinutes: settings.smartWindowMinutes)
                plans.append(AlarmPlan(kind: .tahajjud, fajr: t.fajr, sunrise: t.sunrise,
                                       windowStart: w.start, deadline: w.deadline))
            }

            let deadline = Self.deadline(for: t, anchor: settings.anchor, minutes: settings.anchorMinutes)
            plans.append(AlarmPlan(fajr: t.fajr, sunrise: t.sunrise,
                                   windowStart: max(t.fajr, deadline.addingTimeInterval(-window)),
                                   deadline: deadline))
        }
        return plans
            .filter { $0.windowStart > now.addingTimeInterval(60) }
            .sorted { $0.windowStart < $1.windowStart }
    }

    /// Fajr mornings after a Tahajjud night. These get a backup alarm.
    static func fajrAlarmsNeedingBackup(after now: Date = Date(), days: Int, settings: AppSettings) -> [AlarmPlan] {
        guard settings.alarmEnabled, settings.tahajjud.enabled else { return [] }
        let cal = Calendar.current
        return upcoming(after: now, days: days, settings: settings).filter { plan in
            guard plan.kind == .fajr,
                  let evening = cal.date(byAdding: .day, value: -1, to: plan.fajr) else { return false }
            return settings.tahajjud.nights.contains(cal.component(.weekday, from: evening))
        }
    }

    /// The backup rings a little after the watch should have, before sunrise.
    var backupTime: Date {
        max(deadline, min(deadline.addingTimeInterval(5 * 60), sunrise.addingTimeInterval(-60)))
    }

    private static func night(endingOn day: Date, fajr: Date,
                              settings: AppSettings) -> (night: Night, eveningDay: Date)? {
        guard let lat = settings.latitude, let lon = settings.longitude,
              let eveningDay = Calendar.current.date(byAdding: .day, value: -1, to: day),
              let evening = PrayerCalculator.times(on: eveningDay, latitude: lat, longitude: lon,
                                                   fajrAngle: settings.method.fajrAngle),
              evening.sunset < fajr
        else { return nil }
        return (Night(sunset: evening.sunset, fajr: fajr), eveningDay)
    }

    /// The night before the next Fajr, to show times during setup.
    static func nextNight(after now: Date = Date(), settings: AppSettings) -> Night? {
        guard let t = nextFajr(after: now, settings: settings) else { return nil }
        return night(endingOn: t.fajr, fajr: t.fajr, settings: settings)?.night
    }

    /// The latest wake-up time for one morning. Never before Fajr has
    /// begun or after sunrise.
    static func deadline(for t: FajrTimes, anchor: WakeAnchor, minutes: Int) -> Date {
        let offset = TimeInterval(minutes * 60)
        let raw: Date
        switch anchor {
        case .beforeSunrise: raw = t.sunrise.addingTimeInterval(-offset)
        case .afterFajr: raw = t.fajr.addingTimeInterval(offset)
        }
        return min(max(raw, t.fajr.addingTimeInterval(60)), t.sunrise.addingTimeInterval(-60))
    }

    /// The next Fajr that hasn't started yet (today's or tomorrow's).
    static func nextFajr(after now: Date = Date(), settings: AppSettings,
                         method: CalculationMethod? = nil) -> FajrTimes? {
        guard let lat = settings.latitude, let lon = settings.longitude else { return nil }
        let angle = (method ?? settings.method).fajrAngle
        for dayOffset in 0...1 {
            guard let day = Calendar.current.date(byAdding: .day, value: dayOffset, to: now),
                  let t = PrayerCalculator.times(on: day, latitude: lat, longitude: lon, fajrAngle: angle)
            else { continue }
            if t.fajr > now { return t }
        }
        return nil
    }

    // MARK: Persistence (the app may be relaunched when the session starts)

    private static let key = "scheduledPlan"

    func save() {
        UserDefaults.standard.set(try? JSONEncoder().encode(self), forKey: Self.key)
    }

    static func loadSaved() -> AlarmPlan? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(AlarmPlan.self, from: data)
    }

    static func clearSaved() {
        UserDefaults.standard.removeObject(forKey: key)
    }
}

extension AlarmPlan {
    /// Plans saved before Tahajjud was added have no kind, and older ones no isTest.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(kind: try c.decodeIfPresent(AlarmKind.self, forKey: .kind) ?? .fajr,
                  isTest: try c.decodeIfPresent(Bool.self, forKey: .isTest) ?? false,
                  fajr: try c.decode(Date.self, forKey: .fajr),
                  sunrise: try c.decode(Date.self, forKey: .sunrise),
                  windowStart: try c.decode(Date.self, forKey: .windowStart),
                  deadline: try c.decode(Date.self, forKey: .deadline))
    }
}
