import SwiftUI

func timeString(_ date: Date) -> String {
    date.formatted(date: .omitted, time: .shortened)
}

/// A big tappable answer. Selected answers turn coral.
struct ChoiceCard: View {
    let title: String
    var detail: String? = nil
    var trailing: String? = nil
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.system(size: 17, weight: .bold))
                    if let detail {
                        Text(detail)
                            .font(.system(size: 14, weight: .medium))
                            .opacity(0.75)
                    }
                }
                Spacer(minLength: 8)
                if let trailing {
                    Text(trailing)
                        .font(Theme.display(20))
                }
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 22, weight: .semibold))
            }
            .foregroundStyle(isSelected ? Color.black : Color.white)
            .padding(.horizontal, 18)
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(isSelected ? Theme.coral : Theme.card,
                        in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .animation(.spring(duration: 0.25), value: isSelected)
    }
}

/// One question per screen: a big title, one line of help, the answers,
/// and a button at the bottom.
struct QuestionPage<Content: View>: View {
    let step: Int
    let stepCount: Int
    let title: String
    let subtitle: String
    let button: String
    var buttonDisabled = false
    var onBack: (() -> Void)? = nil
    let action: () -> Void
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                if let onBack {
                    Button(action: onBack) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 18, weight: .bold))
                            .frame(width: 44, height: 44)
                            .background(Theme.card, in: Circle())
                    }
                    .foregroundStyle(.white)
                    .accessibilityLabel("Back")
                }
                Spacer()
                PageDots(count: stepCount, current: step)
            }
            .frame(height: 44)
            .padding(.horizontal, 24)
            .padding(.top, 8)

            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    Text(title)
                        .font(Theme.display(34))
                        .fixedSize(horizontal: false, vertical: true)
                    Text(subtitle)
                        .font(.system(size: 17))
                        .foregroundStyle(Theme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    VStack(spacing: 10) {
                        content
                    }
                    .padding(.top, 14)
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 20)
            }

            Button(button, action: action)
                .buttonStyle(PopButtonStyle(height: 56, fontSize: 18))
                .disabled(buttonDisabled)
                .opacity(buttonDisabled ? 0.4 : 1)
                .padding(.horizontal, 24)
                .padding(.bottom, 12)
        }
        .background(Color.black.ignoresSafeArea())
    }
}

/// Tomorrow's wake window on a coral card.
struct PlanCard: View {
    let plan: AlarmPlan?
    /// Shown under a Tahajjud alarm.
    var fajrAlarm: AlarmPlan? = nil
    let placeName: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let plan {
                Text(plan.kind == .tahajjud ? "Tahajjud · \(dayLabel(plan.windowStart))" : dayLabel(plan.windowStart))
                    .font(.system(size: 15, weight: .semibold))
                Text("\(timeString(plan.windowStart))–\(timeString(plan.deadline))")
                    .font(Theme.display(44))
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                Text("Fajr \(timeString(plan.fajr)) · Sunrise \(timeString(plan.sunrise))")
                    .font(.system(size: 15, weight: .medium))
                if plan.kind == .tahajjud, let fajrAlarm {
                    Text("Then Fajr alarm \(timeString(fajrAlarm.windowStart))–\(timeString(fajrAlarm.deadline))")
                        .font(.system(size: 15, weight: .bold))
                }
                if let placeName {
                    Label(placeName, systemImage: "location.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .opacity(0.7)
                        .padding(.top, 4)
                }
            } else {
                Text("No alarm set")
                    .font(Theme.display(28))
                Text("Turn the alarm on and set your location.")
                    .font(.system(size: 15, weight: .medium))
            }
        }
        .foregroundStyle(.black)
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.coral, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
    }

    private func dayLabel(_ date: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(date) { return "Wake me today between" }
        if cal.isDateInTomorrow(date) { return "Wake me tomorrow between" }
        return "Wake me \(date.formatted(.dateTime.weekday(.wide))) between"
    }
}

/// Whether the watch has the app and is getting settings.
struct WatchStatusRow: View {
    @EnvironmentObject private var sync: SettingsSync

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "applewatch")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(.black)
                .frame(width: 44, height: 44)
                .background(color, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 16, weight: .bold))
                Text(detail).font(.system(size: 14)).foregroundStyle(Theme.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var title: String {
        if !sync.isPaired { return "No Apple Watch found" }
        return sync.isWatchAppInstalled ? "Ready on your watch" : "Installing on your watch…"
    }

    private var detail: String {
        if !sync.isPaired { return "Pair an Apple Watch to use the alarm." }
        return sync.isWatchAppInstalled
            ? "Changes here appear on your watch."
            : "If it doesn't appear, open the Watch app and install Rise for Fajr."
    }

    private var color: Color {
        if !sync.isPaired { return Theme.secondary }
        return sync.isWatchAppInstalled ? Theme.mint : Theme.violet
    }
}

/// A simple picture of sleep cycles: light and deep sleep alternate, and the
/// alarm picks a light moment inside your window.
struct SleepCycleChart: View {
    // Sleep depth over the last part of the night: 0 = awake, 1 = deep.
    private let depth: [Double] = [0.35, 0.8, 0.95, 0.9, 0.5, 0.25, 0.3, 0.75, 0.9, 0.7, 0.35, 0.15, 0.3, 0.6, 0.45]
    private let wakeIndex = 11
    private let windowStart = 0.62

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            GeometryReader { geo in
                let w = geo.size.width, h = geo.size.height
                let point = { (i: Int) -> CGPoint in
                    CGPoint(x: w * Double(i) / Double(depth.count - 1), y: 8 + (h - 16) * depth[i])
                }
                ZStack(alignment: .topLeading) {
                    // The wake window.
                    RoundedRectangle(cornerRadius: 10)
                        .fill(Theme.coral.opacity(0.18))
                        .frame(width: w * (1 - windowStart), height: h)
                        .offset(x: w * windowStart)
                    // Sleep depth line.
                    Path { path in
                        path.move(to: point(0))
                        for i in 1..<depth.count {
                            let p0 = point(i - 1), p1 = point(i)
                            let mid = (p0.x + p1.x) / 2
                            path.addCurve(to: p1, control1: CGPoint(x: mid, y: p0.y), control2: CGPoint(x: mid, y: p1.y))
                        }
                    }
                    .stroke(Theme.violet, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    // The moment we wake you.
                    Circle()
                        .fill(Theme.mint)
                        .frame(width: 16, height: 16)
                        .overlay(Circle().stroke(.black, lineWidth: 3))
                        .position(point(wakeIndex))
                }
            }
            .frame(height: 110)

            HStack {
                legend(color: Theme.violet, text: "Light ↑  Deep ↓")
                Spacer()
                legend(color: Theme.mint, text: "We wake you here")
            }
        }
        .padding(16)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Chart: sleep goes from light to deep and back in cycles. Inside your wake window, the alarm goes off at a light moment.")
    }

    private func legend(color: Color, text: String) -> some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(text).font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.secondary)
        }
    }
}
