import SwiftUI
import UIBase
import WorkshopTheme

/// Square icon-only button style with `bg300` hover fill, selected `accentSoft`/`accentText` state, and focus ring.
@available(macOS 14, *)
public struct IconButtonStyle: ButtonStyle {
    public let size: ButtonSize
    public let isSelected: Bool

    public init(size: ButtonSize = .small, isSelected: Bool = false) {
        self.size = size
        self.isSelected = isSelected
    }

    public func makeBody(configuration: Configuration) -> some View {
        IconButtonBody(
            label: configuration.label,
            isPressed: configuration.isPressed,
            size: size,
            isSelected: isSelected
        )
    }
}

@available(macOS 14, *)
extension ButtonStyle where Self == IconButtonStyle {
    /// Workshop square icon button style.
    public static func iconButton(
        size: ButtonSize = .small,
        isSelected: Bool = false
    ) -> IconButtonStyle {
        IconButtonStyle(size: size, isSelected: isSelected)
    }
}

@available(macOS 14, *)
private struct IconButtonBody<Label: View>: View {
    let label: Label
    let isPressed: Bool
    let size: ButtonSize
    let isSelected: Bool
    @Environment(\.adeTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered = false
    @FocusState private var isFocused: Bool

    var body: some View {
        let dimension = size == .small ? theme.size.controlSm : theme.size.control
        let liveHover = isEnabled && isHovered
        let fill: Color = {
            if isSelected {
                return theme.color(\.accentSoft)
            }
            return liveHover ? theme.color(\.bg300) : .clear
        }()
        let foreground: Color = {
            if isSelected {
                return theme.color(\.accentText)
            }
            return liveHover ? theme.color(\.text100) : theme.color(\.text200)
        }()

        label
            .font(size == .small ? theme.font(\.caption, weight: .medium) : theme.font(\.ui, weight: .medium))
            .foregroundStyle(foreground)
            .frame(width: dimension, height: dimension)
            .background(fill)
            .overlay {
                if isSelected {
                    Rectangle().strokeBorder(theme.color(\.accent), lineWidth: Metrics.hairline)
                }
            }
            .contentShape(Rectangle())
            .focused($isFocused)
            .focusRing(isFocused: isFocused)
            .opacity(isEnabled ? 1 : Metrics.disabledOpacity)
            .offset(y: isEnabled && isPressed ? Metrics.pressDepth : 0)
            .animation(Motion.animation(\.fast, in: theme, reduceMotion: reduceMotion), value: isHovered)
            .onHover { isHovered = $0 }
            .workshopCursor(.pointingHand)
    }
}

/// Accessible square icon button with tooltip and inspectable atom descriptor.
@available(macOS 14, *)
public struct IconButton: InspectableComponent {
    private let systemName: String
    private let accessibilityLabelText: String
    private let size: ButtonSize
    private let isSelected: Bool
    private let action: () -> Void

    public init(
        systemName: String,
        accessibilityLabel: String,
        size: ButtonSize = .small,
        isSelected: Bool = false,
        action: @escaping () -> Void
    ) {
        self.systemName = systemName
        self.accessibilityLabelText = accessibilityLabel
        self.size = size
        self.isSelected = isSelected
        self.action = action
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "icon-button.\(TextInput.slug(accessibilityLabelText))",
            name: accessibilityLabelText,
            atomicLevel: .atom,
            kind: .control
        )
    }

    public var componentBody: some View {
        Button(action: action) {
            Image(systemName: systemName)
        }
        .buttonStyle(.iconButton(size: size, isSelected: isSelected))
        .help(accessibilityLabelText)
        .accessibilityLabel(accessibilityLabelText)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

#if DEBUG
#Preview("IconButton") {
    ThemeGallery {
        HStack(spacing: 8) {
            IconButton(systemName: "arrow.clockwise", accessibilityLabel: "Refresh") {}
            IconButton(systemName: "sidebar.left", accessibilityLabel: "Toggle Sidebar", isSelected: true) {}
            IconButton(systemName: "gearshape", accessibilityLabel: "Settings", size: .regular) {}
        }
    }
}
#endif
