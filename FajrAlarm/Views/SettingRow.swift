import SwiftUI

/// A compact settings row: name on the left, current value on the right.
/// Tapping it opens the list of choices.
struct SettingRow<Value: Hashable>: View {
    let title: String
    @Binding var selection: Value
    let options: [Value]
    let label: (Value) -> String

    var body: some View {
        NavigationLink {
            OptionList(title: title, selection: $selection, options: options, label: label)
        } label: {
            // Long values go under the name instead of being cut off.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 6) {
                    Text(title)
                    Spacer(minLength: 6)
                    value
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                    value
                }
            }
            .font(.system(size: 14, weight: .medium))
            .lineLimit(1)
        }
    }

    private var value: some View {
        Text(label(selection)).foregroundStyle(Theme.coral)
    }
}

private struct OptionList<Value: Hashable>: View {
    let title: String
    @Binding var selection: Value
    let options: [Value]
    let label: (Value) -> String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollViewReader { proxy in
            List(options, id: \.self) { option in
                Button {
                    selection = option
                    dismiss()
                } label: {
                    HStack {
                        Text(label(option))
                        Spacer(minLength: 4)
                        if option == selection {
                            Image(systemName: "checkmark").foregroundStyle(Theme.coral)
                        }
                    }
                    .font(.system(size: 14, weight: .medium))
                }
                .accessibilityAddTraits(option == selection ? .isSelected : [])
            }
            .environment(\.defaultMinListRowHeight, 32)
            .onAppear { proxy.scrollTo(selection, anchor: .center) }
        }
        .navigationTitle(title)
    }
}
