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
        let c = theme.colors
        let live = isEnabled && isHovered
        let opacity = isEnabled ? 1 : Metrics.disabledOpacity
        let offset = isEnabled && isPressed ? Metrics.pressDepth : 0
        switch variant {
        case .primary:
            let fill = live ? c.accentHover : c.accent
            return ButtonAppearance(fill: fill, text: c.onAccent, border: fill, opacity: opacity, offset: offset)
        case .default:
            return ButtonAppearance(
                fill: nil, text: c.text100, border: live ? c.accentText : c.line300, opacity: opacity, offset: offset)
        case .quiet:
            return ButtonAppearance(
                fill: live ? c.bg300 : nil, text: live ? c.text100 : c.text200, border: nil,
                opacity: opacity, offset: offset)
        case .destructive:
            return ButtonAppearance(
                fill: live ? c.dangerSoft : nil, text: c.danger, border: live ? c.danger : c.line300,
                opacity: opacity, offset: offset)
        }
    }
}

/// The Workshop button: square corners, a 1px line, theme type and heights.
@available(macOS 14, *)
public struct WorkshopButtonStyle: ButtonStyle {
    public let variant: ButtonVariant
    public let size: ButtonSize

    public init(_ variant: ButtonVariant, size: ButtonSize = .regular) {
        self.variant = variant
        self.size = size
    }

    public func makeBody(configuration: Configuration) -> some View {
        WorkshopButtonBody(label: configuration.label, isPressed: configuration.isPressed, variant: variant, size: size)
    }
}

@available(macOS 14, *)
extension ButtonStyle where Self == WorkshopButtonStyle {
    /// A Workshop button in one of the four roles.
    public static func workshop(_ variant: ButtonVariant, size: ButtonSize = .regular) -> WorkshopButtonStyle {
        WorkshopButtonStyle(variant, size: size)
    }

    /// Source-compatible alias for ``workshop(_:size:)``.
    public static func helms(_ variant: ButtonVariant, size: ButtonSize = .regular) -> WorkshopButtonStyle {
        WorkshopButtonStyle(variant, size: size)
    }
}

@available(macOS 14, *)
struct WorkshopButtonBody<Label: View>: View {
    let label: Label
    let isPressed: Bool
    let variant: ButtonVariant
    let size: ButtonSize
    var isHoveredInitially = false
    @Environment(\.workshopTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered = false

    var body: some View {
        let look = ButtonAppearance.resolve(
            variant, theme: theme, isHovered: isHovered || isHoveredInitially, isPressed: isPressed,
            isEnabled: isEnabled)
        label
            .font(size == .small ? theme.font(\.small, weight: .medium) : theme.font(\.ui, weight: .medium))
            .lineLimit(1)
            // A button never gives up width to its neighbours: a cut label such as "Can…" is never acceptable.
            // A row that runs out of room must wrap or stack instead.
            .fixedSize(horizontal: true, vertical: false)
            .foregroundStyle(look.text.color)
            .padding(.horizontal, size == .small ? theme.space.s3 : theme.space.s4)
            .frame(minHeight: size == .small ? theme.size.controlSm : theme.size.control)
            .background(look.fill?.color ?? .clear)
            .overlay {
                if let border = look.border {
                    Rectangle().strokeBorder(border.color, lineWidth: Metrics.hairline)
                }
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
                    ]
                )
            )
    }
}
