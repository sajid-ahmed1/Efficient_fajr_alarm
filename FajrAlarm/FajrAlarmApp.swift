import SwiftUI
import WatchKit

@main
struct FajrAlarmApp: App {
    @WKApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var settings = AppSettings.shared
    @StateObject private var engine = AlarmEngine.shared

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(settings)
                .environmentObject(engine)
        }
    }
}

@MainActor
final class AppDelegate: NSObject, WKApplicationDelegate {
    func applicationDidFinishLaunching() {
        // Settings changed on the iPhone arrive here.
        SettingsSync.shared.onReceive = { AlarmEngine.shared.reschedule() }
        SettingsSync.shared.activate()
    }

    /// The system calls this when a scheduled smart alarm session starts,
    /// launching the app in the background if needed.
    func handle(_ extendedRuntimeSession: WKExtendedRuntimeSession) {
        AlarmEngine.shared.adopt(extendedRuntimeSession)
    }

    func applicationDidBecomeActive() {
        AlarmEngine.shared.reschedule(becameActive: true)
        // For the reminder to set the next alarm. Only asks once.
        if AppSettings.shared.hasOnboarded { Task { await FajrBackup.requestPermission() } }
    }
}

struct RootView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var engine: AlarmEngine

    var body: some View {
        if !settings.hasOnboarded {
            OnboardingView()
        } else if engine.phase == .ringing {
            RingingView()
        } else {
            HomeView()
        }
    }
}
