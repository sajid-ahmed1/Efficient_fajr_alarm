import CoreMotion

/// Feeds the watch's sensors to `UprightTracker` to tell when you've been up
/// for 5 seconds. You don't need to look at the watch.
///
/// The altimeter starts before the alarm rings, so the height of your wrist in
/// bed is known even if you get up the moment it goes off.
@MainActor
final class StandingDetector {
    private(set) var tracker = UprightTracker()
    /// Called as the count changes while ringing.
    var onChange: (() -> Void)?

    private let altimeter = CMAltimeter()
    private let pedometer = CMPedometer()
    private var timer: Timer?
    private var lastTick = Date()
    private var isCounting = false

    /// Altimeter readings from before the alarm, about one a second. Only the
    /// last two minutes, since air pressure drifts overnight.
    private var restingHeights: [Double] = []
    private let restingLimit = 120
    /// The barometer is noisy (about ±10 cm), so readings are averaged.
    private var recentHeights: [Double] = []
    /// Height of your wrist in bed.
    private var baseline: Double?

    private var lastStepTotal = 0
    private var usesPedometer = false
    private var lastPeak = Date.distantPast

    /// Starts learning the height of your wrist in bed.
    func prepare() {
        stop()
        let status = CMAltimeter.authorizationStatus()
        guard CMAltimeter.isRelativeAltitudeAvailable(), status != .denied, status != .restricted else { return }
        altimeter.startRelativeAltitudeUpdates(to: .main) { [weak self] data, _ in
            guard let metres = data?.relativeAltitude.doubleValue else { return }
            MainActor.assumeIsolated { self?.addHeight(metres) }
        }
    }

    /// The alarm is ringing: start counting time spent up.
    func startCounting() {
        guard !isCounting else { return }
        isCounting = true
        tracker = UprightTracker()
        if !restingHeights.isEmpty {
            baseline = restingHeights.sorted()[restingHeights.count / 2]
        }

        lastStepTotal = 0
        let status = CMPedometer.authorizationStatus()
        usesPedometer = CMPedometer.isStepCountingAvailable() && status != .denied && status != .restricted
        if usesPedometer {
            pedometer.startUpdates(from: Date()) { [weak self] data, _ in
                guard let total = data?.numberOfSteps.intValue else { return }
                Task { @MainActor in self?.updateSteps(total) }
            }
        }

        lastTick = Date()
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
    }

    func stop() {
        altimeter.stopRelativeAltitudeUpdates()
        pedometer.stopUpdates()
        timer?.invalidate()
        timer = nil
        isCounting = false
        restingHeights = []
        recentHeights = []
        baseline = nil
        tracker = UprightTracker()
    }

    /// `acceleration` is without gravity, in g.
    func addMotion(alongForearm gravity: Double, acceleration: Double) {
        guard isCounting else { return }
        tracker.addGravity(alongForearm: gravity)
        // No pedometer: count sharp peaks at a walking pace as steps.
        let now = Date()
        if !usesPedometer, acceleration > 0.25, now.timeIntervalSince(lastPeak) > 0.35 {
            lastPeak = now
            tracker.addSteps(1)
        }
    }

    private func addHeight(_ metres: Double) {
        guard isCounting else {
            restingHeights.append(metres)
            if restingHeights.count > restingLimit { restingHeights.removeFirst() }
            return
        }
        // No readings before the alarm: use the first one.
        let base = baseline ?? metres
        baseline = base
        recentHeights.append(metres)
        if recentHeights.count > 3 { recentHeights.removeFirst() }
        tracker.height = recentHeights.reduce(0, +) / Double(recentHeights.count) - base
    }

    private func updateSteps(_ total: Int) {
        guard isCounting else { return }
        tracker.addSteps(total - lastStepTotal)
        lastStepTotal = max(lastStepTotal, total)
        onChange?()
    }

    private func tick() {
        let now = Date()
        // Capped, in case the app was paused in between.
        tracker.advance(by: min(1, now.timeIntervalSince(lastTick)))
        lastTick = now
        onChange?()
    }
}
