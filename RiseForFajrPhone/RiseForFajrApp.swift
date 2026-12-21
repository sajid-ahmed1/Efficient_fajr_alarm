import SwiftUI

@main
struct RiseForFajrApp: App {
    @StateObject private var settings = AppSettings.shared
    @StateObject private var sync = SettingsSync.shared

    @Environment(\.scenePhase) private var scenePhase

    init() {
        // Also runs when the watch wakes the app in the background.
        SettingsSync.shared.onReceive = { PhoneFajrBackup.shared.refresh() }
        SettingsSync.shared.onFajrDone = { PhoneFajrBackup.shared.markDone(sunrise: $0) }
        SettingsSync.shared.activate()
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if settings.setUpOnPhone {
                    PhoneHomeView()
                } else {
                    PhoneOnboardingView()
                }
            }
            .environmentObject(settings)
            .environmentObject(sync)
            .preferredColorScheme(.dark)
            .tint(Theme.coral)
            .onChange(of: settings.snapshot) { PhoneFajrBackup.shared.refresh() }
            .onChange(of: scenePhase) {
                if scenePhase == .active { PhoneFajrBackup.shared.refresh() }
            }
        }
    }
}
