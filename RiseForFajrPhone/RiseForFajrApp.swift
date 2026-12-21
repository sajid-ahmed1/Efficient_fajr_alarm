import SwiftUI

@main
struct RiseForFajrApp: App {
    @StateObject private var settings = AppSettings.shared
    @StateObject private var sync = SettingsSync.shared

    init() {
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
        }
    }
}
