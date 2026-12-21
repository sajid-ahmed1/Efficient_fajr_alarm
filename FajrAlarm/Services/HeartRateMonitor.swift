import HealthKit

/// Heart rate as a second light-sleep signal.
///
/// Heart rate is lowest and steadiest in deep sleep and rises in light and
/// REM sleep. We take your typical heart rate from the hours before the
/// window as a baseline, then watch for readings above it.
///
/// The watch decides how often it measures heart rate overnight (often every
/// few minutes), so this backs up the motion signal rather than replacing it.
@MainActor
final class HeartRateMonitor {
    private let store = HKHealthStore()
    private let heartRateType = HKQuantityType(.heartRate)
    private let bpmUnit = HKUnit.count().unitDivided(by: .minute())
    private var liveQuery: HKAnchoredObjectQuery?

    /// Median heart rate in the hours before the window.
    private(set) var baseline: Double?
    private(set) var latest: Double?
    private var latestDate: Date?

    /// Called whenever `baseline` or `latest` changes.
    var onChange: (() -> Void)?

    static var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    func requestAuthorization() async {
        guard Self.isAvailable else { return }
        try? await store.requestAuthorization(toShare: [], read: [heartRateType])
    }

    /// True if the newest reading is recent and clearly above the baseline.
    var isElevated: Bool {
        guard let baseline, let latest, let latestDate,
              Date().timeIntervalSince(latestDate) < 10 * 60 else { return false }
        return latest >= baseline + max(4, baseline * 0.08)
    }

    func start(windowStart: Date) {
        guard Self.isAvailable else { return }
        stop()
        loadBaseline(before: windowStart)
        startLiveUpdates(from: windowStart.addingTimeInterval(-10 * 60))
    }

    func stop() {
        if let liveQuery { store.stop(liveQuery) }
        liveQuery = nil
        baseline = nil
        latest = nil
        latestDate = nil
    }

    private func loadBaseline(before windowStart: Date) {
        let predicate = HKQuery.predicateForSamples(withStart: windowStart.addingTimeInterval(-4 * 3600),
                                                    end: windowStart)
        let query = HKSampleQuery(sampleType: heartRateType, predicate: predicate,
                                  limit: HKObjectQueryNoLimit, sortDescriptors: nil) { [weak self] _, samples, _ in
            let values = (samples as? [HKQuantitySample])?.map {
                $0.quantity.doubleValue(for: HKUnit.count().unitDivided(by: .minute()))
            } ?? []
            Task { @MainActor in
                guard let self, values.count >= 3 else { return }
                let sorted = values.sorted()
                self.baseline = sorted[sorted.count / 2]
                self.onChange?()
            }
        }
        store.execute(query)
    }

    private func startLiveUpdates(from start: Date) {
        let predicate = HKQuery.predicateForSamples(withStart: start, end: nil)
        let handler: (HKAnchoredObjectQuery, [HKSample]?, [HKDeletedObject]?, HKQueryAnchor?, Error?) -> Void = { [weak self] _, samples, _, _, _ in
            guard let newest = (samples as? [HKQuantitySample])?.max(by: { $0.endDate < $1.endDate }) else { return }
            let bpm = newest.quantity.doubleValue(for: HKUnit.count().unitDivided(by: .minute()))
            let date = newest.endDate
            Task { @MainActor in
                guard let self else { return }
                if let current = self.latestDate, current >= date { return }
                self.latest = bpm
                self.latestDate = date
                self.onChange?()
            }
        }
        let query = HKAnchoredObjectQuery(type: heartRateType, predicate: predicate, anchor: nil,
                                          limit: HKObjectQueryNoLimit, resultsHandler: handler)
        query.updateHandler = handler
        liveQuery = query
        store.execute(query)
    }
}
