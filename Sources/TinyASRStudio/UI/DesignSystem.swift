import AppKit
import SwiftUI

/// Design tokens shared by every view. Views reference these and never inline a color,
/// font size, radius, or spacing value.
enum Theme {
    // MARK: Color

    /// Interactive text, icons, and control tint.
    static let primary = dynamic(light: 0x0066CC, dark: 0x2997FF)
    /// Fill behind white button labels, in both appearances.
    static let actionFill = Color(nsColor: NSColor(hex: 0x0066CC))
    static let primaryFocus = dynamic(light: 0x0071E3, dark: 0x2997FF)
    static let ink = dynamic(light: 0x1D1D1F, dark: 0xFFFFFF)
    static let inkMuted = dynamic(light: 0x333333, dark: 0xCCCCCC)
    static let controlBorder = Color(nsColor: NSColor(hex: 0x7A7A7A))
    static let canvas = dynamic(light: 0xFFFFFF, dark: 0x272729)
    static let parchment = dynamic(light: 0xF5F5F7, dark: 0x252527)
    static let hairline = dynamic(light: 0xE0E0E0, dark: 0x48484A)
    /// Recording, errors, and destructive actions. Always paired with text or an icon.
    static let critical = dynamic(light: 0xD70015, dark: 0xFF6961)
    static let criticalFill = Color(nsColor: NSColor(hex: 0xD70015))
    /// Darkens in both appearances so labels keep at least 4.5:1 while hovered.
    static let hover = dynamic(light: 0x000000, dark: 0x000000, lightAlpha: 0.04, darkAlpha: 0.25)
    static let hoverOnFill = Color.black.opacity(0.15)

    // MARK: Typography (the system font applies SF's own tracking at each size)

    static let heroDisplay = Font.system(size: 56, weight: .semibold)
    static let displayLarge = Font.system(size: 40, weight: .semibold)
    static let displayMedium = Font.system(size: 34, weight: .semibold)
    static let tagline = Font.system(size: 21, weight: .semibold)
    static let bodyStrong = Font.system(size: 17, weight: .semibold)
    static let body = Font.system(size: 17)
    static let captionStrong = Font.system(size: 14, weight: .semibold)
    static let caption = Font.system(size: 14)
    static let finePrint = Font.system(size: 12)
    /// Brings 17pt body text to the 1.47 reading line height.
    static let bodyLineSpacing: CGFloat = 5

    // MARK: Spacing

    static let xxs: CGFloat = 4
    static let xs: CGFloat = 8
    static let sm: CGFloat = 12
    static let md: CGFloat = 17
    static let lg: CGFloat = 24

    // MARK: Radius

    static let radiusSmall: CGFloat = 8
    static let radiusLarge: CGFloat = 18

    private static func dynamic(
        light: UInt32,
        dark: UInt32,
        lightAlpha: CGFloat = 1,
        darkAlpha: CGFloat = 1
    ) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
                ? NSColor(hex: dark, alpha: darkAlpha)
                : NSColor(hex: light, alpha: lightAlpha)
        })
    }
}

private extension NSColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha
        )
    }
}

// MARK: - Buttons

/// Capsule action button: filled for the primary action, outlined when `fill` is nil.
struct PillButtonStyle: ButtonStyle {
    var fill: Color? = Theme.actionFill
    var compact = true

    func makeBody(configuration: Configuration) -> some View {
        PillButtonBody(configuration: configuration, fill: fill, compact: compact)
    }
}

private struct PillButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let fill: Color?
    let compact: Bool
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovering = false

    var body: some View {
        configuration.label
            .font(compact ? Theme.caption : Theme.body)
            .lineLimit(1)
            .foregroundStyle(fill == nil ? Theme.primary : Color.white)
            .padding(.horizontal, compact ? 15 : 22)
            .padding(.vertical, compact ? 8 : 11)
            .background(hoverFill, in: Capsule())
            .background(fill ?? Theme.canvas, in: Capsule())
            .overlay {
                if fill == nil {
                    Capsule().strokeBorder(Theme.primary, lineWidth: 1)
                }
            }
            .contentShape(Capsule())
            .contentShape(.focusEffect, Capsule())
            .opacity(isEnabled ? 1 : 0.4)
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .onHover { isHovering = $0 }
    }

    private var hoverFill: Color {
        guard isHovering && isEnabled else { return .clear }
        return fill == nil ? Theme.hover : Theme.hoverOnFill
    }
}

/// Borderless text, icon, and row button with a hover fill and a 24pt minimum target.
struct QuietButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        QuietButtonBody(configuration: configuration)
    }
}

private struct QuietButtonBody: View {
    let configuration: ButtonStyleConfiguration
    @State private var isHovering = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.radiusSmall, style: .continuous)
        configuration.label
            .foregroundStyle(Theme.primary)
            .padding(.horizontal, Theme.xs)
            .padding(.vertical, Theme.xxs)
            .frame(minWidth: 24, minHeight: 24)
            .background(isHovering ? Theme.hover : .clear, in: shape)
            .contentShape(shape)
            .contentShape(.focusEffect, shape)
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .onHover { isHovering = $0 }
    }
}

extension ButtonStyle where Self == PillButtonStyle {
    static var primaryPill: PillButtonStyle { PillButtonStyle() }
    static var secondaryPill: PillButtonStyle { PillButtonStyle(fill: nil) }
}

extension ButtonStyle where Self == QuietButtonStyle {
    static var quiet: QuietButtonStyle { QuietButtonStyle() }
}

// MARK: - Search field

struct SearchField: View {
    let prompt: String
    @Binding var text: String
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: Theme.xs) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Theme.inkMuted)
                .accessibilityHidden(true)
            TextField(prompt, text: $text)
                .textFieldStyle(.plain)
                .foregroundStyle(Theme.ink)
                .focused($isFocused)
        }
        .font(Theme.caption)
        .padding(.horizontal, Theme.sm)
        .padding(.vertical, Theme.xs)
        .background(Theme.canvas, in: Capsule())
        .overlay {
            Capsule().strokeBorder(
                isFocused ? Theme.primaryFocus : Theme.controlBorder,
                lineWidth: isFocused ? 2 : 1
            )
        }
        .contentShape(Capsule())
        .onTapGesture { isFocused = true }
    }
}

// MARK: - Surfaces and text

extension View {
    /// Liquid Glass on macOS 26 and later, frosted parchment before. For controls that float
    /// over content only: content itself sits on `canvas`, and glass is never stacked on glass.
    @ViewBuilder
    func glassSurface() -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.radiusLarge, style: .continuous)
        // The compiler check keeps Xcode 16, whose SDK has no glassEffect, able to build.
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            // Tinted so fixed ink text stays legible over whatever scrolls beneath.
            glassEffect(.regular.tint(Theme.parchment.opacity(0.6)), in: shape)
        } else {
            frostedSurface(in: shape)
        }
        #else
        frostedSurface(in: shape)
        #endif
    }

    private func frostedSurface(in shape: RoundedRectangle) -> some View {
        background(Theme.parchment.opacity(0.8), in: shape)
            .background(.ultraThinMaterial, in: shape)
            .overlay { shape.strokeBorder(Theme.hairline, lineWidth: 1) }
    }

    /// A glass control bar inset from the window edges, for use inside `safeAreaInset`.
    func floatingBar() -> some View {
        padding(.horizontal, Theme.md)
            .padding(.vertical, Theme.sm)
            .glassSurface()
            .padding(Theme.sm)
    }

    /// Solid content card: canvas, hairline border, no shadow.
    func utilityCard() -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.radiusLarge, style: .continuous)
        return padding(Theme.md)
            .background(Theme.canvas, in: shape)
            .overlay { shape.strokeBorder(Theme.hairline, lineWidth: 1) }
    }

    /// Small non-interactive label. `selected` marks the active one in a group.
    func chip(selected: Bool = false) -> some View {
        font(Theme.finePrint)
            .foregroundStyle(Theme.ink)
            .lineLimit(1)
            .padding(.horizontal, Theme.xs)
            .padding(.vertical, Theme.xxs)
            .background(Theme.canvas, in: Capsule())
            .overlay {
                Capsule().strokeBorder(
                    selected ? Theme.primaryFocus : Theme.hairline,
                    lineWidth: selected ? 2 : 1
                )
            }
    }

    /// Maps the hierarchical text styles to the ink tokens. Leave it off anything
    /// holding a selectable `List`, whose rows must turn white on the selection color.
    func studioText() -> some View {
        foregroundStyle(Theme.ink, Theme.inkMuted, Theme.inkMuted)
    }

    /// Row text that turns white when its `List` row has the emphasized selection.
    func listRowForeground(_ color: Color = Theme.inkMuted) -> some View {
        modifier(ListRowForeground(color: color))
    }
}

private struct ListRowForeground: ViewModifier {
    let color: Color
    @Environment(\.backgroundProminence) private var prominence

    func body(content: Content) -> some View {
        content.foregroundStyle(prominence == .increased ? .white : color)
    }
}
