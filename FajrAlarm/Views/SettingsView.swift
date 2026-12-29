import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var engine: AlarmEngine
    @StateObject private var location = LocationService()

    var body: some View {
        List {
            Section {
                SettingRow(title: "Count from", selection: $settings.anchor,
                           options: WakeAnchor.allCases, label: \.name)
                SettingRow(title: "Wake me by", selection: $settings.anchorMinutes,
                           options: Array(stride(from: 0, through: 120, by: 5)), label: minutes)
                SettingRow(title: "Up to", selection: $settings.smartWindowMinutes,
                           options: Array(stride(from: 5, through: AppSettings.maxSmartWindow, by: 5))) { "\($0) min early" }
            } footer: {
                Text("It may wake you early if you're in light sleep.")
            }

            Section {
                Toggle("Tahajjud", isOn: $settings.tahajjud.enabled)
                    .tint(Theme.mint)
                if settings.tahajjud.enabled {
                    SettingRow(title: "Part", selection: $settings.tahajjud.third,
                               options: [.last, .middle], label: \.name)
                    SettingRow(title: "Wake me", selection: $settings.tahajjud.moment,
                               options: [.nearEnd, .middle, .start], label: momentName)
                    if settings.tahajjud.moment == .nearEnd {
                        SettingRow(title: "Before end", selection: $settings.tahajjud.minutesBeforeEnd,
                                   options: Array(stride(from: 20, through: 120, by: 5)), label: minutes)
                    }
                }
            } footer: {
                if settings.tahajjud.enabled { Text("Choose which nights on your iPhone.") }
            }

            Section {
                SettingRow(title: "Method", selection: $settings.method,
                           options: CalculationMethod.allCases, label: \.name)
                Button(location.isUpdating ? "Locating…" : "Update location") {
                    location.requestLocation { _ in engine.reschedule() }
                }
                .disabled(location.isUpdating)
                if let error = location.errorMessage {
                    Text(error).font(.footnote).foregroundStyle(.orange)
                }
            }

            Section {
                Button(engine.isTest ? "Get ready…" : "Test alarm") { engine.startTest() }
                    .disabled(engine.isTest || engine.phase == .watching)
            } footer: {
                Text("Rings in about 10 seconds. Sit or lie still, then stand up when it rings.")
            }
        }
        .font(.system(size: 14, weight: .medium))
        .environment(\.defaultMinListRowHeight, 34)
        .navigationTitle {
            Text("Settings").font(Theme.display(16)).foregroundStyle(Theme.coral)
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

    private func minutes(_ value: Int) -> String { "\(value) min" }

    private func momentName(_ moment: ThirdMoment) -> String {
        switch moment {
        case .nearEnd: return "Near the end"
        case .middle: return "Middle"
        case .start: return "At the start"
        }
    }
}
