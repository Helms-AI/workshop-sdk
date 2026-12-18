import SwiftUI
import UIBase
import WorkshopTheme

/// A toolbar button that opens a themed floating popover.
///
/// Uses a disclosure `chevron.down`, closes on Escape, and propagates `@Environment(\.adeTheme)`.
@available(macOS 14, *)
public struct ToolbarPopover<Label: View, Content: View>: InspectableComponent {
    public static var chevronSymbol: String { "chevron.down" }

    public let accessibilityName: String
    public let width: CGFloat
    public let radius: KeyPath<ThemeTokens.Radius, Double>
    private let label: Label
    private let content: (_ close: @escaping () -> Void) -> Content

    @Environment(\.adeTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled
    @State private var isOpen = false
    @State private var isHovered = false

    public init(
        accessibilityName: String,
        width: CGFloat = 260,
        radius: KeyPath<ThemeTokens.Radius, Double> = \.square,
        @ViewBuilder label: () -> Label,
        @ViewBuilder content: @escaping (_ close: @escaping () -> Void) -> Content
    ) {
        self.accessibilityName = accessibilityName
        self.width = width
        self.radius = radius
        self.label = label()
        self.content = content
    }

    public var componentDescriptor: ComponentDescriptor {
        let slug = accessibilityName.lowercased().replacingOccurrences(of: " ", with: "-")
        return ComponentDescriptor(
            id: "toolbar-popover.\(slug)",
            name: accessibilityName,
            atomicLevel: .molecule,
            kind: .control,
            properties: [
                ComponentProperty(name: "width", value: "\(Int(width))"),
            ]
        )
    }

    public var componentBody: some View {
        let cornerRadius = theme.radius[keyPath: radius]
        let shape = RoundedRectangle(cornerRadius: cornerRadius)

        Button {
            isOpen.toggle()
        } label: {
            HStack(spacing: theme.space.s1_5) {
                label
                Image(systemName: Self.chevronSymbol)
                    .font(theme.font(\.axis, weight: .semibold))
                    .foregroundStyle(theme.color(\.text200))
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, theme.space.s2)
            .frame(height: theme.size.controlSm)
            .background((isHovered || isOpen) && isEnabled ? theme.color(\.bg300) : .clear, in: shape)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(isEnabled ? 1 : Metrics.disabledOpacity)
        .animation(Motion.animation(\.fast, in: theme, reduceMotion: reduceMotion), value: isHovered)
        .onHover { isHovered = $0 }
        .accessibilityLabel(accessibilityName)
        .help(accessibilityName)
        .popover(isPresented: $isOpen, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 0) {
                content { isOpen = false }
            }
            .padding(theme.space.s1_5)
            .frame(width: width)
            .background(theme.color(\.bg200))
            .environment(\.adeTheme, theme)
            .onExitCommand { isOpen = false }
        }
    }
}
