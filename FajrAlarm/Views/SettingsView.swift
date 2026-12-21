import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var engine: AlarmEngine
    @StateObject private var location = LocationService()

    var body: some View {
        List {
            Section("Wake me by") {
                Picker("From", selection: $settings.anchor) {
                    ForEach(WakeAnchor.allCases) { Text($0.name).tag($0) }
                }
                Stepper("\(settings.anchorMinutes) min", value: $settings.anchorMinutes, in: 0...120, step: 5)
            }

            Section {
                Stepper("\(settings.smartWindowMinutes) min", value: $settings.smartWindowMinutes,
                        in: 5...AppSettings.maxSmartWindow, step: 5)
            } header: {
                Text("Smart window")
            } footer: {
                Text("How early it may wake you if you're in light sleep.")
            }

            Section("Steps to stop") {
                Stepper("\(settings.stepsToDismiss) steps", value: $settings.stepsToDismiss, in: 10...60, step: 5)
            }

            Section {
                Toggle("Tahajjud", isOn: $settings.tahajjud.enabled)
                    .tint(Theme.mint)
                if settings.tahajjud.enabled {
                    Picker("Part", selection: $settings.tahajjud.third) {
                        ForEach([NightThird.last, .middle]) { Text($0.name).tag($0) }
                    }
                    Picker("Wake me", selection: $settings.tahajjud.moment) {
                        Text("Near the end").tag(ThirdMoment.nearEnd)
                        Text("Middle").tag(ThirdMoment.middle)
                        Text("At the start").tag(ThirdMoment.start)
                    }
                    if settings.tahajjud.moment == .nearEnd {
                        Stepper("\(settings.tahajjud.minutesBeforeEnd) min before end",
                                value: $settings.tahajjud.minutesBeforeEnd, in: 20...120, step: 5)
                    }
                }
            } footer: {
                if settings.tahajjud.enabled { Text("Choose which nights on your iPhone.") }
            }

            Section("Fajr calculation") {
                Picker("Method", selection: $settings.method) {
                    ForEach(CalculationMethod.allCases) { Text($0.name).tag($0) }
                }
            }

            Section {
                Button(location.isUpdating ? "Locating…" : "Update location") {
                    location.requestLocation { _ in engine.reschedule() }
                }
                if let error = location.errorMessage {
                    Text(error).font(.footnote).foregroundStyle(.orange)
                }
                Button("Test alarm") { engine.startTest() }
            } footer: {
                Text("The test rings in about 10 seconds. Walk to stop it.")
            }
        }
        .navigationTitle {
            Text("Settings").font(Theme.display(18)).foregroundStyle(Theme.coral)
        }
        .tint(Theme.coral)
        .onChange(of: settings.anchor) { engine.reschedule() }
        .onChange(of: settings.anchorMinutes) { engine.reschedule() }
        .onChange(of: settings.smartWindowMinutes) { engine.reschedule() }
        .onChange(of: settings.method) { engine.reschedule() }
        .onChange(of: settings.tahajjud) { engine.reschedule() }
        .onChange(of: settings.tahajjud.enabled) { _, isOn in
            if isOn { Task { await FajrBackup.requestPermission() } }
        }
    }
}
