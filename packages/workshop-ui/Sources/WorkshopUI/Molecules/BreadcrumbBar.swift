import SwiftUI
import UIBase
import WorkshopTheme

/// One segment in a horizontal breadcrumb navigation trail.
@available(macOS 14, *)
public struct BreadcrumbItem: Identifiable, Sendable, Equatable {
    public let id: String
    public let title: String
    public let symbol: String?
    public let isCurrent: Bool

    public init(id: String, title: String, symbol: String? = nil, isCurrent: Bool = false) {
        self.id = id
        self.title = title
        self.symbol = symbol
        self.isCurrent = isCurrent
    }
}

/// A horizontal breadcrumb trail with clickable ancestor segments, a non-interactive current segment,
/// and an optional trailing accessory slot.
@available(macOS 14, *)
public struct BreadcrumbBar<Trailing: View>: InspectableComponent {
    public let items: [BreadcrumbItem]
    private let onSelect: (BreadcrumbItem) -> Void
    private let trailing: Trailing

    @Environment(\.adeTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hoveredID: String?

    public init(
        items: [BreadcrumbItem],
        onSelect: @escaping (BreadcrumbItem) -> Void,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.items = items
        self.onSelect = onSelect
        self.trailing = trailing()
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "breadcrumb-bar",
            name: "Breadcrumb Bar",
            atomicLevel: .molecule,
            kind: .control,
            properties: [
                ComponentProperty(name: "depth", value: "\(items.count)"),
            ]
        )
    }

    public var componentBody: some View {
        HStack(spacing: theme.space.s1) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                if index > 0 {
                    Image(systemName: "chevron.right")
                        .font(theme.font(\.axis, weight: .semibold))
                        .foregroundStyle(theme.color(\.text300))
                        .accessibilityHidden(true)
                }

                let isLeafCurrent = item.isCurrent || (index == items.count - 1 && !items.contains(where: \.isCurrent))
                if isLeafCurrent {
                    segmentLabel(item, isCurrent: true)
                        .padding(.horizontal, theme.space.s1_5)
                        .frame(height: theme.size.controlXs)
                        .accessibilityAddTraits(.isHeader)
                } else {
                    Button {
                        onSelect(item)
                    } label: {
                        segmentLabel(item, isCurrent: false)
                            .padding(.horizontal, theme.space.s1_5)
                            .frame(height: theme.size.controlXs)
                            .background(hoveredID == item.id ? theme.color(\.bg300) : .clear)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .workshopCursor(.pointingHand)
                    .onHover { isOver in
                        hoveredID = isOver ? item.id : (hoveredID == item.id ? nil : hoveredID)
                    }
                    .animation(Motion.animation(\.fast, in: theme, reduceMotion: reduceMotion), value: hoveredID)
                    .accessibilityLabel("Navigate to \(item.title)")
                }
            }

            Spacer(minLength: theme.space.s2)

            trailing
        }
        .frame(maxWidth: .infinity, minHeight: theme.size.controlSm, alignment: .leading)
        .accessibilityElement(children: .contain)
    }

    private func segmentLabel(_ item: BreadcrumbItem, isCurrent: Bool) -> some View {
        HStack(spacing: theme.space.s1) {
            if let symbol = item.symbol, !symbol.isEmpty {
                Image(systemName: symbol)
                    .font(theme.font(\.caption, weight: isCurrent ? .semibold : .regular))
                    .accessibilityHidden(true)
            }
            Text(verbatim: item.title)
                .font(theme.font(\.caption, weight: isCurrent ? .semibold : .regular))
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .foregroundStyle(
            isCurrent
                ? theme.color(\.text100)
                : (hoveredID == item.id ? theme.color(\.text100) : theme.color(\.text200))
        )
    }
}

@available(macOS 14, *)
extension BreadcrumbBar where Trailing == EmptyView {
    /// A breadcrumb bar with no trailing accessory view.
    public init(items: [BreadcrumbItem], onSelect: @escaping (BreadcrumbItem) -> Void) {
        self.init(items: items, onSelect: onSelect) { EmptyView() }
    }
}
