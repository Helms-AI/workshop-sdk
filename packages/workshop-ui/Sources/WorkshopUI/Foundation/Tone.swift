import SwiftUI
import WorkshopTheme

/// The meaning a component carries. Colour follows meaning, never decoration.
///
/// `danger` is a failure or error state and uses the design system's `rose` roles. Destructive buttons use the
/// separate `danger` role through ``ButtonVariant/destructive``.
@available(macOS 14, *)
public enum Tone: String, Sendable, CaseIterable, Equatable {
    case neutral, accent, success, warning, danger, info, signal, proposed
}

/// The three colours one tone resolves to in a theme.
@available(macOS 14, *)
public struct ToneStyle: Sendable, Equatable {
    /// Text, icon and light colour.
    public let foreground: ThemeColor
    /// The soft ground behind the content.
    public let ground: ThemeColor
    /// The 1px rule or bar colour.
    public let rule: ThemeColor
    /// Whether the rule is dashed. Only proposed parts use a dashed rule.
    public let isDashed: Bool

    public init(foreground: ThemeColor, ground: ThemeColor, rule: ThemeColor, isDashed: Bool) {
        self.foreground = foreground
        self.ground = ground
        self.rule = rule
        self.isDashed = isDashed
    }
}

@available(macOS 14, *)
extension ThemeTokens {
    /// Resolves a tone to its colours in this theme.
    public func style(for tone: Tone) -> ToneStyle {
        let c = colors
        switch tone {
        case .neutral:
            return ToneStyle(foreground: c.text200, ground: c.bg300, rule: c.line200, isDashed: false)
        case .accent:
            return ToneStyle(foreground: c.accentText, ground: c.accentSoft, rule: c.accent, isDashed: false)
        case .success:
            return ToneStyle(foreground: c.success, ground: c.successSoft, rule: c.success, isDashed: false)
        case .warning:
            return ToneStyle(foreground: c.warning, ground: c.warningSoft, rule: c.warning, isDashed: false)
        case .danger:
            return ToneStyle(foreground: c.rose, ground: c.roseSoft, rule: c.rose, isDashed: false)
        case .info:
            return ToneStyle(foreground: c.info, ground: c.infoSoft, rule: c.info, isDashed: false)
        case .signal:
            return ToneStyle(foreground: c.signal, ground: c.signalSoft, rule: c.signal, isDashed: false)
        case .proposed:
            return ToneStyle(foreground: c.text300, ground: c.bg200, rule: c.line300, isDashed: true)
        }
    }
}

/// Fixed metrics of the atom layer that the token contract does not name.
@available(macOS 14, *)
public enum Metrics {
    /// Every rule and border is one point wide.
    public static let hairline: Double = 1
    /// How far a pressed button sinks.
    public static let pressDepth: Double = 1
    /// The opacity of a disabled control.
    public static let disabledOpacity: Double = 0.5
    /// The dash pattern of a proposed or empty outline.
    public static let dash: [CGFloat] = [4, 3]
    /// Width of the keyboard focus ring stroke.
    public static let focusRingWidth: Double = 2
}

@available(macOS 14, *)
private struct SurfaceModifier: ViewModifier {
    let role: KeyPath<ThemeTokens.Colors, ThemeColor>
    let border: KeyPath<ThemeTokens.Colors, ThemeColor>?
    let radius: KeyPath<ThemeTokens.Radius, Double>
    let dashed: Bool
    @Environment(\.workshopTheme) private var theme

    func body(content: Content) -> some View {
        let cornerRadius = theme.radius[keyPath: radius]
        let shape = RoundedRectangle(cornerRadius: cornerRadius)
        content
            .background(theme.color(role), in: shape)
            .overlay {
                if let border {
                    shape.strokeBorder(
                        theme.color(border),
                        style: StrokeStyle(
                            lineWidth: Metrics.hairline,
                            dash: dashed ? Metrics.dash : []
                        )
                    )
                }
            }
            .clipShape(shape)
    }
}

@available(macOS 14, *)
private struct FocusRingModifier: ViewModifier {
    let isFocused: Bool
    @Environment(\.workshopTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .overlay {
                if isFocused {
                    Rectangle()
                        .strokeBorder(theme.color(\.focusRing), lineWidth: Metrics.focusRingWidth)
                        .allowsHitTesting(false)
                }
            }
            .animation(Motion.animation(\.fast, in: theme, reduceMotion: reduceMotion), value: isFocused)
    }
}

@available(macOS 14, *)
public extension View {
    /// Draws a square 1px border, solid or dashed.
    func surfaceBorder(_ color: ThemeColor, dashed: Bool = false) -> some View {
        overlay(
            Rectangle().strokeBorder(
                color.color,
                style: StrokeStyle(lineWidth: Metrics.hairline, dash: dashed ? Metrics.dash : [])
            )
        )
    }

    /// Styles a surface with a theme fill, optional hairline border, and theme corner radius.
    func surface(
        _ role: KeyPath<ThemeTokens.Colors, ThemeColor> = \.bg200,
        border: KeyPath<ThemeTokens.Colors, ThemeColor>? = \.line200,
        radius: KeyPath<ThemeTokens.Radius, Double> = \.square,
        dashed: Bool = false
    ) -> some View {
        modifier(SurfaceModifier(role: role, border: border, radius: radius, dashed: dashed))
    }

    /// Draws a 2pt keyboard focus ring using the active theme's `focusRing` token.
    func focusRing(isFocused: Bool) -> some View {
        modifier(FocusRingModifier(isFocused: isFocused))
    }
}

@available(macOS 14, *)
extension View {
    /// Internal compatibility helper forwarding to ``surfaceBorder(_:dashed:)``.
    func helmsBorder(_ color: ThemeColor, dashed: Bool = false) -> some View {
        surfaceBorder(color, dashed: dashed)
    }
}
