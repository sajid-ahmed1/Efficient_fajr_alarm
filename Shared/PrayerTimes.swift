import Foundation

struct FajrTimes {
    let fajr: Date
    let sunrise: Date
    /// That evening's sunset, when Maghrib begins.
    let sunset: Date
}

/// Fajr and sunrise from the sun's position. No network or library needed.
/// Based on the standard formulas used by praytimes.org.
enum PrayerCalculator {
    /// Times for the local calendar day that contains `date`.
    static func times(on date: Date,
                      latitude: Double,
                      longitude: Double,
                      fajrAngle: Double,
                      calendar: Calendar = .current) -> FajrTimes? {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        guard let y = c.year, let m = c.month, let d = c.day else { return nil }

        // Julian date for the day, shifted to the location's solar time.
        let jDate = julian(year: y, month: m, day: d) - longitude / (15 * 24)

        // Two passes: refine the sun's position at the approximate time.
        var fajrHour = 5.0
        var sunriseHour = 6.0
        var sunsetHour = 18.0
        for _ in 0..<2 {
            fajrHour = sunAngleTime(angle: fajrAngle, hour: fajrHour, beforeNoon: true, jDate: jDate, lat: latitude)
            sunriseHour = sunAngleTime(angle: 0.833, hour: sunriseHour, beforeNoon: true, jDate: jDate, lat: latitude)
            sunsetHour = sunAngleTime(angle: 0.833, hour: sunsetHour, beforeNoon: false, jDate: jDate, lat: latitude)
        }

        guard sunriseHour.isFinite, sunsetHour.isFinite else { return nil } // polar day/night

        // High latitudes in summer: the sun never gets 18° below the
        // horizon. Fall back to "one seventh of the night" before sunrise.
        let night = 24 - (sunsetHour - sunriseHour)
        let seventh = sunriseHour - night / 7
        if !fajrHour.isFinite || sunriseHour - fajrHour > night / 2 {
            fajrHour = seventh
        }

        // Hours are in local solar time; convert to UTC.
        let fajrUTC = fajrHour - longitude / 15
        let sunriseUTC = sunriseHour - longitude / 15
        let sunsetUTC = sunsetHour - longitude / 15

        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        guard let midnightUTC = utc.date(from: DateComponents(year: y, month: m, day: d)) else { return nil }

        return FajrTimes(fajr: midnightUTC.addingTimeInterval(fajrUTC * 3600),
                         sunrise: midnightUTC.addingTimeInterval(sunriseUTC * 3600),
                         sunset: midnightUTC.addingTimeInterval(sunsetUTC * 3600))
    }

    // MARK: - Astronomy

    private static func sunAngleTime(angle: Double, hour: Double, beforeNoon: Bool, jDate: Double, lat: Double) -> Double {
        let jd = jDate + hour / 24
        let (decl, _) = sunPosition(jd: jd)
        let noon = midDay(jd: jd)
        let cosT = (-dsin(angle) - dsin(decl) * dsin(lat)) / (dcos(decl) * dcos(lat))
        guard cosT >= -1, cosT <= 1 else { return .nan }
        let t = darccos(cosT) / 15
        return noon + (beforeNoon ? -t : t)
    }

    private static func midDay(jd: Double) -> Double {
        let (_, eqt) = sunPosition(jd: jd)
        return fixHour(12 - eqt)
    }

    /// Returns (declination in degrees, equation of time in hours).
    private static func sunPosition(jd: Double) -> (Double, Double) {
        let d = jd - 2451545.0
        let g = fixAngle(357.529 + 0.98560028 * d)
        let q = fixAngle(280.459 + 0.98564736 * d)
        let l = fixAngle(q + 1.915 * dsin(g) + 0.020 * dsin(2 * g))
        let e = 23.439 - 0.00000036 * d
        let ra = darctan2(dcos(e) * dsin(l), dcos(l)) / 15
        let eqt = q / 15 - fixHour(ra)
        let decl = darcsin(dsin(e) * dsin(l))
        return (decl, eqt)
    }

    private static func julian(year: Int, month: Int, day: Int) -> Double {
        var y = Double(year), m = Double(month)
        if m <= 2 { y -= 1; m += 12 }
        let a = floor(y / 100)
        let b = 2 - a + floor(a / 4)
        return floor(365.25 * (y + 4716)) + floor(30.6001 * (m + 1)) + Double(day) + b - 1524.5
    }

    private static func dsin(_ d: Double) -> Double { sin(d * .pi / 180) }
    private static func dcos(_ d: Double) -> Double { cos(d * .pi / 180) }
    private static func darcsin(_ x: Double) -> Double { asin(x) * 180 / .pi }
    private static func darccos(_ x: Double) -> Double { acos(x) * 180 / .pi }
    private static func darctan2(_ y: Double, _ x: Double) -> Double { atan2(y, x) * 180 / .pi }
    private static func fixAngle(_ a: Double) -> Double { let r = a.truncatingRemainder(dividingBy: 360); return r < 0 ? r + 360 : r }
    private static func fixHour(_ h: Double) -> Double { let r = h.truncatingRemainder(dividingBy: 24); return r < 0 ? r + 24 : r }
}
