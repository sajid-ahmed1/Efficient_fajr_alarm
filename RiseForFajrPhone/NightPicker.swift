import SwiftUI

/// Seven round buttons, one per evening.
struct NightPicker: View {
    @Binding var nights: Set<Int>

    /// Weekdays in the order the user's calendar shows them.
    private var weekdays: [Int] {
        let first = Calendar.current.firstWeekday
        return (0..<7).map { (first - 1 + $0) % 7 + 1 }
    }

    var body: some View {
        HStack(spacing: 6) {
            ForEach(weekdays, id: \.self) { day in
                let isOn = nights.contains(day)
                Button {
                    if !isOn { nights.insert(day) } else if nights.count > 1 { nights.remove(day) }
                } label: {
                    Text(Calendar.current.veryShortStandaloneWeekdaySymbols[day - 1])
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(isOn ? Color.black : Color.white)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background(isOn ? Theme.coral : Color.white.opacity(0.12), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(Calendar.current.standaloneWeekdaySymbols[day - 1]) night")
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
    }
}
