import SwiftUI
import UIBase
import WorkshopTheme

/// The three looks of a selectable row.
@available(macOS 14, *)
public enum SelectableRowState: String, Sendable, CaseIterable, Equatable {
    case rest, hover, selected

    /// The state from selection and pointer. Selection wins over hover.
    public static func resolve(isSelected: Bool, isHovered: Bool) -> SelectableRowState {
        isSelected ? .selected : (isHovered ? .hover : .rest)
    }
}

/// The colours of a selectable row in one state.
@available(macOS 14, *)
public struct SelectableRowAppearance: Sendable, Equatable {
    public let fill: ThemeColor?
    public let text: ThemeColor
    /// The accent bar on the leading edge. Only a selected row has one.
    public let bar: ThemeColor?

    public static func resolve(_ state: SelectableRowState, theme: ThemeTokens) -> SelectableRowAppearance {
        let c = theme.colors
        switch state {
        case .rest: return SelectableRowAppearance(fill: nil, text: c.text100, bar: nil)
        case .hover: return SelectableRowAppearance(fill: c.bg300, text: c.text100, bar: nil)
        case .selected: return SelectableRowAppearance(fill: c.accentSoft, text: c.accentText, bar: c.accent)
        }
    }
}

/// A row that fills on hover over `duration.fast` and adds an accent bar when selected.
@available(macOS 14, *)
public struct SelectableRow<Content: View>: InspectableComponent {
    private let isSelected: Bool
    private let accessibilityName: String
    private let action: () -> Void
    private let content: Content
    private let isHoveredInitially: Bool
    @Environment(\.workshopTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered = false

    /// - Parameters:
    ///   - isSelected: Whether this row is the current selection. The caller owns selection.
    ///   - accessibilityName: The row's spoken name.
    ///   - action: Selects the row.
    ///   - content: The row's content.
    public init(
        isSelected: Bool, accessibilityName: String, action: @escaping () -> Void,
        @ViewBuilder content: () -> Content
    ) {
        self.init(
            isSelected: isSelected, accessibilityName: accessibilityName, isHoveredInitially: false,
            action: action, content: content)
    }

    init(
        isSelected: Bool, accessibilityName: String, isHoveredInitially: Bool, action: @escaping () -> Void,
        @ViewBuilder content: () -> Content
    ) {
        self.isSelected = isSelected
        self.accessibilityName = accessibilityName
        self.isHoveredInitially = isHoveredInitially
        self.action = action
        self.content = content()
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "molecule.selectable-row.\(TextInput.slug(accessibilityName))",
            name: "SelectableRow (\(accessibilityName))",
            atomicLevel: .molecule,
            kind: .control,
            properties: [
                ComponentProperty(name: "selected", value: isSelected ? "true" : "false", group: "state")
            ]
        )
    }

    public var componentBody: some View {
        let state = SelectableRowState.resolve(isSelected: isSelected, isHovered: isHovered || isHoveredInitially)
        let look = SelectableRowAppearance.resolve(state, theme: theme)
        Button(action: action) {
            HStack(spacing: theme.space.s2) { content }
                .font(theme.font(\.ui))
                .foregroundStyle(look.text.color)
                .padding(.horizontal, theme.space.s2_5)
                .frame(maxWidth: .infinity, minHeight: theme.size.row, alignment: .leading)
                .background(look.fill?.color ?? .clear)
                .overlay(alignment: .leading) {
                    Rectangle().fill(look.bar?.color ?? .clear).frame(width: theme.space.s0_5)
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(Motion.animation(\.fast, in: theme, reduceMotion: reduceMotion), value: state)
        .onHover { isHovered = $0 }
        .workshopCursor(.pointingHand)
        .accessibilityLabel(accessibilityName)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }
}
