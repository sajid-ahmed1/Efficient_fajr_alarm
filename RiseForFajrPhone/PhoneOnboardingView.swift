import SwiftUI

/// Set up once, on the phone. One simple question per screen. Every answer
/// is saved as you go and sent to the watch.
struct PhoneOnboardingView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var sync: SettingsSync
    @StateObject private var location = LocationService()
    @State private var step = 0
    @State private var showCustomTime = false

    private let stepCount = 8

    var body: some View {
        Group {
            switch step {
            case 0: welcome
            case 1: whyLightSleep
            case 2: whereAreYou
            case 3: whichMethod
            case 4: latestTime
            case 5: howEarly
            case 6: howManySteps
            default: yourWatch
            }
        }
        .id(step)
        .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                removal: .opacity))
        .animation(.spring(duration: 0.35), value: step)
    }

    private func next() { step += 1 }
    private func back() { step = max(0, step - 1) }

    private var times: FajrTimes? { AlarmPlan.nextFajr(settings: settings) }

    // MARK: 0. Welcome

    private var welcome: some View {
        VStack(spacing: 0) {
            Spacer()
            ZStack {
                Circle().fill(Theme.violet).frame(width: 150, height: 150).offset(x: -40)
                Circle().fill(Theme.coral).frame(width: 150, height: 150).offset(x: 30, y: 10)
                Image(systemName: "moon.fill")
                    .font(.system(size: 64, weight: .bold))
                    .foregroundStyle(.black)
                    .offset(x: 30, y: 10)
            }
            .accessibilityHidden(true)
            .padding(.bottom, 36)

            VStack(alignment: .leading, spacing: 14) {
                Text("Rise for Fajr")
                    .font(Theme.display(44))
                Text("Your watch waits until you're in light sleep, taps your wrist, and only stops once you're up and walking.")
                    .font(.system(size: 18))
                    .foregroundStyle(Theme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Set up takes about a minute.")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.mint)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 24)

            Spacer()
            Button("Set up", action: next)
                .buttonStyle(PopButtonStyle(height: 56, fontSize: 18))
                .padding(.horizontal, 24)
                .padding(.bottom, 12)
        }
        .background(Color.black.ignoresSafeArea())
    }

    // MARK: 1. Why light sleep

    private var whyLightSleep: some View {
        QuestionPage(step: 1, stepCount: stepCount,
                     title: "Why wake in light sleep?",
                     subtitle: "Through the night your sleep goes up and down, from light to deep and back, about every 90 minutes.",
                     button: "Got it", onBack: back, action: next) {
            SleepCycleChart()
                .padding(.bottom, 6)
            reason(icon: "tortoise.fill", color: Theme.violet,
                   title: "Woken from deep sleep",
                   text: "You feel heavy and groggy. It can take half an hour or more to clear.")
            reason(icon: "sun.max.fill", color: Theme.mint,
                   title: "Woken from light sleep",
                   text: "You're already close to awake, so getting up is easier and your head is clearer.")
            reason(icon: "moon.stars.fill", color: Theme.coral,
                   title: "Better for Fajr",
                   text: "Up and alert means praying with focus, and less chance of falling back asleep.")
        }
    }

    private func reason(icon: String, color: Color, title: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(.black)
                .frame(width: 40, height: 40)
                .background(color, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 17, weight: .bold))
                Text(text)
                    .font(.system(size: 15))
                    .foregroundStyle(Theme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 2)
    }

    // MARK: 2. Location

    private var whereAreYou: some View {
        QuestionPage(step: 2, stepCount: stepCount,
                     title: "Where are you?",
                     subtitle: "Fajr time depends on where you live. Your location stays on your devices.",
                     button: settings.hasLocation ? "Continue" : (location.isUpdating ? "Finding you…" : "Use my location"),
                     buttonDisabled: location.isUpdating,
                     onBack: back) {
            if settings.hasLocation { next() } else { location.requestLocation() }
        } content: {
            if settings.hasLocation {
                ChoiceCard(title: settings.placeName ?? "Location found",
                           detail: times.map { "Next Fajr \(timeString($0.fajr)) · Sunrise \(timeString($0.sunrise))" },
                           isSelected: true) {}
                Button("Update location") { location.requestLocation() }
                    .font(.system(size: 15, weight: .semibold))
                    .padding(.top, 4)
            }
            if let error = location.errorMessage {
                Text(error)
                    .font(.system(size: 15))
                    .foregroundStyle(Theme.coral)
            }
        }
    }

    // MARK: 3. Method

    private var whichMethod: some View {
        QuestionPage(step: 3, stepCount: stepCount,
                     title: "Which Fajr time do you follow?",
                     subtitle: "Ask your local mosque if you're not sure. Most people use Muslim World League.",
                     button: "Continue", onBack: back, action: next) {
            ForEach(CalculationMethod.allCases) { method in
                ChoiceCard(title: method.name,
                           detail: method.region,
                           trailing: AlarmPlan.nextFajr(settings: settings, method: method).map { timeString($0.fajr) },
                           isSelected: settings.method == method) {
                    settings.method = method
                }
            }
        }
    }

    // MARK: 4. Latest wake-up time

    private struct TimeOption: Identifiable {
        let title: String
        let anchor: WakeAnchor
        let minutes: Int
        var id: String { title }
    }

    private let timeOptions = [
        TimeOption(title: "Soon after Fajr starts", anchor: .afterFajr, minutes: 20),
        TimeOption(title: "45 min before sunrise", anchor: .beforeSunrise, minutes: 45),
        TimeOption(title: "30 min before sunrise", anchor: .beforeSunrise, minutes: 30),
        TimeOption(title: "15 min before sunrise", anchor: .beforeSunrise, minutes: 15),
    ]

    private func isChosen(_ option: TimeOption) -> Bool {
        !showCustomTime && settings.anchor == option.anchor && settings.anchorMinutes == option.minutes
    }

    private var latestTime: some View {
        QuestionPage(step: 4, stepCount: stepCount,
                     title: "What's the latest you want to be woken?",
                     subtitle: "We'll never wake you later than this.",
                     button: "Continue", onBack: back, action: next) {
            ForEach(timeOptions) { option in
                ChoiceCard(title: option.title,
                           trailing: times.map { timeString(AlarmPlan.deadline(for: $0, anchor: option.anchor, minutes: option.minutes)) },
                           isSelected: isChosen(option)) {
                    showCustomTime = false
                    settings.anchor = option.anchor
                    settings.anchorMinutes = option.minutes
                }
            }
            ChoiceCard(title: "Choose my own",
                       trailing: showCustomTime ? times.map { timeString(AlarmPlan.deadline(for: $0, anchor: settings.anchor, minutes: settings.anchorMinutes)) } : nil,
                       isSelected: showCustomTime || !timeOptions.contains(where: isChosen)) {
                showCustomTime = true
            }
            if showCustomTime || !timeOptions.contains(where: isChosen) {
                VStack(spacing: 12) {
                    Picker("Count from", selection: $settings.anchor) {
                        ForEach(WakeAnchor.allCases) { Text($0.name).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    Stepper(value: $settings.anchorMinutes, in: 0...120, step: 5) {
                        Text(settings.anchor == .beforeSunrise
                             ? "\(settings.anchorMinutes) min before sunrise"
                             : "\(settings.anchorMinutes) min after Fajr starts")
                            .font(.system(size: 16, weight: .semibold))
                    }
                }
                .padding(16)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            }
        }
    }

    // MARK: 5. Smart window

    private var howEarly: some View {
        QuestionPage(step: 5, stepCount: stepCount,
                     title: "How early can we wake you?",
                     subtitle: "If you're in light sleep before your latest time, we'll wake you then. You'll feel fresher.",
                     button: "Continue", onBack: back, action: next) {
            ForEach([10, 15, 20, 25], id: \.self) { minutes in
                ChoiceCard(title: "Up to \(minutes) min early",
                           detail: minutes == 20 ? "Recommended" : nil,
                           trailing: windowText(minutes),
                           isSelected: settings.smartWindowMinutes == minutes) {
                    settings.smartWindowMinutes = minutes
                }
            }
        }
    }

    private func windowText(_ minutes: Int) -> String? {
        guard let t = times else { return nil }
        let end = AlarmPlan.deadline(for: t, anchor: settings.anchor, minutes: settings.anchorMinutes)
        let start = max(t.fajr, end.addingTimeInterval(TimeInterval(-minutes * 60)))
        return "\(timeString(start))–\(timeString(end))"
    }

    // MARK: 6. Steps

    private var howManySteps: some View {
        QuestionPage(step: 6, stepCount: stepCount,
                     title: "How many steps to turn it off?",
                     subtitle: "There's no snooze. The alarm stops when you stand up and walk.",
                     button: "Continue", onBack: back, action: next) {
            ForEach([(10, "Easy"), (15, "Recommended"), (25, "Harder"), (40, "Hard to ignore")], id: \.0) { steps, label in
                ChoiceCard(title: "\(steps) steps", detail: label,
                           isSelected: settings.stepsToDismiss == steps) {
                    settings.stepsToDismiss = steps
                }
            }
        }
    }

    // MARK: 7. Watch

    private var yourWatch: some View {
        QuestionPage(step: 7, stepCount: stepCount,
                     title: "Last step: your watch",
                     subtitle: "Your answers are already on your watch. Do these once:",
                     button: "Finish", onBack: back) {
            settings.alarmEnabled = true
            settings.hasOnboarded = true
            settings.setUpOnPhone = true
        } content: {
            WatchStatusRow()
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            checklistItem(1, "Open Rise for Fajr on your watch", color: Theme.coral)
            checklistItem(2, "Allow motion and heart rate", color: Theme.violet)
            checklistItem(3, "Turn on Silent Mode so it only vibrates", color: Theme.mint)
            checklistItem(4, "Wear your watch to bed, charged above 30%", color: Theme.coral)
        }
    }

    private func checklistItem(_ number: Int, _ text: String, color: Color) -> some View {
        HStack(spacing: 14) {
            Text("\(number)")
                .font(Theme.display(18))
                .foregroundStyle(.black)
                .frame(width: 36, height: 36)
                .background(color, in: Circle())
            Text(text)
                .font(.system(size: 17, weight: .semibold))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
    }
}
