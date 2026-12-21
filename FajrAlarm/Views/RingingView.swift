import SwiftUI

struct RingingView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var engine: AlarmEngine

    private var progress: Double {
        min(1, Double(engine.steps) / Double(max(1, settings.stepsToDismiss)))
    }

    var body: some View {
        VStack(spacing: 8) {
            Text("Time for \(engine.kind.name)")
                .font(Theme.display(20))

            ZStack {
                Circle()
                    .stroke(Color.white.opacity(0.12), lineWidth: 14)
                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(Theme.coral, style: StrokeStyle(lineWidth: 14, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.spring, value: progress)
                VStack(spacing: 0) {
                    Text("\(engine.steps)")
                        .font(Theme.display(engine.kind == .tahajjud ? 30 : 44))
                        .contentTransition(.numericText())
                    Text("of \(settings.stepsToDismiss) steps")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.secondary)
                }
            }
            .frame(width: engine.kind == .tahajjud ? 88 : 120, height: engine.kind == .tahajjud ? 88 : 120)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(engine.steps) of \(settings.stepsToDismiss) steps walked")

            Label(engine.isStanding ? "Keep walking" : "Stand up first",
                  systemImage: engine.isStanding ? "figure.walk" : "arrow.up")
                .font(.system(size: 14, weight: .semibold))
                .labelStyle(PopLabelStyle(iconColor: engine.isStanding ? Theme.mint : Theme.coral))
                .contentTransition(.opacity)
                .animation(.easeInOut, value: engine.isStanding)

            if engine.kind == .tahajjud {
                Button("Not tonight") { engine.endTahajjud() }
                    .buttonStyle(PopButtonStyle(color: Theme.violet, height: 34, fontSize: 14))
            }
        }
    }
}

private struct PopLabelStyle: LabelStyle {
    let iconColor: Color
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 5) {
            configuration.icon.foregroundStyle(iconColor)
            configuration.title
        }
    }
}
