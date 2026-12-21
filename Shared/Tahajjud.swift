import Foundation

/// Which third of the night to wake in. The night runs from sunset
/// (Maghrib) to Fajr.
enum NightThird: String, CaseIterable, Identifiable, Codable {
    case middle
    case last

    var id: String { rawValue }
    var name: String { self == .middle ? "Middle third" : "Last third" }
}

/// Where in that third to wake.
enum ThirdMoment: String, CaseIterable, Identifiable, Codable {
    case start
    case middle
    /// `minutesBeforeEnd` before the third ends. For the last third that's
    /// minutes before Fajr.
    case nearEnd

    var id: String { rawValue }
}

/// The Tahajjud answers. Stored and synced as one value.
struct TahajjudSettings: Codable, Equatable {
    var enabled = false
    var third: NightThird = .last
    var moment: ThirdMoment = .nearEnd
    var minutesBeforeEnd = 60
    /// Evenings the night begins on, as Calendar weekdays (1 = Sunday).
    var nights: Set<Int> = Self.everyNight
    /// Also set a Fajr alarm on the iPhone for these nights.
    var phoneBackup = true

    static let everyNight: Set<Int> = [1, 2, 3, 4, 5, 6, 7]
    static let weekendNights: Set<Int> = [6, 7]

    /// Always leave this much time before Fajr.
    static let minimumBeforeFajr: TimeInterval = 20 * 60
    /// The alarm gives up after this long, so Fajr can be set.
    static let ringLimit: TimeInterval = 5 * 60
}

/// One night, from sunset to Fajr.
struct Night: Equatable {
    let sunset: Date
    let fajr: Date

    func start(of third: NightThird) -> Date {
        sunset.addingTimeInterval(fajr.timeIntervalSince(sunset) * (third == .middle ? 1 : 2) / 3)
    }

    /// When the watch starts looking for light sleep, and the latest
    /// wake-up time. Both stay inside the chosen third.
    func wakeWindow(for t: TahajjudSettings, windowMinutes: Int) -> (start: Date, deadline: Date) {
        let length = fajr.timeIntervalSince(sunset) / 3
        let begin = start(of: t.third)
        let end = begin.addingTimeInterval(length)
        let window = TimeInterval(min(windowMinutes, AppSettings.maxSmartWindow) * 60)

        let target: Date
        switch t.moment {
        case .start: target = begin.addingTimeInterval(window)
        case .middle: target = begin.addingTimeInterval(length / 2)
        case .nearEnd: target = end.addingTimeInterval(TimeInterval(-t.minutesBeforeEnd * 60))
        }
        // Not before the third begins, and never too close to Fajr.
        let latest = min(end, fajr.addingTimeInterval(-TahajjudSettings.minimumBeforeFajr))
        let deadline = min(max(target, begin.addingTimeInterval(5 * 60)), latest)
        return (max(begin, deadline.addingTimeInterval(-window)), deadline)
    }
}
