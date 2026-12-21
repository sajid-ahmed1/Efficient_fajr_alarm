import WatchKit
import CoreMotion

/// Runs the night:
/// 1. Schedules a smart alarm session to start at the beginning of the wake window.
/// 2. During the window, watches wrist movement and heart rate. Movement, or
///    a raised heart rate with a little movement, means light sleep (in deep
///    sleep you barely move and your heart rate is at its lowest), so the
///    alarm goes off then.
/// 3. If you stay still, the alarm goes off at the deadline anyway.
/// 4. The alarm only stops after you've walked a set number of steps, and
///    steps only count once the altimeter shows you've stood up.
@MainActor
final class AlarmEngine: NSObject, ObservableObject {
    static let shared = AlarmEngine()

    enum Phase: Equatable {
        case idle        // nothing scheduled (alarm off, or no location)
        case scheduled   // waiting for tonight's window
        case watching    // in the window, looking for light sleep
        case ringing     // vibrating until you walk
    }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var plan: AlarmPlan?
    @Published private(set) var steps = 0
    @Published private(set) var lastError: String?
    /// Latest and baseline heart rate while watching, for display.
    @Published private(set) var heartRate: Int?
    @Published private(set) var baselineHeartRate: Int?
    /// While ringing: whether steps are counting right now (you're standing,
    /// or there's no altimeter to check with).
    @Published private(set) var isStanding = false

    private var session: WKExtendedRuntimeSession?
    private let motion = CMMotionManager()
    private let pedometer = CMPedometer()
    private var checkTimer: Timer?
    private var hapticTimer: Timer?

    // Light-sleep detection
    private var movementTimes: [Date] = []
    /// User acceleration (gravity removed) above this, in g, counts as movement.
    private let movementThreshold = 0.02
    /// Movement samples (at 10 per second) needed within one minute to call it light sleep.
    private let movementSamplesToWake = 15
    /// Fewer movement samples are needed when heart rate is also raised.
    private let movementSamplesWithHeartRate = 5
    let heartRateMonitor = HeartRateMonitor()

    // Fallback step counter, used only if the pedometer is unavailable.
    private var fallbackSteps = 0
    private var lastPeak = Date.distantPast

    // Standing check: steps only count while you're up.
    private let standingDetector = StandingDetector()
    /// Raw step total from the pedometer (or fallback) at the last update.
    private var lastRawSteps = 0

    // MARK: - Scheduling

    /// Schedules the next night's session. Safe to call often.
    func reschedule() {
        guard phase != .watching, phase != .ringing else { return }

        // The system may have launched us for a session that is about to be
        // handed over in handle(_:). Don't cancel it by scheduling another.
        if session == nil, let saved = AlarmPlan.loadSaved(),
           Date() >= saved.windowStart.addingTimeInterval(-60),
           Date() <= saved.deadline.addingTimeInterval(5 * 60) {
            plan = saved
            return
        }

        let settings = AppSettings.shared
        guard settings.hasOnboarded, settings.alarmEnabled,
              let next = AlarmPlan.next(settings: settings) else {
            cancelScheduled()
            return
        }

        if phase == .scheduled, session != nil, plan == next { return }

        // Only one session can be scheduled at a time. Scheduling a new one
        // replaces any left over from a previous launch.
        session?.invalidate()
        let newSession = WKExtendedRuntimeSession()
        newSession.delegate = self
        newSession.start(at: next.windowStart)
        session = newSession
        plan = next
        next.save()
        lastError = nil
        phase = .scheduled
    }

    private func cancelScheduled() {
        session?.invalidate()
        session = nil
        plan = nil
        AlarmPlan.clearSaved()
        phase = .idle
    }

    /// Called from the app delegate when the system launches the app for a
    /// scheduled session.
    func adopt(_ newSession: WKExtendedRuntimeSession) {
        session = newSession
        newSession.delegate = self
        plan = AlarmPlan.loadSaved()
        if newSession.state == .running { beginWatching() }
    }

    /// Rings about 10 seconds from now so you can try the alarm.
    func startTest() {
        guard phase != .watching, phase != .ringing else { return }
        session?.invalidate()
        let now = Date()
        plan = AlarmPlan(fajr: now, sunrise: now.addingTimeInterval(3600),
                         windowStart: now, deadline: now.addingTimeInterval(10))
        let testSession = WKExtendedRuntimeSession()
        testSession.delegate = self
        session = testSession
        testSession.start()
    }

    // MARK: - Watching for light sleep

    private func beginWatching() {
        guard phase != .watching, phase != .ringing else { return }
        phase = .watching
        movementTimes = []

        heartRateMonitor.onChange = { [weak self] in
            guard let self else { return }
            self.heartRate = self.heartRateMonitor.latest.map { Int($0.rounded()) }
            self.baselineHeartRate = self.heartRateMonitor.baseline.map { Int($0.rounded()) }
            self.evaluate()
        }
        heartRateMonitor.start(windowStart: plan?.windowStart ?? Date())

        if motion.isDeviceMotionAvailable {
            motion.deviceMotionUpdateInterval = 0.1
            motion.startDeviceMotionUpdates(to: .main) { [weak self] data, _ in
                guard let a = data?.userAcceleration else { return }
                let magnitude = (a.x * a.x + a.y * a.y + a.z * a.z).squareRoot()
                MainActor.assumeIsolated { self?.handleMotion(magnitude) }
            }
        }

        checkTimer?.invalidate()
        checkTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.evaluate() }
        }
        evaluate()
    }

    private func handleMotion(_ magnitude: Double) {
        let now = Date()
        switch phase {
        case .watching:
            if magnitude > movementThreshold { movementTimes.append(now) }
        case .ringing:
            // Only used if the pedometer is unavailable: count sharp peaks
            // at a walking pace as steps.
            if magnitude > 0.25, now.timeIntervalSince(lastPeak) > 0.35 {
                lastPeak = now
                fallbackSteps += 1
                updateSteps(fallbackSteps)
            }
        default:
            break
        }
    }

    private func evaluate() {
        guard phase == .watching else { return }
        let now = Date()
        let deadline = plan?.deadline ?? now
        if now >= deadline {
            ring()
            return
        }
        movementTimes.removeAll { now.timeIntervalSince($0) > 60 }
        let moves = movementTimes.count
        if moves >= movementSamplesToWake
            || (heartRateMonitor.isElevated && moves >= movementSamplesWithHeartRate) {
            ring()
        }
    }

    // MARK: - Ringing

    private func ring() {
        guard phase != .ringing else { return }
        phase = .ringing
        checkTimer?.invalidate()
        checkTimer = nil
        heartRateMonitor.stop()
        heartRateMonitor.onChange = nil
        steps = 0
        fallbackSteps = 0
        lastRawSteps = 0
        startStandingCheck()

        if let session, session.state == .running {
            // Repeats until the session is invalidated. Haptics only make
            // a sound if the watch isn't in Silent Mode.
            session.notifyUser(hapticType: .notification) { next in
                next.pointee = .notification
                return 1.5
            }
        } else {
            startForegroundHaptics()
        }
        startStepCounting()
    }

    private func startStepCounting() {
        let usePedometer = CMPedometer.isStepCountingAvailable()
            && CMPedometer.authorizationStatus() != .denied
            && CMPedometer.authorizationStatus() != .restricted

        if usePedometer {
            pedometer.startUpdates(from: Date()) { [weak self] data, _ in
                guard let count = data?.numberOfSteps.intValue else { return }
                Task { @MainActor in self?.updateSteps(count) }
            }
        } else if !motion.isDeviceMotionActive, motion.isDeviceMotionAvailable {
            motion.deviceMotionUpdateInterval = 0.1
            motion.startDeviceMotionUpdates(to: .main) { [weak self] data, _ in
                guard let a = data?.userAcceleration else { return }
                let magnitude = (a.x * a.x + a.y * a.y + a.z * a.z).squareRoot()
                MainActor.assumeIsolated { self?.handleMotion(magnitude) }
            }
        }
    }

    private func startStandingCheck() {
        standingDetector.onChange = { [weak self] in
            guard let self else { return }
            self.isStanding = !self.standingDetector.isAvailable || self.standingDetector.isStanding
        }
        standingDetector.start()
        isStanding = !standingDetector.isAvailable
    }

    /// `rawCount` is the total since ringing began. Only the new steps taken
    /// while standing are added.
    private func updateSteps(_ rawCount: Int) {
        guard phase == .ringing else { return }
        let newSteps = max(0, rawCount - lastRawSteps)
        lastRawSteps = max(lastRawSteps, rawCount)
        guard newSteps > 0, isStanding else { return }
        steps += newSteps
        if steps >= AppSettings.shared.stepsToDismiss {
            dismiss()
        }
    }

    /// The only way the alarm stops: enough steps walked.
    private func dismiss() {
        stopSensors()
        hapticTimer?.invalidate()
        hapticTimer = nil
        WKInterfaceDevice.current().play(.success)

        let finished = session
        session = nil
        plan = nil
        AlarmPlan.clearSaved()
        phase = .idle
        finished?.invalidate()
        reschedule()
    }

    /// Backup if the session has ended: keep vibrating while the app is on screen.
    private func startForegroundHaptics() {
        hapticTimer?.invalidate()
        hapticTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { _ in
            WKInterfaceDevice.current().play(.notification)
        }
    }

    private func stopSensors() {
        motion.stopDeviceMotionUpdates()
        pedometer.stopUpdates()
        standingDetector.stop()
        standingDetector.onChange = nil
        isStanding = false
        heartRateMonitor.stop()
        heartRateMonitor.onChange = nil
        heartRate = nil
        baselineHeartRate = nil
        checkTimer?.invalidate()
        checkTimer = nil
    }

    // MARK: - Session events

    private func sessionDidInvalidate(_ ended: WKExtendedRuntimeSession,
                                      reason: WKExtendedRuntimeSessionInvalidationReason,
                                      error: Error?) {
        // Ignore sessions we replaced or finished on purpose.
        guard ended === session else { return }
        session = nil

        if reason == .error {
            lastError = error?.localizedDescription ?? "The alarm session failed."
        }

        switch phase {
        case .ringing:
            // watchOS ended the session before you walked. Keep the alarm
            // up; it vibrates whenever the app is on screen.
            startForegroundHaptics()
        case .watching:
            ring()
        case .scheduled where reason == .error:
            // Don't retry in a loop; the home screen shows the error.
            phase = .idle
        default:
            phase = .idle
            reschedule()
        }
    }
}

extension AlarmEngine: WKExtendedRuntimeSessionDelegate {
    nonisolated func extendedRuntimeSessionDidStart(_ extendedRuntimeSession: WKExtendedRuntimeSession) {
        Task { @MainActor in
            guard extendedRuntimeSession === self.session else { return }
            self.beginWatching()
        }
    }

    nonisolated func extendedRuntimeSessionWillExpire(_ extendedRuntimeSession: WKExtendedRuntimeSession) {
        Task { @MainActor in
            if self.phase == .watching { self.ring() }
        }
    }

    nonisolated func extendedRuntimeSession(_ extendedRuntimeSession: WKExtendedRuntimeSession,
                                            didInvalidateWith reason: WKExtendedRuntimeSessionInvalidationReason,
                                            error: Error?) {
        Task { @MainActor in
            self.sessionDidInvalidate(extendedRuntimeSession, reason: reason, error: error)
        }
    }
}
