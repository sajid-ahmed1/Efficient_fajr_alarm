import Foundation

/// Decides whether you're up, and counts 5 seconds of it. No sensors in here,
/// so it can be tested on its own. `StandingDetector` feeds it.
///
/// You count as up while any of these is true:
/// - You're walking.
/// - Your arm hangs down and your wrist is a little higher than it was in bed.
///   Standing with your arm by your side only raises it about 25 cm.
/// - Your wrist is much higher than it was in bed, however you hold it.
/// - Your wrist is far below the bed, so you've gone downstairs.
struct UprightTracker {
    /// Seconds of being up that turn the alarm off.
    static let secondsNeeded: Double = 5

    /// Seconds of being up so far.
    private(set) var seconds: Double = 0
    private(set) var isUp = false
    var isComplete: Bool { seconds >= Self.secondsNeeded }

    /// Metres above where the wrist was in bed. Nil without an altimeter.
    var height: Double?

    private let armDownHeight = 0.15
    private let raisedHeight = 0.5
    private let downstairsHeight = -1.5
    /// How much of gravity runs along the forearm when the arm hangs down.
    private let armDownGravity = 0.8
    /// The pedometer reports late and in batches, so each step counts for the
    /// time it took if we hadn't already noticed you were up.
    private let secondsPerStep = 0.6
    /// Steps this recent mean you're still walking.
    private let walkingMemory: TimeInterval = 3
    /// Being down for longer than this starts the count again.
    private let gapAllowed: TimeInterval = 2

    private var forearmGravity: Double = 0
    private var sinceStep: TimeInterval = .infinity
    private var downFor: TimeInterval = 0

    /// Gravity along the forearm, from -1 to 1. Either end can point at the
    /// floor, depending on which wrist and which way round the watch is worn.
    mutating func addGravity(alongForearm g: Double) {
        forearmGravity += 0.2 * (abs(g) - forearmGravity)
    }

    mutating func addSteps(_ count: Int) {
        guard count > 0 else { return }
        if !isUp { seconds = min(Self.secondsNeeded, seconds + Double(count) * secondsPerStep) }
        sinceStep = 0
        isUp = true
        downFor = 0
    }

    /// Call a few times a second.
    mutating func advance(by dt: TimeInterval) {
        sinceStep += dt
        isUp = sinceStep <= walkingMemory || isRaised
        if isUp {
            downFor = 0
            seconds = min(Self.secondsNeeded, seconds + dt)
        } else {
            downFor += dt
            if downFor > gapAllowed { seconds = 0 }
        }
    }

    private var isRaised: Bool {
        // Without a height, an arm hanging off the bed would look the same.
        guard let height else { return false }
        return height >= raisedHeight
            || height <= downstairsHeight
            || (height >= armDownHeight && forearmGravity >= armDownGravity)
    }
}
