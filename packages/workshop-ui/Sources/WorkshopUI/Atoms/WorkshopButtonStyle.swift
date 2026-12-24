import SwiftUI
import UIBase
import WorkshopTheme

/// The four button roles. Use `primary` once per view, for the thing the view is for.
@available(macOS 14, *)
public enum ButtonVariant: String, Sendable, CaseIterable, Equatable {
    case primary
    case `default`
    case quiet
    case destructive
}

/// Button heights.
@available(macOS 14, *)
public enum ButtonSize: String, Sendable, CaseIterable, Equatable {
    /// 32pt, for forms and sheets.
    case regular
    /// 28pt, for dense rows and consoles.
    case small
}

/// What a button looks like in one interaction state.
@available(macOS 14, *)
public struct ButtonAppearance: Sendable, Equatable {
    public let fill: ThemeColor?
    public let text: ThemeColor
    public let border: ThemeColor?
    public let opacity: Double
    public let offset: Double

    /// Resolves the look of a button from its role and interaction state.
    public static func resolve(
        _ variant: ButtonVariant, theme: ThemeTokens, isHovered: Bool, isPressed: Bool, isEnabled: Bool
    ) -> ButtonAppearance {
        resolve(
            variant,
            theme: theme,
            isHovered: isHovered,
            isPressed: isPressed,
            isEnabled: isEnabled,
            isSelected: false
        )
    }

    /// Resolves the look of a button from its role, selection state, and interaction state.
    public static func resolve(
        _ variant: ButtonVariant,
        theme: ThemeTokens,
        isHovered: Bool,
        isPressed: Bool,
        isEnabled: Bool,
        isSelected: Bool
    ) -> ButtonAppearance {
        let c = theme.colors
        let live = isEnabled && isHovered
        let opacity = isEnabled ? 1 : Metrics.disabledOpacity
        let offset = isEnabled && isPressed ? Metrics.pressDepth : 0
        switch variant {
        case .primary:
            let fill = live ? c.accentHover : c.accent
            let border = live ? c.accentText : fill
            return ButtonAppearance(fill: fill, text: c.onAccent, border: border, opacity: opacity, offset: offset)
        case .default:
            if isSelected {
                return ButtonAppearance(
                    fill: c.accentSoft,
                    text: c.accentText,
                    border: c.accent,
                    opacity: opacity,
                    offset: offset
                )
            }
            return ButtonAppearance(
                fill: live ? c.bg300 : c.bg200,
                text: live ? c.accentText : c.text100,
                border: live ? c.accent : c.line300,
                opacity: opacity,
                offset: offset
            )
        case .quiet:
            if isSelected {
                return ButtonAppearance(
                    fill: c.accentSoft,
                    text: c.accentText,
                    border: c.accent,
                    opacity: opacity,
                    offset: offset
                )
            }
            return ButtonAppearance(
                fill: live ? c.bg300 : nil,
                text: live ? c.accentText : c.text200,
                border: live ? c.line200 : nil,
                opacity: opacity,
                offset: offset
            )
        case .destructive:
            return ButtonAppearance(
                fill: live ? c.dangerSoft : nil,
                text: c.danger,
                border: live ? c.danger : c.line300,
                opacity: opacity,
                offset: offset
            )
        }
    }
}

/// The Workshop button: square corners, a 1px line, theme type and heights.
@available(macOS 14, *)
public struct WorkshopButtonStyle: ButtonStyle {
    public let variant: ButtonVariant
    public let size: ButtonSize
    public let isSelected: Bool

    public init(_ variant: ButtonVariant, size: ButtonSize = .regular) {
        self.variant = variant
        self.size = size
        self.isSelected = false
    }

    public init(_ variant: ButtonVariant, size: ButtonSize, isSelected: Bool) {
        self.variant = variant
        self.size = size
        self.isSelected = isSelected
    }

    public func makeBody(configuration: Configuration) -> some View {
        WorkshopButtonBody(
            label: configuration.label,
            isPressed: configuration.isPressed,
            variant: variant,
            size: size,
            isSelected: isSelected
        )
    }
}

@available(macOS 14, *)
extension ButtonStyle where Self == WorkshopButtonStyle {
    /// A Workshop button in one of the four roles.
    public static func workshop(_ variant: ButtonVariant, size: ButtonSize = .regular) -> WorkshopButtonStyle {
        WorkshopButtonStyle(variant, size: size)
    }

    /// A Workshop button with an explicit selected accent highlight.
    public static func workshop(
        _ variant: ButtonVariant,
        size: ButtonSize,
        isSelected: Bool
    ) -> WorkshopButtonStyle {
        WorkshopButtonStyle(variant, size: size, isSelected: isSelected)
    }

    /// Source-compatible alias for ``workshop(_:size:)``.
    public static func helms(_ variant: ButtonVariant, size: ButtonSize = .regular) -> WorkshopButtonStyle {
        WorkshopButtonStyle(variant, size: size)
    }
}

private struct RequestColorsKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var usesRequestColors: Bool {
        get { self[RequestColorsKey.self] }
        set { self[RequestColorsKey.self] = newValue }
    }
}

@available(macOS 14, *)
extension View {
    /// Gives the primary buttons inside a card that asks for approval or an answer the theme's request colors.
    /// In a theme without its own request colors, nothing changes.
    public func requestColors() -> some View { environment(\.usesRequestColors, true) }
}

@available(macOS 14, *)
extension ButtonAppearance {
    /// The same button on a request card.
    func forRequest(_ variant: ButtonVariant, theme: ThemeTokens, isHovered: Bool, isEnabled: Bool) -> ButtonAppearance {
        let c = theme.colors
        guard variant == .primary, c.requestFill != c.accent else { return self }
        let border = isEnabled && isHovered ? c.text100 : c.requestFill
        return ButtonAppearance(fill: c.requestFill, text: c.onRequest, border: border, opacity: opacity, offset: offset)
    }
}

@available(macOS 14, *)
struct WorkshopButtonBody<Label: View>: View {
    let label: Label
    let isPressed: Bool
    let variant: ButtonVariant
    let size: ButtonSize
    var isSelected = false
    var isHoveredInitially = false
    /// Lets a title that is wider than its container take more lines.
    var wrapsLabel = false
    @Environment(\.workshopTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.usesRequestColors) private var usesRequestColors
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered = false

    var body: some View {
        let plain = ButtonAppearance.resolve(
            variant,
            theme: theme,
            isHovered: isHovered || isHoveredInitially,
            isPressed: isPressed,
            isEnabled: isEnabled,
            isSelected: isSelected
        )
        let look = usesRequestColors
            ? plain.forRequest(variant, theme: theme, isHovered: isHovered || isHoveredInitially, isEnabled: isEnabled) : plain
        label
            .font(size == .small ? theme.font(\.small, weight: .medium) : theme.font(\.ui, weight: .medium))
            .lineLimit(wrapsLabel ? nil : 1)
            .multilineTextAlignment(.leading)
            // A button never gives up width to its neighbours: a cut label such as "Can…" is never acceptable.
            // A row that runs out of room must wrap or stack instead.
            .fixedSize(horizontal: !wrapsLabel, vertical: wrapsLabel)
            .foregroundStyle(look.text.color)
            .padding(.vertical, wrapsLabel ? theme.space.s1 : 0)
            .padding(.horizontal, size == .small ? theme.space.s3 : theme.space.s4)
            .frame(minHeight: size == .small ? theme.size.controlSm : theme.size.control)
            .background(look.fill?.color ?? .clear)
            .overlay {
                if let border = look.border {
                    Rectangle().strokeBorder(border.color, lineWidth: Metrics.hairline)
                }
            }
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(isSelected ? theme.color(\.accent) : .clear)
                    .frame(height: theme.space.s0_5)
            }
            .contentShape(Rectangle())
            .opacity(look.opacity)
            .offset(y: look.offset)
            .animation(Motion.animation(\.base, in: theme, reduceMotion: reduceMotion), value: isHovered)
            .onHover { isHovered = $0 }
            .workshopCursor(.pointingHand)
            .inspectable(
                ComponentDescriptor(
                    id: "atom.button.\(variant.rawValue)",
                    name: "Button (\(variant.rawValue))",
                    atomicLevel: .atom,
                    kind: .control,
                    properties: [
                        ComponentProperty(name: "variant", value: variant.rawValue, group: "style"),
                        ComponentProperty(name: "size", value: size.rawValue, group: "style"),
                        ComponentProperty(name: "selected", value: isSelected ? "true" : "false", group: "state"),
                    ]
                )
            )
    }
}
