import SwiftUI
import UIBase
import WorkshopTheme

/// Button style for the vertical tab on the outer edge of a side rail.
/// It shows the accent when its rail is open, and a quiet fill on hover or press.
@available(macOS 14, *)
public struct VerticalTabStyle: ButtonStyle {
    public let isSelected: Bool
    public let edge: SideRailEdge

    public init(isSelected: Bool, edge: SideRailEdge) {
        self.isSelected = isSelected
        self.edge = edge
    }

    public func makeBody(configuration: Configuration) -> some View {
        VerticalTabBody(configuration: configuration, isSelected: isSelected, edge: edge)
    }
}

@available(macOS 14, *)
private struct VerticalTabBody: View {
    let configuration: ButtonStyleConfiguration
    let isSelected: Bool
    let edge: SideRailEdge
    @Environment(\.workshopTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false

    var body: some View {
        configuration.label
            .font(theme.font(\.small, weight: .medium))
            .foregroundStyle(theme.color(isSelected ? \.accentText : \.text200))
            .padding(.vertical, theme.space.s3)
            .padding(.horizontal, theme.space.s1)
            .background(theme.color(ground))
            // The accent stripe sits on the side that faces the main zone.
            .overlay(alignment: edge == .leading ? .trailing : .leading) {
                if isSelected {
                    Rectangle().fill(theme.color(\.accent)).frame(width: theme.space.s0_5)
                }
            }
            .contentShape(Rectangle())
            .opacity(isEnabled ? 1 : Metrics.disabledOpacity)
            .onHover { isHovered = $0 }
            .workshopCursor(.pointingHand)
    }

    private var ground: KeyPath<ThemeTokens.Colors, ThemeColor> {
        if configuration.isPressed { return \.bg300 }
        if isSelected { return \.accentSoft }
        return isHovered ? \.bg200 : \.bg100
    }
}

/// The vertical tab that opens and closes a side rail. Its title reads bottom-to-top on the left edge
/// and top-to-bottom on the right edge, so it always faces the main zone.
@available(macOS 14, *)
public struct VerticalTab: InspectableComponent {
    @Environment(\.workshopTheme) private var theme
    public let title: String
    public let edge: SideRailEdge
    public let isExpanded: Bool
    public let action: @MainActor () -> Void

    public init(title: String, edge: SideRailEdge, isExpanded: Bool, action: @escaping @MainActor () -> Void) {
        self.title = title
        self.edge = edge
        self.isExpanded = isExpanded
        self.action = action
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "atom.vertical-tab.\(TextInput.slug(title))",
            name: "VerticalTab (\(title))",
            atomicLevel: .atom,
            kind: .control,
            properties: [
                ComponentProperty(name: "edge", value: edge == .leading ? "leading" : "trailing", group: "layout"),
                ComponentProperty(name: "expanded", value: isExpanded ? "true" : "false", group: "state"),
            ]
        )
    }

    public var componentBody: some View {
        Button(action: action) {
            QuarterTurnLayout {
                HStack(spacing: theme.space.s1) {
                    Image(systemName: chevron)
                        .imageScale(.small)
                        .accessibilityHidden(true)
                    Text(title).lineLimit(1).fixedSize()
                }
                .rotationEffect(.degrees(edge == .leading ? -90 : 90))
            }
        }
        .buttonStyle(VerticalTabStyle(isSelected: isExpanded, edge: edge))
        .accessibilityLabel(Text(isExpanded ? "Collapse \(title)" : "Expand \(title)"))
        .accessibilityHint(Text(edge.accessibilityName))
        .accessibilityAddTraits(isExpanded ? .isSelected : [])
    }

    /// Points the way the rail moves on click, after the label's rotation.
    /// Turned -90° on the left edge, "down" points right; turned +90° on the right edge, "down" points left.
    /// Either way "down" points into the main zone (expand) and "up" points out of it (collapse).
    private var chevron: String { isExpanded ? "chevron.up" : "chevron.down" }
}

#if DEBUG
#Preview("VerticalTab") {
    ThemeGallery {
        HStack(alignment: .top, spacing: 12) {
            VerticalTab(title: "Explorer", edge: .leading, isExpanded: true) {}
            VerticalTab(title: "Explorer", edge: .leading, isExpanded: false) {}
            VerticalTab(title: "Inspector", edge: .trailing, isExpanded: true) {}
            VerticalTab(title: "Inspector", edge: .trailing, isExpanded: false) {}
        }
    }
}
#endif
