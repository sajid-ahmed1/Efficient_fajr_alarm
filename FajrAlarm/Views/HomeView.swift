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
                    .font(.system(size: 14, weight: .semibold))
                    .tint(Theme.mint)
                    .onChange(of: settings.alarmEnabled) { engine.reschedule() }

                if let error = engine.lastError {
                    Text(error)
                        .font(.footnote)
                        .foregroundStyle(.orange)
                }

                NavigationLink {
                    SettingsView()
                } label: {
                    Label {
                        Text("Settings").font(.system(size: 14, weight: .semibold))
                    } icon: {
                        Image(systemName: "gearshape.fill").foregroundStyle(Theme.violet)
                    }
                }
            }
            .environment(\.defaultMinListRowHeight, 36)
            .navigationTitle {
                Text("Rise for Fajr").font(Theme.display(16)).foregroundStyle(Theme.coral).lineLimit(1).minimumScaleFactor(0.7)
            }
        }
    }

    @ViewBuilder
    private var status: some View {
        if engine.isTest {
            Text("Test alarm rings in a few seconds.")
                .foregroundStyle(.secondary)
        } else if !settings.hasLocation {
            Text("Set your location in Settings.")
                .foregroundStyle(.secondary)
        } else if engine.phase == .watching {
            VStack(alignment: .leading, spacing: 6) {
                Label("Watching your sleep", systemImage: "waveform.path.ecg")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Theme.violet)
                if let plan = engine.plan {
                    Text("\(plan.kind.name) by \(time(plan.deadline))")
                        .font(Theme.display(22))
                }
                if let bpm = engine.heartRate {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Image(systemName: "heart.fill").foregroundStyle(Theme.coral)
                        Text("\(bpm)").font(Theme.display(20))
                        Text(engine.baselineHeartRate.map { "bpm · usual \($0)" } ?? "bpm")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Theme.secondary)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
            }
        } else if let plan = engine.plan, settings.alarmEnabled {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(plan.kind.name) · \(dayLabel(plan.windowStart))")
                    .font(.system(size: 12, weight: .semibold))
                Text("\(time(plan.windowStart))–\(time(plan.deadline))")
                    .font(Theme.display(26))
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
                Text("Fajr \(time(plan.fajr)) · Sunrise \(time(plan.sunrise))")
                    .font(.system(size: 12, weight: .medium))
                if plan.kind == .tahajjud, let fajr = AlarmPlan.nextFajrAlarm(settings: settings) {
                    Text("Then Fajr by \(time(fajr.deadline))")
                        .font(.system(size: 12, weight: .bold))
                }
            }
            .foregroundStyle(.black)
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.coral, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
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
