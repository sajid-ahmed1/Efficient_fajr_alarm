import SwiftUI

/// Shown if you look at the watch while it rings. You don't have to: getting
/// up turns the alarm off either way.
struct RingingView: View {
    @EnvironmentObject private var engine: AlarmEngine

    private var progress: Double {
        1 - Double(engine.secondsLeft) / UprightTracker.secondsNeeded
    }

    var body: some View {
        VStack(spacing: 8) {
            Text(engine.isTest ? "Test alarm" : "Time for \(engine.kind.name)")
                .font(Theme.display(17))
                .lineLimit(1)
                .minimumScaleFactor(0.7)

            ZStack {
                Circle()
                    .stroke(Color.white.opacity(0.12), lineWidth: 9)
                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(engine.isUp ? Theme.mint : Theme.coral,
                            style: StrokeStyle(lineWidth: 9, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.linear(duration: 0.5), value: progress)
                Text("\(engine.secondsLeft)")
                    .font(Theme.display(38))
                    .contentTransition(.numericText())
                    .animation(.default, value: engine.secondsLeft)
            }
            .frame(minWidth: 60, maxWidth: 92, minHeight: 60, maxHeight: 92)
            .padding(5)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(engine.secondsLeft) seconds left")

            Text(engine.isUp ? "Stay up" : "Get up to turn it off")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(engine.isUp ? Theme.mint : Theme.secondary)

            Button("Stop") { engine.stopAlarm() }
                .buttonStyle(PopButtonStyle(height: 32, fontSize: 14))
                .padding(.horizontal, 24)
        }
    }
}
