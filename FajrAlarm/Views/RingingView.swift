import SwiftUI

struct RingingView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var engine: AlarmEngine

    var body: some View {
        VStack(spacing: 8) {
            Text("Time for Fajr")
                .font(.headline)
            Gauge(value: Double(min(engine.steps, settings.stepsToDismiss)),
                  in: 0...Double(settings.stepsToDismiss)) {
                Image(systemName: "figure.walk")
            } currentValueLabel: {
                Text("\(engine.steps)")
            }
            .gaugeStyle(.accessoryCircularCapacity)
            .tint(.indigo)
            .scaleEffect(1.4)
            .padding(.vertical, 12)
            Text("Stand up and walk \(settings.stepsToDismiss) steps")
                .font(.footnote)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
        }
    }
}
