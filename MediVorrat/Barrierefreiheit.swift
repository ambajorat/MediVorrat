import SwiftUI

// MARK: - Barrierefreiheit (gemeinsame Bausteine, wie in Blase & Darm 4.26)

/// Feste Punktgröße, die trotzdem mit der Textgröße aus den iOS-Einstellungen
/// mitwächst. Ersatz für `.font(.system(size:))`, das nicht skaliert.
private struct ScaledFont: ViewModifier {
    @ScaledMetric private var size: CGFloat
    let weight: Font.Weight
    let design: Font.Design

    init(size: CGFloat, weight: Font.Weight, design: Font.Design, relativeTo style: Font.TextStyle) {
        _size = ScaledMetric(wrappedValue: size, relativeTo: style)
        self.weight = weight
        self.design = design
    }

    func body(content: Content) -> some View {
        content.font(.system(size: size, weight: weight, design: design))
    }
}

extension View {
    func scaledFont(_ size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default,
                    relativeTo style: Font.TextStyle = .body) -> some View {
        modifier(ScaledFont(size: size, weight: weight, design: design, relativeTo: style))
    }

    /// Feste Raster (Kacheln, Tab-Leiste) wachsen bis zur ersten
    /// Bedienungshilfen-Größe mit — darüber würden sie zerfallen.
    func tileTypeLimit() -> some View {
        dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    /// Auswahl-Element für VoiceOver: eigenes Label, Ausgewählt-Status als Trait.
    func selectionTile(_ label: Text, selected: Bool) -> some View {
        accessibilityLabel(label)
            .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

extension Color {
    /// Mit eigener Variante für „Kontrast erhöhen“ (Bedienungshilfen → Anzeige & Textgröße).
    init(light: Color, dark: Color, highContrastLight: Color, highContrastDark: Color) {
        self.init(uiColor: UIColor { traits in
            let high = traits.accessibilityContrast == .high
            if traits.userInterfaceStyle == .dark {
                return UIColor(high ? highContrastDark : dark)
            }
            return UIColor(high ? highContrastLight : light)
        })
    }
}
