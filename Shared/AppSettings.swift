import Foundation

/// How Fajr is calculated. Only the Fajr angle matters for this app.
enum CalculationMethod: String, CaseIterable, Identifiable, Codable {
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

    /// Where the method is mostly used, for the phone onboarding.
    var region: String {
        switch self {
        case .muslimWorldLeague: return "Europe, Far East, most common"
        case .isna: return "North America"
        case .egyptian: return "Africa, Middle East"
        case .ummAlQura: return "Saudi Arabia"
        case .karachi: return "Pakistan, India, Bangladesh"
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
enum WakeAnchor: String, CaseIterable, Identifiable, Codable {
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

/// The settings that sync between iPhone and Apple Watch.
struct SyncedSettings: Codable, Equatable {
    var alarmEnabled: Bool
    var method: CalculationMethod
    var anchor: WakeAnchor
    var anchorMinutes: Int
    var smartWindowMinutes: Int
    var stepsToDismiss: Int
    var latitude: Double?
    var longitude: Double?
    var placeName: String?
    var setUpOnPhone: Bool
    /// Missing when the other device has an older version of the app.
    var tahajjud: TahajjudSettings?
    var modified: Date
}

/// User settings, persisted in UserDefaults. Shared by both apps.
final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    private let defaults = UserDefaults.standard

    /// This device's own first-run flow is done. Not synced: the watch still
    /// needs its own permissions even if the phone is set up.
    @Published var hasOnboarded: Bool { didSet { defaults.set(hasOnboarded, forKey: Keys.hasOnboarded) } }

    @Published var alarmEnabled: Bool { didSet { save(alarmEnabled, Keys.alarmEnabled) } }
    @Published var method: CalculationMethod { didSet { save(method.rawValue, Keys.method) } }
    @Published var anchor: WakeAnchor { didSet { save(anchor.rawValue, Keys.anchor) } }
    /// Minutes before sunrise / after Fajr for the latest wake-up time.
    @Published var anchorMinutes: Int { didSet { save(anchorMinutes, Keys.anchorMinutes) } }
    /// How long before the latest wake-up time the watch starts looking for light sleep.
    @Published var smartWindowMinutes: Int { didSet { save(smartWindowMinutes, Keys.smartWindow) } }
    /// Steps needed to turn the alarm off.
    @Published var stepsToDismiss: Int { didSet { save(stepsToDismiss, Keys.steps) } }
    @Published var latitude: Double? { didSet { save(latitude, Keys.latitude) } }
    @Published var longitude: Double? { didSet { save(longitude, Keys.longitude) } }
    /// Town or city, for display.
    @Published var placeName: String? { didSet { save(placeName, Keys.placeName) } }
    /// The questions were answered in the iPhone app.
    @Published var setUpOnPhone: Bool { didSet { save(setUpOnPhone, Keys.setUpOnPhone) } }

    /// The optional second alarm, earlier in the night.
    @Published var tahajjud: TahajjudSettings {
        didSet { save(try? JSONEncoder().encode(tahajjud), Keys.tahajjud) }
    }

    /// When a synced setting last changed on this device, or the time of
    /// the newer copy received from the other device.
    private(set) var lastModified: Date

    /// Called after a synced setting changes on this device (not when a copy
    /// from the other device is applied). SettingsSync uses it to send.
    var onLocalChange: (() -> Void)?
    private var isApplying = false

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
        placeName = defaults.string(forKey: Keys.placeName)
        setUpOnPhone = defaults.bool(forKey: Keys.setUpOnPhone)
        tahajjud = defaults.data(forKey: Keys.tahajjud)
            .flatMap { try? JSONDecoder().decode(TahajjudSettings.self, from: $0) } ?? TahajjudSettings()
        lastModified = defaults.object(forKey: Keys.modified) as? Date ?? .distantPast
    }

    var hasLocation: Bool { latitude != nil && longitude != nil }

    // MARK: Sync

    var snapshot: SyncedSettings {
        SyncedSettings(alarmEnabled: alarmEnabled, method: method, anchor: anchor,
                       anchorMinutes: anchorMinutes, smartWindowMinutes: smartWindowMinutes,
                       stepsToDismiss: stepsToDismiss, latitude: latitude, longitude: longitude,
                       placeName: placeName, setUpOnPhone: setUpOnPhone,
                       tahajjud: tahajjud, modified: lastModified)
    }

    /// Takes the other device's settings if they're newer. Returns true if applied.
    @discardableResult
    func apply(_ other: SyncedSettings) -> Bool {
        guard other.modified > lastModified else { return false }
        isApplying = true
        defer { isApplying = false }
        alarmEnabled = other.alarmEnabled
        method = other.method
        anchor = other.anchor
        anchorMinutes = other.anchorMinutes
        smartWindowMinutes = other.smartWindowMinutes
        stepsToDismiss = other.stepsToDismiss
        latitude = other.latitude
        longitude = other.longitude
        placeName = other.placeName
        setUpOnPhone = other.setUpOnPhone
        if let t = other.tahajjud { tahajjud = t }
        lastModified = other.modified
        defaults.set(lastModified, forKey: Keys.modified)
        return true
    }

    private func save(_ value: Any?, _ key: String) {
        defaults.set(value, forKey: key)
        guard !isApplying else { return }
        lastModified = Date()
        defaults.set(lastModified, forKey: Keys.modified)
        onLocalChange?()
    }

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
        static let placeName = "placeName"
        static let setUpOnPhone = "setUpOnPhone"
        static let tahajjud = "tahajjud"
        static let modified = "settingsModified"
    }
}
