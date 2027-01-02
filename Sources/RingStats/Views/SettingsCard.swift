import SwiftUI

/// The raised group the windows put related settings in, so every tab and
/// page shares one set of edges.
extension View {
    /// One row inside a card, as wide as the card.
    func settingsCardRow() -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
    }

    func settingsCard() -> some View {
        background(Palette.card)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Palette.separator, lineWidth: 1)
            }
    }
}

/// The line between two rows of a card.
struct SettingsCardDivider: View {
    var leadingInset: CGFloat = 14

    var body: some View {
        Divider()
            .overlay(Palette.separator)
            .padding(.leading, leadingInset)
    }
}

/// A small picture of a theme: its real background with a score on it, drawn
/// as the theme draws scores.
struct ThemePreview: View {
    let theme: AppTheme
    @Environment(\.textScale) private var textScale

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        ZStack {
            if theme == .landscape {
                Text("84")
                    .font(.system(size: (13 * textScale).rounded(), weight: .medium, design: .rounded))
                    .foregroundStyle(theme.primaryContent)
            } else {
                Circle()
                    .trim(from: 0, to: 0.84)
                    .stroke(theme.score, style: StrokeStyle(lineWidth: 2.5 * textScale, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .frame(width: (18 * textScale).rounded(), height: (18 * textScale).rounded())
            }
        }
        .frame(width: (60 * textScale).rounded(), height: (36 * textScale).rounded())
        .background { MenuPopoverBackground(theme: theme, showsVeil: false) }
        .clipShape(shape)
        .overlay { shape.strokeBorder(theme.outline, lineWidth: 1) }
        .accessibilityHidden(true)
    }
}
