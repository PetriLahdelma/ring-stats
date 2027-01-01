import SwiftUI

/// A pop-up choice whose text follows the Text size setting. The system
/// pop-up button always draws 13-point text, so above the standard size this
/// draws its own button over the same menu.
struct ScaledPicker<Option: Hashable>: View {
    let label: String
    @Binding var selection: Option
    let options: [Option]
    let title: (Option) -> String
    @Environment(\.textScale) private var textScale

    init(_ label: String, selection: Binding<Option>, options: [Option], title: @escaping (Option) -> String) {
        self.label = label
        _selection = selection
        self.options = options
        self.title = title
    }

    private var picker: some View {
        Picker(label, selection: $selection) {
            ForEach(options, id: \.self) { Text(title($0)).tag($0) }
        }
    }

    var body: some View {
        if textScale == 1 {
            picker
                // Hidden from view only; VoiceOver still reads the label.
                .labelsHidden()
                .fixedSize()
        } else {
            Menu {
                picker
                    .pickerStyle(.inline)
                    .labelsHidden()
            } label: {
                HStack(spacing: 8) {
                    Text(title(selection))
                    Image(systemName: "chevron.up.chevron.down")
                        .accessibilityHidden(true)
                }
            }
            .menuStyle(.button)
            .menuIndicator(.hidden)
            .buttonStyle(.secondaryAction)
            .fixedSize()
            .accessibilityLabel(label)
            .accessibilityValue(title(selection))
        }
    }
}

extension View {
    /// Larger switches, checkboxes, and fields beside text from Extra Large
    /// up.
    func scaledControls() -> some View {
        modifier(ScaledControls())
    }
}

private struct ScaledControls: ViewModifier {
    @Environment(\.textScale) private var textScale

    func body(content: Content) -> some View {
        content.controlSize(textScale >= 1.3 ? .large : .regular)
    }
}
