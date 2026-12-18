import SwiftUI
import UIBase
import WorkshopTheme

/// Root three-zone window layout (`bar`, `content`, `footer`) that establishes the `L0`
/// `SlotContext`, applies the `bg000` ground, and enforces minimum window bounds.
@available(macOS 14, *)
public struct WindowShell<Bar: View, Content: View, Footer: View>: InspectableComponent {
    public let id: String
    public let title: String
    public let minWidth: Double?
    public let minHeight: Double?
    public let ignoresTopSafeArea: Bool
    private let bar: Bar
    private let content: Content
    private let footer: Footer

    @Environment(\.adeTheme) private var theme

    public init(
        id: String = "page.window-shell",
        title: String = "Window Shell",
        minWidth: Double? = 1020,
        minHeight: Double? = 680,
        ignoresTopSafeArea: Bool = true,
        @ViewBuilder bar: () -> Bar,
        @ViewBuilder content: () -> Content,
        @ViewBuilder footer: () -> Footer
    ) {
        self.id = id
        self.title = title
        self.minWidth = minWidth
        self.minHeight = minHeight
        self.ignoresTopSafeArea = ignoresTopSafeArea
        self.bar = bar()
        self.content = content()
        self.footer = footer()
    }

    public var componentDescriptor: ComponentDescriptor {
        var props: [ComponentProperty] = []
        if let minWidth {
            props.append(ComponentProperty(name: "minWidth", value: "\(Int(minWidth.rounded()))", group: "Layout"))
        }
        if let minHeight {
            props.append(ComponentProperty(name: "minHeight", value: "\(Int(minHeight.rounded()))", group: "Layout"))
        }
        return ComponentDescriptor(
            id: id,
            name: title,
            atomicLevel: .page,
            kind: .surface,
            properties: props
        )
    }

    public var body: some View {
        componentBody
            .inspectable(componentDescriptor)
            .environment(\.slotContext, SlotContext(parentID: nil, depth: 0))
    }

    public var componentBody: some View {
        let minW: CGFloat? = minWidth.map { CGFloat($0) }
        let minH: CGFloat? = minHeight.map { CGFloat($0) }
        let safeEdges: Edge.Set = ignoresTopSafeArea ? .top : []
        VStack(spacing: 0) {
            bar
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            footer
        }
        .frame(minWidth: minW, minHeight: minH)
        .background(theme.color(\.bg000))
        .ignoresSafeArea(.container, edges: safeEdges)
    }
}

@available(macOS 14, *)
public extension WindowShell where Footer == EmptyView {
    /// Creates a window shell with a top bar and primary content area, omitting the footer.
    init(
        id: String = "page.window-shell",
        title: String = "Window Shell",
        minWidth: Double? = 1020,
        minHeight: Double? = 680,
        ignoresTopSafeArea: Bool = true,
        @ViewBuilder bar: () -> Bar,
        @ViewBuilder content: () -> Content
    ) {
        self.init(
            id: id,
            title: title,
            minWidth: minWidth,
            minHeight: minHeight,
            ignoresTopSafeArea: ignoresTopSafeArea,
            bar: bar,
            content: content,
            footer: { EmptyView() }
        )
    }
}

/// Compact horizontal status footer bar with a top `Hairline()`, `bg100` ground,
/// and balanced leading, center, and trailing slots.
@available(macOS 14, *)
public struct StatusFooterBar<Leading: View, Center: View, Trailing: View>: InspectableComponent {
    private let leading: Leading
    private let center: Center
    private let trailing: Trailing

    @Environment(\.adeTheme) private var theme

    public init(
        @ViewBuilder leading: () -> Leading,
        @ViewBuilder center: () -> Center,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.leading = leading()
        self.center = center()
        self.trailing = trailing()
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "template.status-footer-bar",
            name: "Status Footer Bar",
            atomicLevel: .template,
            kind: .surface
        )
    }

    public var componentBody: some View {
        VStack(spacing: 0) {
            Hairline()
            HStack(spacing: theme.space.s3) {
                leading
                    .frame(maxWidth: .infinity, alignment: .leading)
                center
                trailing
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .font(theme.font(\.caption))
            .foregroundStyle(theme.color(\.text200))
            .padding(.horizontal, theme.space.s3)
            .padding(.vertical, theme.space.s1)
            .frame(minHeight: theme.size.controlSm)
            .background(theme.color(\.bg100))
        }
    }
}

@available(macOS 14, *)
public extension StatusFooterBar where Center == EmptyView {
    /// Creates a status footer bar with leading and trailing slots.
    init(
        @ViewBuilder leading: () -> Leading,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.init(leading: leading, center: { EmptyView() }, trailing: trailing)
    }
}
