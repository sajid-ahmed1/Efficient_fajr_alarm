import Foundation

/// How Fajr is calculated. Only the Fajr angle matters for this app.
enum CalculationMethod: String, CaseIterable, Identifiable {
    case muslimWorldLeague
    case isna
    case egyptian
    case ummAlQura
    case karachi

    var id: String { rawValue }

    var name: String {
        switch self {
        case .muslimWorldLeague: return "Muslim World League"
        case .isna: return "ISNA"
        case .egyptian: return "Egyptian"
        case .ummAlQura: return "Umm al-Qura"
        case .karachi: return "Karachi"
        }
    }

    /// Sun depression angle below the horizon at Fajr, in degrees.
    var fajrAngle: Double {
        switch self {
        case .muslimWorldLeague: return 18
        case .isna: return 15
        case .egyptian: return 19.5
        case .ummAlQura: return 18.5
        case .karachi: return 18
        }
    }
}

/// What the latest wake-up time is measured from.
enum WakeAnchor: String, CaseIterable, Identifiable {
    /// Wake by N minutes before sunrise (the later part of Fajr).
    case beforeSunrise
    /// Wake by N minutes after Fajr begins.
    case afterFajr

    var id: String { rawValue }

    var name: String {
        switch self {
        case .beforeSunrise: return "Before sunrise"
        case .afterFajr: return "After Fajr starts"
        }
    }
}

/// User settings, persisted in UserDefaults.
final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    private let defaults = UserDefaults.standard

    @Published var hasOnboarded: Bool { didSet { defaults.set(hasOnboarded, forKey: Keys.hasOnboarded) } }
    @Published var alarmEnabled: Bool { didSet { defaults.set(alarmEnabled, forKey: Keys.alarmEnabled) } }
    @Published var method: CalculationMethod { didSet { defaults.set(method.rawValue, forKey: Keys.method) } }
    @Published var anchor: WakeAnchor { didSet { defaults.set(anchor.rawValue, forKey: Keys.anchor) } }
    /// Minutes before sunrise / after Fajr for the latest wake-up time.
    @Published var anchorMinutes: Int { didSet { defaults.set(anchorMinutes, forKey: Keys.anchorMinutes) } }
    /// How long before the latest wake-up time the watch starts looking for light sleep.
    @Published var smartWindowMinutes: Int { didSet { defaults.set(smartWindowMinutes, forKey: Keys.smartWindow) } }
    /// Steps needed to turn the alarm off.
    @Published var stepsToDismiss: Int { didSet { defaults.set(stepsToDismiss, forKey: Keys.steps) } }
    @Published var latitude: Double? { didSet { defaults.set(latitude, forKey: Keys.latitude) } }
    @Published var longitude: Double? { didSet { defaults.set(longitude, forKey: Keys.longitude) } }

    /// watchOS ends a smart alarm session after 30 minutes. Keep 5 of
    /// those for ringing, so the smart window can be at most 25.
    static let maxSmartWindow = 25

    private init() {
        hasOnboarded = defaults.bool(forKey: Keys.hasOnboarded)
        alarmEnabled = defaults.object(forKey: Keys.alarmEnabled) as? Bool ?? true
        method = CalculationMethod(rawValue: defaults.string(forKey: Keys.method) ?? "") ?? .muslimWorldLeague
        anchor = WakeAnchor(rawValue: defaults.string(forKey: Keys.anchor) ?? "") ?? .beforeSunrise
        anchorMinutes = defaults.object(forKey: Keys.anchorMinutes) as? Int ?? 30
        smartWindowMinutes = defaults.object(forKey: Keys.smartWindow) as? Int ?? 20
        stepsToDismiss = defaults.object(forKey: Keys.steps) as? Int ?? 15
        latitude = defaults.object(forKey: Keys.latitude) as? Double
        longitude = defaults.object(forKey: Keys.longitude) as? Double
    }

    var hasLocation: Bool { latitude != nil && longitude != nil }

    private enum Keys {
        static let hasOnboarded = "hasOnboarded"
        static let alarmEnabled = "alarmEnabled"
        static let method = "method"
        static let anchor = "anchor"
        static let anchorMinutes = "anchorMinutes"
        static let smartWindow = "smartWindowMinutes"
        static let steps = "stepsToDismiss"
        static let latitude = "latitude"
        static let longitude = "longitude"
    }
}
