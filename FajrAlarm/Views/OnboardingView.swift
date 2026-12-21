import SwiftUI
import CoreMotion

struct OnboardingView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var engine: AlarmEngine
    @StateObject private var location = LocationService()
    @State private var step = 0

    private let pedometer = CMPedometer()

    var body: some View {
        NavigationStack {
            Group {
                switch step {
                case 0:
                    page(icon: "moon.stars.fill",
                         title: "Rise for Fajr",
                         text: "Wake up for Fajr, gently and on time.",
                         button: "Start") { step += 1 }
                case 1:
                    page(icon: "waveform.path.ecg",
                         title: "Light sleep",
                         text: "In the last part of your wake window, your watch uses your movement and heart rate to catch light sleep, then taps your wrist.",
                         button: "Next") { step += 1 }
                case 2:
                    page(icon: "figure.walk",
                         title: "Get up",
                         text: "There's no snooze and no stop button. Stand up and walk \(settings.stepsToDismiss) steps to turn it off.",
                         button: "Next") { step += 1 }
                case 3:
                    page(icon: "location.fill",
                         title: "Location",
                         text: location.errorMessage ?? "Fajr times depend on where you are.",
                         button: location.isUpdating ? "Locating…" : (location.errorMessage == nil ? "Allow" : "Try again")) {
                        location.requestLocation { ok in if ok { step += 1 } }
                    }
                case 4:
                    page(icon: "figure.walk.motion",
                         title: "Motion",
                         text: "Motion lets the watch sense light sleep and count your steps.",
                         button: "Allow") { requestMotion() }
                case 5:
                    page(icon: "heart.fill",
                         title: "Heart rate",
                         text: "Your heart rate is lowest in deep sleep. Reading it helps pick a lighter moment to wake you.",
                         button: "Allow") {
                        Task {
                            await engine.heartRateMonitor.requestAuthorization()
                            step += 1
                        }
                    }
                case 6:
                    wakeTimePage
                case 7:
                    page(icon: "bell.slash.fill",
                         title: "Vibrate only",
                         text: "Turn on Silent Mode in Control Center so the alarm only vibrates.",
                         button: "Next") { step += 1 }
                default:
                    page(icon: "bed.double.fill",
                         title: "All set",
                         text: "Wear your watch to bed with at least 30% battery.",
                         button: "Done") {
                        settings.hasOnboarded = true
                        engine.reschedule()
                    }
                }
            }
            .animation(.easeInOut, value: step)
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
                Button("Next") { step += 1 }
                    .buttonStyle(PopButtonStyle())
            }
        }
    }

    private let pageCount = 9
    private let iconColors: [Color] = [Theme.coral, Theme.violet, Theme.mint, Theme.coral,
                                       Theme.violet, Theme.coral, Theme.mint, Theme.violet, Theme.coral]

    private func page(icon: String, title: String, text: String, button: String, action: @escaping () -> Void) -> some View {
        ScrollView {
            VStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 28, weight: .bold))
                    .foregroundStyle(.black)
                    .frame(width: 58, height: 58)
                    .background(iconColors[min(step, iconColors.count - 1)],
                                in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .rotationEffect(.degrees(step.isMultiple(of: 2) ? -6 : 6))
                Text(title)
                    .font(Theme.display(26))
                Text(text)
                    .font(.footnote)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Theme.secondary)
                PageDots(count: pageCount, current: step)
                    .padding(.top, 2)
                Button(button, action: action)
                    .buttonStyle(PopButtonStyle())
            }
        }
    }

    /// Asking for recent step data shows the Motion & Fitness prompt.
    private func requestMotion() {
        guard CMPedometer.isStepCountingAvailable() else { step += 1; return }
        pedometer.queryPedometerData(from: Date().addingTimeInterval(-3600), to: Date()) { _, _ in
            DispatchQueue.main.async { step += 1 }
        }
    }
}
