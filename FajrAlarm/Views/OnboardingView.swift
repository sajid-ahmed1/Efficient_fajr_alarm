import SwiftUI
import CoreMotion

/// Watch first-run flow. If the iPhone app already asked the setup
/// questions, the watch only asks for what must be allowed on the watch.
struct OnboardingView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var engine: AlarmEngine
    @StateObject private var location = LocationService()
    @State private var index = 0

    private let pedometer = CMPedometer()

    private enum Page {
        case welcome, lightSleep, getUp, location, motion, heartRate, wakeTime, tahajjud, backup, silent, done
    }

    private var pages: [Page] {
        let backup: [Page] = settings.tahajjud.enabled ? [.backup] : []
        if settings.setUpOnPhone {
            return [.welcome, .motion, .heartRate] + backup + [.silent, .done]
        }
        return [.welcome, .lightSleep, .getUp, .location, .motion, .heartRate, .wakeTime, .tahajjud]
            + backup + [.silent, .done]
    }

    private var current: Page { pages[min(index, pages.count - 1)] }

    private func next() { index = min(index + 1, pages.count - 1) }

    var body: some View {
        NavigationStack {
            Group {
                switch current {
                case .welcome:
                    page(icon: "moon.stars.fill",
                         title: "Rise for Fajr",
                         text: settings.setUpOnPhone
                            ? "You're set up from your iPhone. Just allow a few things on your watch."
                            : "Wake up for Fajr, gently and on time.",
                         button: "Start", action: next)
                case .lightSleep:
                    page(icon: "waveform.path.ecg",
                         title: "Light sleep",
                         text: "Woken from deep sleep, you feel groggy. Your watch waits for light sleep in your wake window, so getting up is easier.",
                         button: "Next", action: next)
                case .getUp:
                    page(icon: "figure.walk",
                         title: "Get up",
                         text: "Just get up. After 5 seconds of standing or walking, the alarm turns itself off.",
                         button: "Next", action: next)
                case .location:
                    page(icon: "location.fill",
                         title: "Location",
                         text: location.errorMessage ?? "Fajr times depend on where you are.",
                         button: location.isUpdating ? "Locating…" : (location.errorMessage == nil ? "Allow" : "Try again")) {
                        location.requestLocation { ok in if ok { next() } }
                    }
                case .motion:
                    page(icon: "figure.walk.motion",
                         title: "Motion",
                         text: "Motion lets the watch sense light sleep and notice when you get up.",
                         button: "Allow", action: requestMotion)
                case .heartRate:
                    page(icon: "heart.fill",
                         title: "Heart rate",
                         text: "Your heart rate is lowest in deep sleep. Reading it helps pick a lighter moment to wake you.",
                         button: "Allow") {
                        Task {
                            await engine.heartRateMonitor.requestAuthorization()
                            next()
                        }
                    }
                case .wakeTime:
                    wakeTimePage
                case .tahajjud:
                    tahajjudPage
                case .backup:
                    page(icon: "bell.badge.fill",
                         title: "Fajr backup",
                         text: "If you sleep through Tahajjud, notifications still remind you at Fajr.",
                         button: "Allow") {
                        Task {
                            await FajrBackup.requestPermission()
                            next()
                        }
                    }
                case .silent:
                    page(icon: "bell.slash.fill",
                         title: "Vibrate only",
                         text: "Turn on Silent Mode in Control Center so the alarm only vibrates.",
                         button: "Next", action: next)
                case .done:
                    page(icon: "bed.double.fill",
                         title: "All set",
                         text: "Wear your watch to bed with at least 30% battery.",
                         button: "Done") {
                        settings.hasOnboarded = true
                        engine.reschedule()
                        // For the reminder to set the next alarm.
                        Task { await FajrBackup.requestPermission() }
                    }
                }
            }
            .animation(.easeInOut, value: index)
        }
    }

    private var wakeTimePage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text("Wake me by")
                    .font(Theme.display(20))
                    .foregroundStyle(Theme.coral)
                Picker("Measured from", selection: $settings.anchor) {
                    ForEach(WakeAnchor.allCases) { Text($0.name).tag($0) }
                }
                .frame(height: 50)
                Stepper("\(settings.anchorMinutes) min", value: $settings.anchorMinutes, in: 0...120, step: 5)
                Text(settings.anchor == .beforeSunrise
                     ? "\(settings.anchorMinutes) min before sunrise at the latest."
                     : "\(settings.anchorMinutes) min after Fajr starts at the latest.")
                    .font(.footnote)
                    .foregroundStyle(Theme.secondary)
                Button("Next", action: next)
                    .buttonStyle(PopButtonStyle())
            }
        }
    }

    private var tahajjudPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text("Tahajjud too?")
                    .font(Theme.display(20))
                    .foregroundStyle(Theme.coral)
                Text("A gentle alarm in the last third of the night, \(settings.tahajjud.minutesBeforeEnd) min before Fajr. Change it in Settings.")
                    .font(.footnote)
                    .foregroundStyle(Theme.secondary)
                Button("Yes") {
                    settings.tahajjud.enabled = true
                    next()
                }
                .buttonStyle(PopButtonStyle())
                Button("No, just Fajr") {
                    settings.tahajjud.enabled = false
                    next()
                }
                .buttonStyle(PopButtonStyle(color: Theme.secondary))
            }
        }
    }

    private let iconColors: [Color] = [Theme.coral, Theme.violet, Theme.mint]

    private func page(icon: String, title: String, text: String, button: String, action: @escaping () -> Void) -> some View {
        ScrollView {
            VStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 28, weight: .bold))
                    .foregroundStyle(.black)
                    .frame(width: 58, height: 58)
                    .background(iconColors[index % iconColors.count],
                                in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .rotationEffect(.degrees(index.isMultiple(of: 2) ? -6 : 6))
                Text(title)
                    .font(Theme.display(26))
                    .multilineTextAlignment(.center)
                Text(text)
                    .font(.footnote)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Theme.secondary)
                PageDots(count: pages.count, current: index)
                    .padding(.top, 2)
                Button(button, action: action)
                    .buttonStyle(PopButtonStyle())
            }
        }
    }

    /// Asking for recent step data shows the Motion & Fitness prompt.
    private func requestMotion() {
        guard CMPedometer.isStepCountingAvailable() else { next(); return }
        pedometer.queryPedometerData(from: Date().addingTimeInterval(-3600), to: Date()) { _, _ in
            DispatchQueue.main.async { next() }
        }
    }
}
