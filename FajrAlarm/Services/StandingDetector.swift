import CoreMotion

/// Uses the barometric altimeter to tell whether you've stood up.
///
/// When the alarm starts you're lying down, so that height is zero. Standing
/// up raises your wrist by roughly half a metre to a metre. Sitting up in bed
/// raises it much less, so swinging your arm while sitting doesn't count.
///
/// The barometer is noisy (about ±10 cm), so readings are averaged and the
/// thresholds have a gap between them so the state doesn't flicker.
@MainActor
final class StandingDetector {
    private let altimeter = CMAltimeter()
    private var readings: [Double] = []

    /// False if there's no altimeter or no permission. Then steps count anyway.
    private(set) var isAvailable = false
    private(set) var isStanding = false
    /// Metres above where you were lying, averaged.
    private(set) var height: Double = 0

    var onChange: (() -> Void)?

    /// Rise needed to count as standing.
    private let standUpHeight = 0.4
    /// Once standing, you're only back down below this.
    private let sitDownHeight = 0.25
    /// Far below where you were lying: you walked downstairs, so you're up.
    private let downstairsHeight = -1.5

    func start() {
        stop()
        readings = []
        height = 0
        isStanding = false
        let status = CMAltimeter.authorizationStatus()
        isAvailable = CMAltimeter.isRelativeAltitudeAvailable() && status != .denied && status != .restricted
        guard isAvailable else { return }

        altimeter.startRelativeAltitudeUpdates(to: .main) { [weak self] data, error in
            MainActor.assumeIsolated {
                guard let self else { return }
                if error != nil {
                    // Can't read height: fall back to counting all steps.
                    self.isAvailable = false
                    self.onChange?()
                    return
                }
                if let metres = data?.relativeAltitude.doubleValue {
                    self.add(metres)
                }
            }
        }
    }

    func stop() {
        altimeter.stopRelativeAltitudeUpdates()
    }

    private func add(_ metres: Double) {
        readings.append(metres)
        if readings.count > 3 { readings.removeFirst() }
        height = readings.reduce(0, +) / Double(readings.count)

        let threshold = isStanding ? sitDownHeight : standUpHeight
        let standing = height >= threshold || height <= downstairsHeight
        if standing != isStanding {
            isStanding = standing
        }
        onChange?()
    }
}
