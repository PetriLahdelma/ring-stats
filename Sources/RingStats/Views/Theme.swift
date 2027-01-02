import AppKit
import SwiftUI
import RingStatsCore

/// The Ring Stats theme's colors and the windows' colors. Each token resolves
/// for the current appearance: the `Light` values by day and the `Dark`
/// values in Dark Mode. Landscape and Holographic keep their own fixed colors.
enum Palette {
    /// The light appearance. Contrast is measured on Canvas Warm.
    enum Light {
        static let canvasWarm = Color(red: 244 / 255, green: 241 / 255, blue: 236 / 255)
        static let separator = Color(red: 218 / 255, green: 211 / 255, blue: 202 / 255)
        static let signalBlue = Color(red: 55 / 255, green: 83 / 255, blue: 119 / 255)
        static let ink = Color(red: 24 / 255, green: 27 / 255, blue: 31 / 255)
        static let alert = Color(red: 224 / 255, green: 92 / 255, blue: 78 / 255)
        /// Alert red dark enough for small text on the warm canvas (at least 4.5:1).
        /// `alert` stays for icons, where 3:1 is the requirement.
        static let alertText = Color(red: 178 / 255, green: 58 / 255, blue: 46 / 255)
        static let onSignalBlue = Color.white
        static let card = Color.white.opacity(0.66)
    }

    /// Dark Mode. The canvas is the light appearance's Ink, and contrast is
    /// measured on it: text 14.3:1, text at 62% 6.2:1, Signal Blue 6.9:1,
    /// alert text 6.9:1, alert icon 4.8:1.
    enum Dark {
        static let canvas = Light.ink
        static let separator = Color(red: 56 / 255, green: 59 / 255, blue: 62 / 255)
        static let signalBlue = Color(red: 127 / 255, green: 166 / 255, blue: 216 / 255)
        static let ink = Color(red: 236 / 255, green: 233 / 255, blue: 228 / 255)
        static let alert = Color(red: 224 / 255, green: 92 / 255, blue: 78 / 255)
        static let alertText = Color(red: 242 / 255, green: 133 / 255, blue: 122 / 255)
        /// Ink on the lighter Signal Blue (6.9:1); white would be 2.5:1.
        static let onSignalBlue = Light.ink
        static let card = Color.white.opacity(0.06)
    }

    /// A color that follows the view's appearance.
    static func adaptive(_ light: Color, _ dark: Color) -> Color {
        adaptive(Variants(light: light, dark: dark, increasedLight: light, increasedDark: dark))
    }

    /// A color for each appearance, and for each with Increase Contrast on.
    struct Variants {
        let light: Color
        let dark: Color
        let increasedLight: Color
        let increasedDark: Color

        func color(dark isDark: Bool, increasedContrast: Bool) -> Color {
            switch (isDark, increasedContrast) {
            case (false, false): light
            case (true, false): dark
            case (false, true): increasedLight
            case (true, true): increasedDark
            }
        }
    }

    /// Resolved each time it is drawn, so an open window or the long-lived
    /// popover follows Increase Contrast without being rebuilt.
    static func adaptive(_ variants: Variants) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            NSColor(variants.color(
                dark: appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua,
                increasedContrast: AppTheme.increasesContrast
            ))
        })
    }

    /// A theme's own fixed color, faded until Increase Contrast is on.
    static func fixed(_ color: Color, increased: Color) -> Color {
        adaptive(Variants(light: color, dark: color, increasedLight: increased, increasedDark: increased))
    }

    static let canvasWarm = adaptive(Light.canvasWarm, Dark.canvas)
    /// Decorative by default; a clear line under Increase Contrast.
    static let separator = adaptive(Variants(
        light: Light.separator,
        dark: Dark.separator,
        increasedLight: Light.ink.opacity(0.62),
        increasedDark: Dark.ink.opacity(0.62)
    ))
    static let signalBlue = adaptive(Light.signalBlue, Dark.signalBlue)
    static let ink = adaptive(Light.ink, Dark.ink)
    static let alert = adaptive(Light.alert, Dark.alert)
    static let alertText = adaptive(Light.alertText, Dark.alertText)
    /// Text on a Signal Blue fill.
    static let onSignalBlue = adaptive(Light.onSignalBlue, Dark.onSignalBlue)
    /// Raised surfaces in the windows: the theme card, the callback URL, the
    /// diagnostics report.
    static let card = adaptive(Light.card, Dark.card)

    /// Captions and control glyphs in the light windows: 4.65:1 on the warm
    /// canvas, where the system secondary label color is only 3.88:1. Solid
    /// ink while Increase Contrast is on.
    static let secondaryInk = adaptive(Variants(
        light: Light.ink.opacity(0.62),
        dark: Dark.ink.opacity(0.62),
        increasedLight: Light.ink,
        increasedDark: Dark.ink
    ))

    /// The charging state beside the battery level in the Ring Stats theme.
    static let chargingInk = adaptive(Variants(
        light: Light.ink.opacity(0.68),
        dark: Dark.ink.opacity(0.68),
        increasedLight: Light.ink,
        increasedDark: Dark.ink
    ))

    static func secondaryInk(increasedContrast: Bool) -> Color {
        increasedContrast ? ink : ink.opacity(0.62)
    }

    /// The Holographic theme's text colors. Contrast is measured against the
    /// darkest pixel of the marble, pink `#F3B9DF`.
    enum Holographic {
        /// 11.7:1; details use it at 68% (5.4:1).
        static let ink = Color(red: 13 / 255, green: 15 / 255, blue: 16 / 255)
        /// 5.2:1, for failure text and the low-battery icon.
        static let alert = Color(red: 140 / 255, green: 42 / 255, blue: 31 / 255)
        static let secondary = Palette.fixed(ink.opacity(0.68), increased: ink)
        static let divider = Palette.fixed(ink.opacity(0.16), increased: ink.opacity(0.68))
    }

    enum Landscape {
        static let secondary = Palette.fixed(.white.opacity(0.78), increased: .white)
        static let divider = Palette.fixed(.white.opacity(0.28), increased: .white.opacity(0.78))
    }
}

extension AppTheme {
    var primaryContent: Color {
        switch self {
        case .ringStats: Palette.ink
        case .landscape: .white
        case .holographic: Palette.Holographic.ink
        }
    }

    /// Whether macOS's Increase Contrast setting is on. Faded text and control
    /// tokens become solid while it is.
    static var increasesContrast: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
    }

    var secondaryContent: Color {
        switch self {
        case .ringStats: Palette.secondaryInk
        case .landscape: Palette.Landscape.secondary
        case .holographic: Palette.Holographic.secondary
        }
    }

    /// The charging state beside the battery level.
    var chargingContent: Color {
        switch self {
        case .ringStats: Palette.chargingInk
        case .landscape: Palette.Landscape.secondary
        case .holographic: Palette.Holographic.secondary
        }
    }

    func secondaryContent(increasedContrast: Bool) -> Color {
        if increasedContrast { return primaryContent }
        return switch self {
        case .ringStats: Palette.ink.opacity(0.62)
        case .landscape: .white.opacity(0.78)
        case .holographic: Palette.Holographic.ink.opacity(0.68)
        }
    }

    var action: Color {
        switch self {
        case .ringStats: Palette.signalBlue
        case .landscape: .white
        case .holographic: Palette.Holographic.ink
        }
    }

    /// Text on a button filled with `action`: white on Signal Blue and on
    /// Holographic Ink (11.7:1), Ink on Landscape's white (15.3:1).
    var actionLabel: Color {
        switch self {
        case .ringStats: Palette.onSignalBlue
        case .holographic: .white
        case .landscape: Palette.Light.ink
        }
    }

    /// The appearance the theme asks for: Ring Stats follows the system,
    /// Landscape is always dark, Holographic always light.
    var preferredColorScheme: ColorScheme? {
        switch self {
        case .ringStats: nil
        case .landscape: .dark
        case .holographic: .light
        }
    }

    var divider: Color {
        switch self {
        case .ringStats: Palette.separator
        case .landscape: Palette.Landscape.divider
        case .holographic: Palette.Holographic.divider
        }
    }

    /// Failure and staleness text. Landscape uses a lighter tint that stays
    /// legible on the darkened photograph.
    var alert: Color {
        switch self {
        case .ringStats: Palette.alertText
        case .landscape: Color(red: 1, green: 212 / 255, blue: 204 / 255)
        case .holographic: Palette.Holographic.alert
        }
    }

    var score: Color {
        switch self {
        case .ringStats: Palette.signalBlue
        case .landscape: .white
        case .holographic: Palette.Holographic.ink
        }
    }
}

/// The user's chosen text size. macOS does not apply Dynamic Type to these
/// views, so Ring Stats scales its own type and the tile geometry around it.
enum TextSizePreference: String, CaseIterable, Identifiable, Sendable {
    case standard
    case large
    case extraLarge = "extra-large"
    case largest

    static let storageKey = "text-size"

    static func resolve(_ storedValue: String) -> TextSizePreference {
        TextSizePreference(rawValue: storedValue) ?? .standard
    }

    var id: String { rawValue }

    var title: String {
        switch self {
        case .standard: "Standard"
        case .large: "Large"
        case .extraLarge: "Extra Large"
        case .largest: "Largest"
        }
    }

    var scale: CGFloat {
        switch self {
        case .standard: 1
        case .large: 1.15
        case .extraLarge: 1.3
        // Twice the standard size, as WCAG 1.4.4 asks.
        case .largest: 2
        }
    }
}

extension EnvironmentValues {
    /// Multiplier for every text size and text-bearing dimension.
    @Entry var textScale: CGFloat = 1
}

/// Named sizes for the settings windows, matching macOS's own text styles at
/// the standard size.
enum ScaledTextStyle {
    case title
    case headline
    case body
    case callout
    case caption

    var baseSize: CGFloat {
        switch self {
        case .title: 17
        case .headline, .body: 13
        case .callout: 12
        case .caption: 10
        }
    }

    var defaultWeight: Font.Weight {
        switch self {
        case .title: .semibold
        case .headline: .bold
        case .body, .callout, .caption: .regular
        }
    }
}

private struct ScaledFont: ViewModifier {
    @Environment(\.textScale) private var scale
    let size: CGFloat
    let weight: Font.Weight
    let design: Font.Design

    func body(content: Content) -> some View {
        content.font(.system(size: (size * scale).rounded(), weight: weight, design: design))
    }
}

extension View {
    /// A fixed-size font that follows the Text Size preference.
    func scaledFont(size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default) -> some View {
        modifier(ScaledFont(size: size, weight: weight, design: design))
    }

    func scaledFont(_ style: ScaledTextStyle, weight: Font.Weight? = nil, design: Font.Design = .default) -> some View {
        modifier(ScaledFont(size: style.baseSize, weight: weight ?? style.defaultWeight, design: design))
    }

    /// A window's or setup step's title, which VoiceOver lists as a heading.
    func windowTitle() -> some View {
        scaledFont(.title)
            .accessibilityAddTraits(.isHeader)
            .accessibilityHeading(.h1)
    }

    /// The title of a group of settings, also a heading.
    func sectionTitle() -> some View {
        scaledFont(.headline)
            .accessibilityAddTraits(.isHeader)
            .accessibilityHeading(.h2)
    }

    /// Lets a line of text be clicked up to `vertical` points above and below
    /// it, so a small link or button meets the 24-point target without
    /// taking more room.
    func expandedHitArea(vertical: CGFloat = 6) -> some View {
        padding(.vertical, vertical)
            .contentShape(Rectangle())
            .padding(.vertical, -vertical)
    }

    /// Describes a web link to VoiceOver as a button that opens the browser.
    /// A SwiftUI link has no content of its own there, so VoiceOver adds
    /// "content is empty" to its name.
    func readsAsButton() -> some View {
        accessibilityRemoveTraits(.isLink)
            .accessibilityAddTraits(.isButton)
            .accessibilityHint("Opens in your browser")
    }

    /// Reads the stored Text Size preference and applies it to this subtree.
    /// Every window root and the popover shell use it.
    func followsTextSizePreference() -> some View {
        modifier(TextSizePreferenceReader())
    }
}

private struct TextSizePreferenceReader: ViewModifier {
    @AppStorage(TextSizePreference.storageKey) private var stored = TextSizePreference.standard.rawValue

    func body(content: Content) -> some View {
        content.environment(\.textScale, TextSizePreference.resolve(stored).scale)
    }
}
