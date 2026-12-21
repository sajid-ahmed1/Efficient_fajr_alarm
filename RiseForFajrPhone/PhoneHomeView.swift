import SwiftUI

/// After setup: tomorrow's alarm and every setting, all in one place.
/// Changes go straight to the watch.
struct PhoneHomeView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var sync: SettingsSync
    @ObservedObject private var backup = PhoneFajrBackup.shared
    @StateObject private var location = LocationService()

    var body: some View {
        NavigationStack {
            List {
                Section {
                    PlanCard(plan: settings.alarmEnabled ? AlarmPlan.next(settings: settings) : nil,
                             fajrAlarm: AlarmPlan.nextFajrAlarm(settings: settings),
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

                tahajjudSection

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

    private var tahajjudSection: some View {
        Section {
            Toggle(isOn: $settings.tahajjud.enabled) {
                Text("Wake for Tahajjud").font(.system(size: 17, weight: .bold))
            }
            .tint(Theme.mint)
            if settings.tahajjud.enabled {
                Picker("Part of the night", selection: $settings.tahajjud.third) {
                    ForEach([NightThird.last, .middle]) { Text($0.name).tag($0) }
                }
                Picker("Wake me", selection: $settings.tahajjud.moment) {
                    Text(settings.tahajjud.third == .last ? "Close to Fajr" : "Near the end").tag(ThirdMoment.nearEnd)
                    Text("Middle").tag(ThirdMoment.middle)
                    Text("At the start").tag(ThirdMoment.start)
                }
                if settings.tahajjud.moment == .nearEnd {
                    Stepper(value: $settings.tahajjud.minutesBeforeEnd, in: 20...120, step: 5) {
                        Text("\(settings.tahajjud.minutesBeforeEnd) min before \(settings.tahajjud.third == .last ? "Fajr" : "it ends")")
                    }
                }
                NightPicker(nights: $settings.tahajjud.nights)
                Toggle("Backup Fajr alarm on iPhone", isOn: $settings.tahajjud.phoneBackup)
                    .tint(Theme.mint)
                if settings.tahajjud.phoneBackup, backup.isDenied {
                    Text("The backup can't ring. Allow alarms and notifications for Rise for Fajr in the Settings app.")
                        .font(.footnote).foregroundStyle(Theme.coral)
                }
            }
        } header: {
            Text("Tahajjud")
        } footer: {
            if settings.tahajjud.enabled {
                Text("Open Rise for Fajr on your watch after changing this, so it can set the new alarm.")
            }
        }
        .onChange(of: settings.tahajjud.enabled && settings.tahajjud.phoneBackup) { _, isOn in
            if isOn { Task { await backup.requestPermission() } }
        }
    }
}
