import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var engine: AlarmEngine

    var body: some View {
        NavigationStack {
            List {
                Section {
                    status
                        .listRowBackground(Color.clear)
                }

                Toggle("Alarm", isOn: $settings.alarmEnabled)
                    .tint(.indigo)
                    .onChange(of: settings.alarmEnabled) { engine.reschedule() }

                if let error = engine.lastError {
                    Text(error)
                        .font(.footnote)
                        .foregroundStyle(.orange)
                }

                NavigationLink {
                    SettingsView()
                } label: {
                    Label("Settings", systemImage: "gearshape")
                }
            }
            .navigationTitle("Fajr")
        }
    }

    @ViewBuilder
    private var status: some View {
        if !settings.hasLocation {
            Text("Set your location in Settings.")
                .foregroundStyle(.secondary)
        } else if engine.phase == .watching {
            VStack(alignment: .leading, spacing: 4) {
                Label("Watching your sleep", systemImage: "waveform.path.ecg")
                    .foregroundStyle(.indigo)
                if let plan = engine.plan {
                    Text("Alarm by \(plan.deadline.formatted(date: .omitted, time: .shortened))")
                        .font(.footnote)
                }
                if let bpm = engine.heartRate {
                    Label(engine.baselineHeartRate.map { "\(bpm) bpm · usual \($0)" } ?? "\(bpm) bpm",
                          systemImage: "heart.fill")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        } else if let plan = engine.plan, settings.alarmEnabled {
            VStack(alignment: .leading, spacing: 4) {
                Text(dayLabel(plan.windowStart))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Text("\(time(plan.windowStart))–\(time(plan.deadline))")
                    .font(.title3.bold())
                Text("Fajr \(time(plan.fajr)) · Sunrise \(time(plan.sunrise))")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        } else {
            Text(settings.alarmEnabled ? "No alarm scheduled." : "Alarm is off.")
                .foregroundStyle(.secondary)
        }
    }

    private func time(_ date: Date) -> String {
        date.formatted(date: .omitted, time: .shortened)
    }

    private func dayLabel(_ date: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(date) { return "Today" }
        if cal.isDateInTomorrow(date) { return "Tomorrow" }
        return date.formatted(.dateTime.weekday(.wide))
    }
}
