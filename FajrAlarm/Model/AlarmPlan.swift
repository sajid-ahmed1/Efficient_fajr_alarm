import Foundation

/// One night's alarm: the watch looks for light sleep from `windowStart`
/// and rings at `deadline` at the latest.
struct AlarmPlan: Codable, Equatable {
    let fajr: Date
    let sunrise: Date
    let windowStart: Date
    let deadline: Date

    /// The next plan whose window hasn't started yet.
    static func next(after now: Date = Date(), settings: AppSettings) -> AlarmPlan? {
        guard let lat = settings.latitude, let lon = settings.longitude else { return nil }
        let cal = Calendar.current
        let window = TimeInterval(min(settings.smartWindowMinutes, AppSettings.maxSmartWindow) * 60)
        let offset = TimeInterval(settings.anchorMinutes * 60)

        for dayOffset in 0...2 {
            guard let day = cal.date(byAdding: .day, value: dayOffset, to: now),
                  let t = PrayerCalculator.times(on: day, latitude: lat, longitude: lon,
                                                 fajrAngle: settings.method.fajrAngle)
            else { continue }

            var deadline: Date
            switch settings.anchor {
            case .beforeSunrise: deadline = t.sunrise.addingTimeInterval(-offset)
            case .afterFajr: deadline = t.fajr.addingTimeInterval(offset)
            }
            // Never ring before Fajr has begun or after sunrise.
            deadline = min(max(deadline, t.fajr.addingTimeInterval(60)), t.sunrise.addingTimeInterval(-60))

            let windowStart = max(t.fajr, deadline.addingTimeInterval(-window))
            if windowStart > now.addingTimeInterval(60) {
                return AlarmPlan(fajr: t.fajr, sunrise: t.sunrise, windowStart: windowStart, deadline: deadline)
            }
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
