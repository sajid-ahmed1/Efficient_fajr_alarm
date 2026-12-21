import SwiftUI

/// After setup: tomorrow's alarm and every setting, all in one place.
/// Changes go straight to the watch.
struct PhoneHomeView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var sync: SettingsSync
    @StateObject private var location = LocationService()

    var body: some View {
        NavigationStack {
            List {
                Section {
                    PlanCard(plan: settings.alarmEnabled ? AlarmPlan.next(settings: settings) : nil,
                             placeName: settings.placeName)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }

                Section {
                    Toggle(isOn: $settings.alarmEnabled) {
                        Text("Alarm").font(.system(size: 17, weight: .bold))
                    }
                    .tint(Theme.mint)
                }

                Section("Latest wake-up") {
                    Picker("Count from", selection: $settings.anchor) {
                        ForEach(WakeAnchor.allCases) { Text($0.name).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    Stepper(value: $settings.anchorMinutes, in: 0...120, step: 5) {
                        Text(settings.anchor == .beforeSunrise
                             ? "\(settings.anchorMinutes) min before sunrise"
                             : "\(settings.anchorMinutes) min after Fajr starts")
                    }
                }

                Section {
                    Stepper(value: $settings.smartWindowMinutes, in: 5...AppSettings.maxSmartWindow, step: 5) {
                        Text("Up to \(settings.smartWindowMinutes) min early")
                    }
                } header: {
                    Text("Light-sleep window")
                } footer: {
                    Text("If you're in light sleep before your latest time, you'll be woken then.")
                }

                Section("Turn off with") {
                    Stepper(value: $settings.stepsToDismiss, in: 10...60, step: 5) {
                        Text("\(settings.stepsToDismiss) steps")
                    }
                }

                Section("Fajr time") {
                    Picker("Method", selection: $settings.method) {
                        ForEach(CalculationMethod.allCases) { Text($0.name).tag($0) }
                    }
                    HStack {
                        Label(settings.placeName ?? "No location", systemImage: "location.fill")
                        Spacer()
                        Button(location.isUpdating ? "Finding…" : "Update") {
                            location.requestLocation()
                        }
                        .disabled(location.isUpdating)
                    }
                    if let error = location.errorMessage {
                        Text(error).font(.footnote).foregroundStyle(Theme.coral)
                    }
                }

                Section {
                    WatchStatusRow()
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.black.ignoresSafeArea())
            .navigationTitle("Rise for Fajr")
        }
    }
}
