import WatchKit
import CoreMotion

/// Runs the night:
/// 1. Schedules a smart alarm session to start at the beginning of the wake window.
/// 2. During the window, watches wrist movement and heart rate. Movement, or
///    a raised heart rate with a little movement, means light sleep (in deep
///    sleep you barely move and your heart rate is at its lowest), so the
///    alarm goes off then.
/// 3. If you stay still, the alarm goes off at the deadline anyway.
/// 4. The alarm stops by itself once you've been up for 5 seconds, standing or
///    walking, or when you press Stop.
///
/// Tahajjud nights have two alarms. watchOS allows one scheduled session at a
/// time, so Fajr is scheduled when the Tahajjud alarm ends. That only works
/// while the app is on screen, so FajrBackup covers Fajr if it can't be.
/// Tahajjud is gentler: slower taps, and it gives up after a few minutes.
@MainActor
final class AlarmEngine: NSObject, ObservableObject {
    static let shared = AlarmEngine()

    enum Phase: Equatable {
        case idle        // nothing scheduled (alarm off, or no location)
        case scheduled   // waiting for tonight's window
        case watching    // in the window, looking for light sleep
        case ringing     // vibrating until you're up
        case finished    // you're up, but the session can't be closed until the app is on screen
    }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var plan: AlarmPlan?
    @Published private(set) var lastError: String?
    /// Latest and baseline heart rate while watching, for display.
    @Published private(set) var heartRate: Int?
    @Published private(set) var baselineHeartRate: Int?
    /// While ringing: whole seconds of being up still needed.
    @Published private(set) var secondsLeft = Int(UprightTracker.secondsNeeded)
    /// While ringing: whether you're up right now.
    @Published private(set) var isUp = false

    private var session: WKExtendedRuntimeSession?
    private let motion = CMMotionManager()
    private var checkTimer: Timer?
    private var hapticTimer: Timer?
    /// Ends a Tahajjud alarm nobody answered.
    private var giveUpTimer: Timer?
    private var ringingSince: Date?
    /// Rings the test even if watchOS doesn't start its session.
    private var testTimer: Timer?
    private var quiet = QuietSwitch()

    var isTest: Bool { plan?.isTest ?? false }
    private var isActive: Bool { WKApplication.shared().applicationState == .active }

    var kind: AlarmKind { plan?.kind ?? .fajr }

    // Light-sleep detection
    private var movementTimes: [Date] = []
    /// User acceleration (gravity removed) above this, in g, counts as movement.
    private let movementThreshold = 0.02
    /// Movement samples (at 10 per second) needed within one minute to call it light sleep.
    private let movementSamplesToWake = 15
    /// Fewer movement samples are needed when heart rate is also raised.
    private let movementSamplesWithHeartRate = 5
    let heartRateMonitor = HeartRateMonitor()

    private let standingDetector = StandingDetector()

    // MARK: - Scheduling

    /// Schedules the next night's session. Safe to call often.
    /// `becameActive` is true when the app has just come on screen.
    func reschedule(becameActive: Bool = false) {
        let isActive = becameActive || self.isActive
        // You got up without looking at the watch. Now the alarm can be
        // closed and the next one set.
        if phase == .finished {
            if isActive { finish(becameActive: becameActive) }
            return
        }
        // Left over from this morning.
        if phase == .ringing, let plan, Date() > plan.sunrise {
            finish(becameActive: becameActive)
            return
        }
        // The app may have been asleep when an unanswered Tahajjud alarm
        // should have ended.
        if phase == .ringing, kind == .tahajjud, let since = ringingSince,
           Date().timeIntervalSince(since) > TahajjudSettings.ringLimit {
            stopAlarm()
            return
        }
        guard phase != .watching, phase != .ringing else { return }
        // Leave a test alone until it has rung.
        if isTest, phase == .scheduled, let plan, Date() < plan.deadline.addingTimeInterval(60) { return }

        // The system may have launched us for a session that is about to be
        // handed over in handle(_:). Don't cancel it by scheduling another.
        if session == nil, let saved = AlarmPlan.loadSaved(), !saved.isTest,
           Date() >= saved.windowStart.addingTimeInterval(-60),
           Date() <= saved.deadline.addingTimeInterval(5 * 60) {
            plan = saved
            return
        }

        let settings = AppSettings.shared
        guard settings.hasOnboarded, settings.alarmEnabled,
              let next = AlarmPlan.next(settings: settings) else {
            cancelScheduled()
            FajrBackup.clear()
            AlarmReminder.clear()
            return
        }

        FajrBackup.update(settings: settings)

        if phase == .scheduled, session != nil, plan == next { return }

        // watchOS only schedules sessions while the app is on screen. If
        // settings arrive from the iPhone in the background, keep any alarm
        // we have; this runs again when the app is next opened.
        guard isActive else { return }

        // Only one session can be scheduled at a time. Scheduling a new one
        // replaces any left over from a previous launch.
        session?.invalidate()
        let newSession = WKExtendedRuntimeSession()
        newSession.delegate = self
        newSession.start(at: next.windowStart)
        session = newSession
        plan = next
        next.save()
        AlarmReminder.alarmSet(next)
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

    /// Rings about 10 seconds from now so you can try the alarm. It's a real
    /// scheduled session: watchOS doesn't allow a smart alarm to start
    /// straight away, and this way it also works with your wrist down.
    func startTest() {
        guard phase == .idle || phase == .scheduled, !isTest else { return }
        session?.invalidate()
        let now = Date()
        // Starts 5 seconds early to learn how high your wrist is.
        let test = AlarmPlan(isTest: true, fajr: now, sunrise: now.addingTimeInterval(3600),
                             windowStart: now.addingTimeInterval(5), deadline: now.addingTimeInterval(10))
        let testSession = WKExtendedRuntimeSession()
        testSession.delegate = self
        testSession.start(at: test.windowStart)
        session = testSession
        plan = test
        test.save()
        lastError = nil
        phase = .scheduled

        testTimer?.invalidate()
        testTimer = Timer.scheduledTimer(withTimeInterval: 13, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.isTest, self.phase == .scheduled, self.isActive else { return }
                self.ring()
            }
        }
    }

    // MARK: - Watching for light sleep

    private func beginWatching() {
        guard phase != .watching, phase != .ringing else { return }
        phase = .watching
        movementTimes = []
        standingDetector.prepare()

        heartRateMonitor.onChange = { [weak self] in
            guard let self else { return }
            self.heartRate = self.heartRateMonitor.latest.map { Int($0.rounded()) }
            self.baselineHeartRate = self.heartRateMonitor.baseline.map { Int($0.rounded()) }
            self.evaluate()
        }
        heartRateMonitor.start(windowStart: plan?.windowStart ?? Date())

        startMotion()

        checkTimer?.invalidate()
        checkTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.evaluate() }
        }
        evaluate()
    }

    private func startMotion() {
        guard motion.isDeviceMotionAvailable, !motion.isDeviceMotionActive else { return }
        motion.deviceMotionUpdateInterval = 0.1
        motion.startDeviceMotionUpdates(to: .main) { [weak self] data, _ in
            guard let data else { return }
            let a = data.userAcceleration
            let magnitude = (a.x * a.x + a.y * a.y + a.z * a.z).squareRoot()
            // The watch's x axis runs along your forearm.
            let gravity = data.gravity.x
            MainActor.assumeIsolated { self?.handleMotion(magnitude, gravityAlongForearm: gravity) }
        }
    }

    private func handleMotion(_ magnitude: Double, gravityAlongForearm: Double) {
        switch phase {
        case .watching:
            if magnitude > movementThreshold { movementTimes.append(Date()) }
        case .ringing:
            standingDetector.addMotion(alongForearm: gravityAlongForearm, acceleration: magnitude)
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
        // The test always rings on time.
        if isTest { return }
        movementTimes.removeAll { now.timeIntervalSince($0) > 60 }
        let moves = movementTimes.count
        if moves >= movementSamplesToWake
            || (heartRateMonitor.isElevated && moves >= movementSamplesWithHeartRate) {
            ring()
        }
    }

    // MARK: - Ringing

    private func ring() {
        guard phase != .ringing, phase != .finished else { return }
        phase = .ringing
        ringingSince = Date()
        if kind == .fajr {
            if !isTest { FajrBackup.clear() }
        } else {
            giveUpTimer?.invalidate()
            giveUpTimer = Timer.scheduledTimer(withTimeInterval: TahajjudSettings.ringLimit, repeats: false) { [weak self] _ in
                MainActor.assumeIsolated { self?.stopAlarm() }
            }
        }
        checkTimer?.invalidate()
        checkTimer = nil
        heartRateMonitor.stop()
        heartRateMonitor.onChange = nil
        startMotion()
        startStandingCheck()

        if let session, session.state == .running {
            quiet = QuietSwitch()
            // Repeats until the session is invalidated. Haptics only make
            // a sound if the watch isn't in Silent Mode.
            session.notifyUser(hapticType: .notification,
                               repeatHandler: Self.repeatHandler(interval: hapticInterval, quiet: quiet))
        } else {
            startForegroundHaptics()
        }
    }

    /// The system calls this for each tap, off the main thread.
    ///
    /// watchOS ignores `invalidate()` on a scheduled session unless the app is
    /// on screen, so when you get up without looking, this is the only way to
    /// stop the vibration: the lightest tap at the longest interval allowed.
    nonisolated private static func repeatHandler(interval: TimeInterval, quiet: QuietSwitch)
        -> (UnsafeMutablePointer<WKHapticType>) -> TimeInterval {
        { next in
            next.pointee = quiet.isOn ? .click : .notification
            return quiet.isOn ? 60 : interval
        }
    }

    /// Tahajjud taps more slowly.
    private var hapticInterval: TimeInterval { kind == .tahajjud ? 4 : 1.5 }

    private func startStandingCheck() {
        secondsLeft = Int(UprightTracker.secondsNeeded)
        isUp = false
        standingDetector.onChange = { [weak self] in
            guard let self, self.phase == .ringing else { return }
            let tracker = self.standingDetector.tracker
            let left = Int((UprightTracker.secondsNeeded - tracker.seconds).rounded(.up))
            if left != self.secondsLeft { self.secondsLeft = left }
            if tracker.isUp != self.isUp { self.isUp = tracker.isUp }
            if tracker.isComplete {
                WKInterfaceDevice.current().play(.success)
                self.stopAlarm()
            }
        }
        standingDetector.startCounting()
    }

    /// You're up, you pressed Stop, or nobody answered Tahajjud.
    func stopAlarm() {
        guard phase == .ringing else { return }
        if !isTest, let plan, plan.kind == .fajr {
            SettingsSync.shared.sendFajrDone(sunrise: plan.sunrise)
        }
        if isActive || session == nil {
            finish()
            return
        }
        // Not on screen, so watchOS won't let us close the session yet.
        // Go quiet, and close it when the app is next opened.
        quiet.turnOn()
        stopRinging()
        phase = .finished
        AlarmReminder.alarmEnded()
    }

    private func stopRinging() {
        stopSensors()
        giveUpTimer?.invalidate()
        giveUpTimer = nil
        testTimer?.invalidate()
        testTimer = nil
        ringingSince = nil
        hapticTimer?.invalidate()
        hapticTimer = nil
    }

    /// Clears the finished alarm and schedules the next one.
    private func finish(becameActive: Bool = false) {
        // Already reminded when it went quiet.
        let needsReminder = phase != .finished
        stopRinging()
        quiet.turnOn()
        let finished = session
        session = nil
        plan = nil
        AlarmPlan.clearSaved()
        phase = .idle
        finished?.invalidate()
        if needsReminder, !becameActive, !isActive { AlarmReminder.alarmEnded() }
        reschedule(becameActive: becameActive)
    }

    /// Backup if the session has ended: keep vibrating while the app is on screen.
    private func startForegroundHaptics() {
        hapticTimer?.invalidate()
        hapticTimer = Timer.scheduledTimer(withTimeInterval: hapticInterval, repeats: true) { _ in
            WKInterfaceDevice.current().play(.notification)
        }
    }

    private func stopSensors() {
        motion.stopDeviceMotionUpdates()
        standingDetector.stop()
        standingDetector.onChange = nil
        isUp = false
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
        case .finished:
            finish()
        case .ringing where reason == .none || kind == .tahajjud:
            // Stop was pressed on the system alert, or Tahajjud ran out of time.
            stopAlarm()
        case .ringing:
            // watchOS ended the session before you got up. Keep the alarm
            // on; it vibrates whenever the app is on screen.
            startForegroundHaptics()
        case .watching:
            ring()
        case .scheduled where isTest && isActive:
            // watchOS wouldn't run the test session. Ring in the app instead.
            ring()
        case .scheduled where reason == .error:
            // Don't retry in a loop. Opening the app tries again, and the
            // home screen shows the error.
            plan = nil
            AlarmPlan.clearSaved()
            phase = .idle
        default:
            phase = .idle
            reschedule()
        }
    }
}

/// Tells the repeating haptic, which runs off the main thread, to go quiet.
private final class QuietSwitch: @unchecked Sendable {
    private let lock = NSLock()
    private var on = false
    var isOn: Bool { lock.withLock { on } }
    func turnOn() { lock.withLock { on = true } }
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
