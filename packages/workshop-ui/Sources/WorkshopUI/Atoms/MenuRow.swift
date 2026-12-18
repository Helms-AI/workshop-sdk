import SwiftUI
import UIBase
import WorkshopTheme

/// Hoverable, keyboard-accessible menu/command row with optional leading icon, shortcut keycap, checkmark, and trailing slot.
@available(macOS 14, *)
public struct MenuRow<Trailing: View>: InspectableComponent {
    private let title: String
    private let systemName: String?
    private let shortcut: String?
    private let isSelected: Bool
    private let trailing: Trailing
    private let action: () -> Void

    @Environment(\.adeTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered = false
    @FocusState private var isFocused: Bool

    public init(
        _ title: String,
        systemName: String? = nil,
        shortcut: String? = nil,
        isSelected: Bool = false,
        action: @escaping () -> Void,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.title = title
        self.systemName = systemName
        self.shortcut = shortcut
        self.isSelected = isSelected
        self.action = action
        self.trailing = trailing()
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "menu-row.\(TextInput.slug(title))",
            name: title,
            atomicLevel: .atom,
            kind: .control
        )
    }

    public var componentBody: some View {
        let liveHover = isEnabled && isHovered
        let background: Color = {
            if isSelected {
                return theme.color(\.accentSoft)
            }
            return liveHover ? theme.color(\.bg300) : .clear
        }()
        let textColor = isSelected ? theme.color(\.accentText) : theme.color(\.text100)
        let iconColor = isSelected ? theme.color(\.accentText) : theme.color(\.text200)

        Button(action: action) {
            HStack(spacing: theme.space.s2) {
                if let systemName {
                    Image(systemName: systemName)
                        .font(theme.font(\.caption))
                        .foregroundStyle(iconColor)
                        .frame(width: theme.size.icon)
                        .accessibilityHidden(true)
                }

                Text(verbatim: title)
                    .font(theme.font(\.small, weight: isSelected ? .medium : .regular))
                    .foregroundStyle(textColor)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)

                trailing

                if let shortcut, !shortcut.isEmpty {
                    Keycap(shortcut)
                }

                if isSelected {
                    Image(systemName: "checkmark")
                        .font(theme.font(\.axis, weight: .bold))
                        .foregroundStyle(theme.color(\.accentText))
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, theme.space.s2)
            .frame(maxWidth: .infinity, minHeight: theme.size.controlSm, alignment: .leading)
            .background(background)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focused($isFocused)
        .focusRing(isFocused: isFocused)
        .opacity(isEnabled ? 1 : Metrics.disabledOpacity)
        .animation(Motion.animation(\.fast, in: theme, reduceMotion: reduceMotion), value: isHovered)
        .onHover { isHovered = $0 }
        .workshopCursor(.pointingHand)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

@available(macOS 14, *)
extension MenuRow where Trailing == EmptyView {
    public init(
        _ title: String,
        systemName: String? = nil,
        shortcut: String? = nil,
        isSelected: Bool = false,
        action: @escaping () -> Void
    ) {
        self.init(
            title,
            systemName: systemName,
            shortcut: shortcut,
            isSelected: isSelected,
            action: action,
            trailing: { EmptyView() }
        )
    }
}

#if DEBUG
#Preview("MenuRow") {
    ThemeGallery {
        VStack(alignment: .leading, spacing: 2) {
            MenuRow("Open Command Palette", systemName: "command", shortcut: "⌘K") {}
            MenuRow("Helms Default", systemName: "paintpalette", isSelected: true) {}
            MenuRow("Export Diagnostics", systemName: "square.and.arrow.up", shortcut: "⇧⌘E") {} trailing: {
                Tag("JSON", tone: .neutral)
            }
        }
    }
}
#endif
