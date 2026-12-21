import SwiftUI

/// The app's look: black screens, bright flat accents, chunky rounded type.
enum Theme {
    static let coral = Color(red: 1.0, green: 0.42, blue: 0.29)    // #FF6B4A
    static let violet = Color(red: 0.55, green: 0.42, blue: 1.0)   // #8B6CFF
    static let mint = Color(red: 0.24, green: 0.86, blue: 0.59)    // #3DDC97
    static let card = Color(red: 0.11, green: 0.11, blue: 0.14)    // #1C1C24
    static let secondary = Color(red: 0.66, green: 0.66, blue: 0.72)

    static func display(_ size: CGFloat) -> Font {
        .system(size: size, weight: .heavy, design: .rounded)
    }
}

/// Full-width coral pill button.
struct PopButtonStyle: ButtonStyle {
    var color: Color = Theme.coral
    var height: CGFloat = 44
    var fontSize: CGFloat = 16

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: fontSize, weight: .bold))
            .foregroundStyle(.black)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(color, in: Capsule())
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(.spring(duration: 0.2), value: configuration.isPressed)
    }
}

/// Page dots for onboarding.
struct PageDots: View {
    let count: Int
    let current: Int

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<count, id: \.self) { i in
                Capsule()
                    .fill(i == current ? Theme.coral : Color.white.opacity(0.2))
                    .frame(width: i == current ? 12 : 5, height: 5)
            }
        }
        .accessibilityHidden(true)
    }
}
