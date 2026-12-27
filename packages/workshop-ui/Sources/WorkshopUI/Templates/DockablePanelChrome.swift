import SwiftUI
import UIBase
import WorkshopTheme

/// Chrome wrapper for a dockable panel with header kicker, accessory slot, open extension slots,
/// policy-filtered dock location menu, pin/collapse controls, and optional seam boundary overlay.
@available(macOS 14, *)
public struct DockablePanelChrome<HeaderAccessory: View, Content: View, Footer: View>: InspectableComponent {
    public let policy: DockablePanelPolicy
    @Binding private var state: DockablePanelState
    public let seamInteraction: SeamInteraction?
    private let headerAccessory: HeaderAccessory
    private let content: Content
    private let footer: Footer

    @Environment(\.adeTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(
        policy: DockablePanelPolicy,
        state: Binding<DockablePanelState>,
        seamInteraction: SeamInteraction? = nil,
        @ViewBuilder headerAccessory: () -> HeaderAccessory,
        @ViewBuilder content: () -> Content,
        @ViewBuilder footer: () -> Footer
    ) {
        self.policy = policy
        self._state = state
        self.seamInteraction = seamInteraction
        self.headerAccessory = headerAccessory()
        self.content = content()
        self.footer = footer()
    }

    /// Whether the dock location switcher menu is shown (only when more than one location is allowed).
    public var showsDockMenu: Bool {
        policy.orderedAllowedLocations.count > 1
    }

    /// The exact ordered list of dock locations permitted by `policy`.
    public var allowedMenuLocations: [DockLocation] {
        policy.orderedAllowedLocations
    }

    /// Whether the pin/unpin control is shown (omitted when the panel is floating).
    public var showsPinControl: Bool {
        state.location != .floating
    }

    /// Open slot identifier for trailing header actions.
    public var headerTrailingSlotID: String {
        "\(policy.panelID).header.trailing"
    }

    /// Open slot identifier for footer contributions.
    public var footerSlotID: String {
        "\(policy.panelID).footer"
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "template.dockable-panel.\(TextInput.slug(policy.panelID))",
            name: policy.title,
            atomicLevel: .template,
            kind: .panel,
            properties: [
                ComponentProperty(name: "panelID", value: policy.panelID, group: "identity"),
                ComponentProperty(name: "location", value: state.location.rawValue, group: "layout"),
                ComponentProperty(name: "expanded", value: state.isExpanded ? "true" : "false", group: "state"),
                ComponentProperty(name: "pinned", value: state.isPinned ? "true" : "false", group: "state"),
            ]
        )
    }

    public var componentBody: some View {
        applySeam(
            VStack(alignment: .leading, spacing: 0) {
                headerBar
                Hairline()
                content
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                Hairline()
                footerBar
            }
            .background(theme.color(\.bg100))
            .surfaceBorder(theme.colors.line200)
        )
        .slotChild(policy.panelID)
        .accessibilityElement(children: .contain)
    }

    private var headerBar: some View {
        HStack(spacing: theme.space.s1_5) {
            SectionKicker(policy.title)
                .layoutPriority(1)

            headerAccessory

            OpenSlot(slotID: headerTrailingSlotID, label: "\(policy.title) Header Actions")

            if showsDockMenu {
                dockLocationMenu
            }

            if showsPinControl {
                IconButton(
                    systemName: state.isPinned ? "pin.fill" : "pin",
                    accessibilityLabel: state.isPinned ? "Unpin \(policy.title)" : "Pin \(policy.title)",
                    size: .small,
                    isSelected: state.isPinned
                ) {
                    withAnimation(Motion.animation(\.fast, in: theme, reduceMotion: reduceMotion)) {
                        state.togglePinned()
                    }
                }
            }

            IconButton(
                systemName: collapseSymbolName,
                accessibilityLabel: "Collapse \(policy.title)",
                size: .small
            ) {
                withAnimation(Motion.animation(\.fast, in: theme, reduceMotion: reduceMotion)) {
                    state.toggleExpanded()
                }
            }
        }
        .padding(.horizontal, theme.space.s3)
        .padding(.vertical, theme.space.s1_5)
        .background(theme.color(\.bg200))
    }

    private var dockLocationMenu: some View {
        Menu {
            ForEach(allowedMenuLocations) { location in
                Button {
                    withAnimation(Motion.animation(\.fast, in: theme, reduceMotion: reduceMotion)) {
                        _ = state.move(to: location, policy: policy)
                    }
                } label: {
                    HStack(spacing: theme.space.s1_5) {
                        if state.location == location {
                            Image(systemName: "checkmark")
                        }
                        Image(systemName: location.symbolName)
                        Text(verbatim: location.displayName)
                    }
                }
            }
        } label: {
            Image(systemName: state.location.symbolName)
                .font(theme.font(\.caption, weight: .medium))
                .foregroundStyle(theme.color(\.text200))
                .frame(width: theme.size.controlSm, height: theme.size.controlSm)
                .contentShape(Rectangle())
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .workshopCursor(.pointingHand)
        .help("Move \(policy.title)")
        .accessibilityLabel("Dock location for \(policy.title)")
    }

    private var footerBar: some View {
        HStack(spacing: theme.space.s2) {
            footer
            OpenSlot(slotID: footerSlotID, label: "\(policy.title) Footer")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.color(\.bg100))
    }

    private var collapseSymbolName: String {
        switch state.location {
        case .leading: "chevron.left"
        case .trailing: "chevron.right"
        case .bottom: "chevron.down"
        case .floating: "xmark"
        }
    }

    @ViewBuilder
    private func applySeam<V: View>(_ view: V) -> some View {
        if let seam = seamInteraction {
            view.seamBoundary(seam)
        } else {
            view
        }
    }
}

@available(macOS 14, *)
extension DockablePanelChrome where HeaderAccessory == EmptyView, Footer == EmptyView {
    public init(
        policy: DockablePanelPolicy,
        state: Binding<DockablePanelState>,
        seamInteraction: SeamInteraction? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.init(
            policy: policy,
            state: state,
            seamInteraction: seamInteraction,
            headerAccessory: { EmptyView() },
            content: content,
            footer: { EmptyView() }
        )
    }
}

@available(macOS 14, *)
extension DockablePanelChrome where HeaderAccessory == EmptyView {
    public init(
        policy: DockablePanelPolicy,
        state: Binding<DockablePanelState>,
        seamInteraction: SeamInteraction? = nil,
        @ViewBuilder content: () -> Content,
        @ViewBuilder footer: () -> Footer
    ) {
        self.init(
            policy: policy,
            state: state,
            seamInteraction: seamInteraction,
            headerAccessory: { EmptyView() },
            content: content,
            footer: footer
        )
    }
}

@available(macOS 14, *)
extension DockablePanelChrome where Footer == EmptyView {
    public init(
        policy: DockablePanelPolicy,
        state: Binding<DockablePanelState>,
        seamInteraction: SeamInteraction? = nil,
        @ViewBuilder headerAccessory: () -> HeaderAccessory,
        @ViewBuilder content: () -> Content
    ) {
        self.init(
            policy: policy,
            state: state,
            seamInteraction: seamInteraction,
            headerAccessory: headerAccessory,
            content: content,
            footer: { EmptyView() }
        )
    }
}

/// Resolved dimensions for each dockable zone inside `DockableWorkspaceHost`.
public struct DockableWorkspaceLayout: Sendable, Equatable {
    public let leadingWidth: Double
    public let trailingWidth: Double
    public let bottomHeight: Double
    public let centerWidth: Double
    /// The occupied side that can replace the currently visible dock.
    public let recoveryEdge: SideRailEdge?
    /// Floating overlay dimensions for unpinned docks (0 when pinned or absent).
    public let leadingOverlayWidth: Double
    public let trailingOverlayWidth: Double
    public let bottomOverlayHeight: Double

    public var showsLeading: Bool { leadingWidth > 0 }
    public var showsTrailing: Bool { trailingWidth > 0 }
    public var showsBottom: Bool { bottomHeight > 0 }
    public var showsLeadingUnpinnedTab: Bool { leadingOverlayWidth > 0 && leadingWidth == 0 }
    public var showsTrailingUnpinnedTab: Bool { trailingOverlayWidth > 0 && trailingWidth == 0 }
    public var showsBottomUnpinnedTab: Bool { bottomOverlayHeight > 0 && bottomHeight == 0 }

    public init(
        leadingWidth: Double,
        trailingWidth: Double,
        bottomHeight: Double,
        centerWidth: Double,
        recoveryEdge: SideRailEdge? = nil,
        leadingOverlayWidth: Double = 0,
        trailingOverlayWidth: Double = 0,
        bottomOverlayHeight: Double = 0
    ) {
        self.leadingWidth = leadingWidth
        self.trailingWidth = trailingWidth
        self.bottomHeight = bottomHeight
        self.centerWidth = centerWidth
        self.recoveryEdge = recoveryEdge
        self.leadingOverlayWidth = leadingOverlayWidth
        self.trailingOverlayWidth = trailingOverlayWidth
        self.bottomOverlayHeight = bottomOverlayHeight
    }
}

/// One tab shown along a collapsed dock edge strip in `DockableWorkspaceHost`.
@available(macOS 14, *)
public struct DockEdgeTabItem: Identifiable, Sendable, Equatable, Hashable {
    public let id: String
    public let title: String
    public let isSelected: Bool

    public init(id: String, title: String, isSelected: Bool = false) {
        self.id = id
        self.title = title
        self.isSelected = isSelected
    }
}

/// Four-zone dockable workspace container (leading, trailing, bottom, and floating) that preserves
/// a minimum center width by auto-collapsing lower-priority drawers when horizontal space is tight.
@available(macOS 14, *)
public struct DockableWorkspaceHost<
    Main: View,
    Leading: View,
    Trailing: View,
    Bottom: View,
    Floating: View
>: InspectableComponent {
    public let leadingWidth: Double?
    public let trailingWidth: Double?
    public let bottomHeight: Double?
    public let minCenterWidth: Double
    public let leadingPinned: Bool
    public let trailingPinned: Bool
    public let bottomPinned: Bool
    private let leadingTabTitle: String
    private let trailingTabTitle: String
    private let bottomTabTitle: String
    private let leadingEdgeTabs: [DockEdgeTabItem]
    private let trailingEdgeTabs: [DockEdgeTabItem]
    private let bottomEdgeTabs: [DockEdgeTabItem]
    private let onSelectLeadingTab: (@MainActor (String) -> Void)?
    private let onSelectTrailingTab: (@MainActor (String) -> Void)?
    private let onSelectBottomTab: (@MainActor (String) -> Void)?
    private let preferTrailing: Bool
    private let onRevealSide: (@MainActor (DockLocation) -> Void)?
    private let resizesLeading: Bool
    private let resizesTrailing: Bool
    private let onResizeLeading: ((Double) -> Void)?
    private let onResizeTrailing: ((Double) -> Void)?
    private let onResizeBottom: ((Double) -> Void)?
    private let main: Main
    private let leading: Leading
    private let trailing: Trailing
    private let bottom: Bottom
    private let floating: Floating

    @Environment(\.adeTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var leadingDragStart: Double?
    @State private var trailingDragStart: Double?
    @State private var bottomDragStart: Double?
    @State private var hoveredDivider: DockLocation?
    @State private var leadingHover = DockHoverOverlayState()
    @State private var trailingHover = DockHoverOverlayState()
    @State private var bottomHover = DockHoverOverlayState()
    @State private var leadingOverlayShown = false
    @State private var trailingOverlayShown = false
    @State private var bottomOverlayShown = false
    @State private var leadingCollapseTask: Task<Void, Never>?
    @State private var trailingCollapseTask: Task<Void, Never>?
    @State private var bottomCollapseTask: Task<Void, Never>?

    /// Backward-compatible initializer preserving the 0.10.1 signature.
    public init(
        leadingWidth: Double? = nil,
        trailingWidth: Double? = nil,
        bottomHeight: Double? = nil,
        minCenterWidth: Double = 480,
        leadingPinned: Bool = true,
        trailingPinned: Bool = true,
        bottomPinned: Bool = true,
        leadingTabTitle: String = "Left dock",
        trailingTabTitle: String = "Right dock",
        bottomTabTitle: String = "Bottom dock",
        preferTrailing: Bool = false,
        onRevealSide: (@MainActor (DockLocation) -> Void)? = nil,
        onResizeLeading: ((Double) -> Void)? = nil,
        onResizeTrailing: ((Double) -> Void)? = nil,
        onResizeBottom: ((Double) -> Void)? = nil,
        @ViewBuilder main: () -> Main,
        @ViewBuilder leading: () -> Leading,
        @ViewBuilder trailing: () -> Trailing,
        @ViewBuilder bottom: () -> Bottom,
        @ViewBuilder floating: () -> Floating
    ) {
        self.init(
            leadingWidth: leadingWidth,
            trailingWidth: trailingWidth,
            bottomHeight: bottomHeight,
            minCenterWidth: minCenterWidth,
            leadingPinned: leadingPinned,
            trailingPinned: trailingPinned,
            bottomPinned: bottomPinned,
            leadingTabTitle: leadingTabTitle,
            trailingTabTitle: trailingTabTitle,
            bottomTabTitle: bottomTabTitle,
            leadingEdgeTabs: [],
            trailingEdgeTabs: [],
            bottomEdgeTabs: [],
            onSelectLeadingTab: nil,
            onSelectTrailingTab: nil,
            onSelectBottomTab: nil,
            preferTrailing: preferTrailing,
            onRevealSide: onRevealSide,
            onResizeLeading: onResizeLeading,
            onResizeTrailing: onResizeTrailing,
            onResizeBottom: onResizeBottom,
            main: main,
            leading: leading,
            trailing: trailing,
            bottom: bottom,
            floating: floating
        )
    }

    public init(
        leadingWidth: Double? = nil,
        trailingWidth: Double? = nil,
        bottomHeight: Double? = nil,
        minCenterWidth: Double = 480,
        leadingPinned: Bool = true,
        trailingPinned: Bool = true,
        bottomPinned: Bool = true,
        leadingTabTitle: String = "Left dock",
        trailingTabTitle: String = "Right dock",
        bottomTabTitle: String = "Bottom dock",
        leadingEdgeTabs: [DockEdgeTabItem] = [],
        trailingEdgeTabs: [DockEdgeTabItem] = [],
        bottomEdgeTabs: [DockEdgeTabItem] = [],
        onSelectLeadingTab: (@MainActor (String) -> Void)? = nil,
        onSelectTrailingTab: (@MainActor (String) -> Void)? = nil,
        onSelectBottomTab: (@MainActor (String) -> Void)? = nil,
        preferTrailing: Bool = false,
        onRevealSide: (@MainActor (DockLocation) -> Void)? = nil,
        onResizeLeading: ((Double) -> Void)? = nil,
        onResizeTrailing: ((Double) -> Void)? = nil,
        onResizeBottom: ((Double) -> Void)? = nil,
        @ViewBuilder main: () -> Main,
        @ViewBuilder leading: () -> Leading,
        @ViewBuilder trailing: () -> Trailing,
        @ViewBuilder bottom: () -> Bottom,
        @ViewBuilder floating: () -> Floating
    ) {
        self.leadingWidth = leadingWidth
        self.trailingWidth = trailingWidth
        self.bottomHeight = bottomHeight
        self.minCenterWidth = max(0, minCenterWidth)
        self.leadingPinned = leadingPinned
        self.trailingPinned = trailingPinned
        self.bottomPinned = bottomPinned
        self.leadingTabTitle = leadingTabTitle
        self.trailingTabTitle = trailingTabTitle
        self.bottomTabTitle = bottomTabTitle
        self.leadingEdgeTabs = leadingEdgeTabs
        self.trailingEdgeTabs = trailingEdgeTabs
        self.bottomEdgeTabs = bottomEdgeTabs
        self.onSelectLeadingTab = onSelectLeadingTab
        self.onSelectTrailingTab = onSelectTrailingTab
        self.onSelectBottomTab = onSelectBottomTab
        self.preferTrailing = preferTrailing
        self.onRevealSide = onRevealSide
        self.resizesLeading = onResizeLeading != nil
        self.resizesTrailing = onResizeTrailing != nil
        self.onResizeLeading = onResizeLeading
        self.onResizeTrailing = onResizeTrailing
        self.onResizeBottom = onResizeBottom
        self.main = main()
        self.leading = leading()
        self.trailing = trailing()
        self.bottom = bottom()
        self.floating = floating()
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "template.dockable-workspace-host",
            name: "Dockable Workspace Host",
            atomicLevel: .template,
            kind: .surface,
            properties: [
                ComponentProperty(
                    name: "leadingWidth",
                    value: leadingWidth.map { "\(Int($0.rounded()))" } ?? "none",
                    group: "layout"
                ),
                ComponentProperty(
                    name: "trailingWidth",
                    value: trailingWidth.map { "\(Int($0.rounded()))" } ?? "none",
                    group: "layout"
                ),
                ComponentProperty(
                    name: "bottomHeight",
                    value: bottomHeight.map { "\(Int($0.rounded()))" } ?? "none",
                    group: "layout"
                ),
                ComponentProperty(
                    name: "minCenterWidth",
                    value: "\(Int(minCenterWidth.rounded()))",
                    group: "layout"
                ),
            ]
        )
    }

    /// Computes active zone dimensions while auto-collapsing lower-priority drawers to keep
    /// the center workspace at or above `minCenterWidth`.
    nonisolated public func resolvedZoneSizes(
        availableWidth: Double,
        availableHeight: Double,
        dividerWidth: Double = ThemeTokens.helms.space.s1_5,
        recoveryWidth: Double = ThemeTokens.helms.size.control
    ) -> DockableWorkspaceLayout {
        let safeWidth = availableWidth.isFinite ? max(0, availableWidth) : 0
        let safeHeight = availableHeight.isFinite ? max(0, availableHeight) : 0
        let handle = dividerWidth.isFinite ? max(0, dividerWidth) : ThemeTokens.helms.space.s1_5
        let strip = recoveryWidth.isFinite ? max(0, recoveryWidth) : ThemeTokens.helms.size.control
        func requested(_ size: Double?) -> Double {
            guard let size, size.isFinite else { return 0 }
            return max(0, size)
        }
        let reqLeft = requested(leadingWidth)
        let reqRight = requested(trailingWidth)
        let reqBottom = requested(bottomHeight)

        // Unpinned edges reserve only a slim edge tab strip and float over the surface on hover.
        let unpinnedLeading = reqLeft > 0 && !leadingPinned
        let unpinnedTrailing = reqRight > 0 && !trailingPinned
        let unpinnedBottom = reqBottom > 0 && !bottomPinned

        let unpinnedLeftTab = unpinnedLeading ? strip : 0
        let unpinnedRightTab = unpinnedTrailing ? strip : 0
        let maxSideOverlay = max(240, safeWidth - unpinnedLeftTab - unpinnedRightTab - 48)
        let leadingOverlayWidth = unpinnedLeading ? min(reqLeft, maxSideOverlay) : 0
        let trailingOverlayWidth = unpinnedTrailing ? min(reqRight, maxSideOverlay) : 0
        let bottomOverlayHeight = (unpinnedBottom && safeHeight >= 220)
            ? min(reqBottom, max(160, safeHeight * 0.55))
            : 0

        let left = unpinnedLeading ? 0 : reqLeft
        let right = unpinnedTrailing ? 0 : reqRight
        let pinnedBottomReq = unpinnedBottom ? 0 : reqBottom
        let availableForPinned = max(0, safeWidth - unpinnedLeftTab - unpinnedRightTab)
        let pinnedRoom = availableForPinned - minCenterWidth

        let leftHandle = left > 0 && resizesLeading ? handle : 0
        let rightHandle = right > 0 && resizesTrailing ? handle : 0

        // Reserve a switch only if either pinned side can take the other's place without shrinking the stage.
        let bothFit = left + leftHandle + right + rightHandle <= pinnedRoom
        let minimumLeft = resizesLeading ? min(left, 400) : left
        let minimumRight = resizesTrailing ? min(right, 400) : right
        let canExchange = !bothFit && onRevealSide != nil && left > 0 && right > 0 && strip > 0
            && max(minimumLeft + leftHandle, minimumRight + rightHandle) <= pinnedRoom - strip
        let reserved = canExchange ? strip : 0
        let capacity = pinnedRoom - reserved
        let leftFits = left > 0 && minimumLeft + leftHandle <= capacity
        let rightFits = right > 0 && minimumRight + rightHandle <= capacity
        let showLeft = leftFits && (bothFit || !preferTrailing || !rightFits)
        let showRight = rightFits && (bothFit || !showLeft)
        let resolvedLeading = showLeft ? min(left, capacity - leftHandle) : 0
        let resolvedTrailing = showRight ? min(right, capacity - rightHandle) : 0

        let resolvedBottom: Double
        if pinnedBottomReq > 0 && safeHeight >= 220 {
            resolvedBottom = min(pinnedBottomReq, safeHeight * 0.55)
        } else {
            resolvedBottom = 0
        }

        let used = resolvedLeading + resolvedTrailing
            + (showLeft ? leftHandle : 0)
            + (showRight ? rightHandle : 0)
            + unpinnedLeftTab
            + unpinnedRightTab
        let centerWidth = max(0, safeWidth - used - reserved)
        return DockableWorkspaceLayout(
            leadingWidth: resolvedLeading,
            trailingWidth: resolvedTrailing,
            bottomHeight: resolvedBottom,
            centerWidth: centerWidth,
            recoveryEdge: canExchange ? (showLeft ? .trailing : .leading) : nil,
            leadingOverlayWidth: leadingOverlayWidth,
            trailingOverlayWidth: trailingOverlayWidth,
            bottomOverlayHeight: bottomOverlayHeight
        )
    }

    public var componentBody: some View {
        GeometryReader { proxy in
            let layout = resolvedZoneSizes(
                availableWidth: Double(proxy.size.width),
                availableHeight: Double(proxy.size.height),
                dividerWidth: theme.space.s1_5,
                recoveryWidth: theme.size.control
            )

            ZStack(alignment: .bottomTrailing) {
                HStack(spacing: 0) {
                    if layout.showsLeadingUnpinnedTab {
                        unpinnedSideTab(
                            .leading,
                            tabs: resolvedEdgeTabs(leadingEdgeTabs, fallbackTitle: leadingTabTitle),
                            isRevealed: leadingOverlayShown,
                            onSelect: onSelectLeadingTab
                        )
                    } else if layout.recoveryEdge == .leading {
                        recoveryTab(.leading)
                    } else if layout.showsLeading {
                        leading
                            .frame(width: layout.leadingWidth)
                            .frame(maxHeight: .infinity)
                            .clipped()
                        verticalDivider(
                            currentWidth: layout.leadingWidth,
                            limit: Self.dragLimit(layout.leadingWidth, center: layout.centerWidth, minimumCenter: minCenterWidth),
                            isLeading: true,
                            onResize: onResizeLeading
                        )
                    }

                    VStack(spacing: 0) {
                        main
                            .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity)
                            .clipped()

                        if layout.showsBottomUnpinnedTab {
                            unpinnedBottomTab(
                                tabs: resolvedEdgeTabs(bottomEdgeTabs, fallbackTitle: bottomTabTitle),
                                isRevealed: bottomOverlayShown,
                                onSelect: onSelectBottomTab
                            )
                        } else if layout.showsBottom {
                            horizontalDivider(
                                currentHeight: layout.bottomHeight,
                                onResize: onResizeBottom
                            )
                            bottom
                                .frame(height: layout.bottomHeight)
                                .frame(maxWidth: .infinity)
                                .clipped()
                        }
                    }
                    .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity)

                    if layout.showsTrailingUnpinnedTab {
                        unpinnedSideTab(
                            .trailing,
                            tabs: resolvedEdgeTabs(trailingEdgeTabs, fallbackTitle: trailingTabTitle),
                            isRevealed: trailingOverlayShown,
                            onSelect: onSelectTrailingTab
                        )
                    } else if layout.recoveryEdge == .trailing {
                        recoveryTab(.trailing)
                    } else if layout.showsTrailing {
                        verticalDivider(
                            currentWidth: layout.trailingWidth,
                            limit: Self.dragLimit(layout.trailingWidth, center: layout.centerWidth, minimumCenter: minCenterWidth),
                            isLeading: false,
                            onResize: onResizeTrailing
                        )
                        trailing
                            .frame(width: layout.trailingWidth)
                            .frame(maxHeight: .infinity)
                            .clipped()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .animation(
                    (leadingDragStart != nil || trailingDragStart != nil || bottomDragStart != nil)
                        ? nil
                        : Motion.animation(\.fast, in: theme, reduceMotion: reduceMotion),
                    value: layout
                )
                // Floating hover overlays for unpinned docks — mounted flush against the window edge
                // so the collapsed edge tabs hide completely whenever the drawer is expanded.
                .overlay(alignment: .leading) {
                    if layout.showsLeadingUnpinnedTab {
                        unpinnedOverlay(
                            edge: .leading,
                            isShown: leadingOverlayShown,
                            inset: EdgeInsets(),
                            shadowOffset: CGSize(width: 4, height: 0)
                        ) {
                            HStack(spacing: 0) {
                                leading
                                    .frame(width: layout.leadingOverlayWidth)
                                    .frame(maxHeight: .infinity)
                                    .clipped()
                                verticalDivider(
                                    currentWidth: layout.leadingOverlayWidth,
                                    isLeading: true,
                                    onResize: onResizeLeading
                                )
                            }
                        }
                    }
                }
                .overlay(alignment: .trailing) {
                    if layout.showsTrailingUnpinnedTab {
                        unpinnedOverlay(
                            edge: .trailing,
                            isShown: trailingOverlayShown,
                            inset: EdgeInsets(),
                            shadowOffset: CGSize(width: -4, height: 0)
                        ) {
                            HStack(spacing: 0) {
                                verticalDivider(
                                    currentWidth: layout.trailingOverlayWidth,
                                    isLeading: false,
                                    onResize: onResizeTrailing
                                )
                                trailing
                                    .frame(width: layout.trailingOverlayWidth)
                                    .frame(maxHeight: .infinity)
                                    .clipped()
                            }
                        }
                    }
                }
                .overlay(alignment: .bottom) {
                    if layout.showsBottomUnpinnedTab {
                        unpinnedOverlay(
                            edge: .bottom,
                            isShown: bottomOverlayShown,
                            inset: EdgeInsets(),
                            shadowOffset: CGSize(width: 0, height: -4)
                        ) {
                            VStack(spacing: 0) {
                                horizontalDivider(
                                    currentHeight: layout.bottomOverlayHeight,
                                    onResize: onResizeBottom
                                )
                                bottom
                                    .frame(height: layout.bottomOverlayHeight)
                                    .frame(maxWidth: .infinity)
                                    .clipped()
                            }
                        }
                    }
                }

                floating
                    .padding(theme.space.s4)
                    .zIndex(140)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onChange(of: leadingPinned) { _, isPinned in
                if isPinned { resetHover(edge: .leading) }
            }
            .onChange(of: trailingPinned) { _, isPinned in
                if isPinned { resetHover(edge: .trailing) }
            }
            .onChange(of: bottomPinned) { _, isPinned in
                if isPinned { resetHover(edge: .bottom) }
            }
        }
        .background(theme.color(\.bg000))
    }

    private func unpinnedOverlay<OverlayContent: View>(
        edge: DockLocation,
        isShown: Bool,
        inset: EdgeInsets,
        shadowOffset: CGSize,
        @ViewBuilder content: () -> OverlayContent
    ) -> some View {
        content()
            .background {
                Rectangle()
                    .fill(theme.color(\.bg100))
                    .shadow(color: .black.opacity(0.28), radius: 14, x: shadowOffset.width, y: shadowOffset.height)
            }
            .onHover { hovering in
                guard isShown || !hovering else { return }
                updateHover(edge: edge, panel: hovering)
            }
            .padding(inset)
            .opacity(isShown ? 1 : 0)
            .allowsHitTesting(isShown)
            .accessibilityHidden(!isShown)
            .animation(Motion.animation(\.fast, in: theme, reduceMotion: reduceMotion), value: isShown)
    }

    private func resolvedEdgeTabs(_ items: [DockEdgeTabItem], fallbackTitle: String) -> [DockEdgeTabItem] {
        items.isEmpty ? [DockEdgeTabItem(id: "default", title: fallbackTitle, isSelected: true)] : items
    }

    private func unpinnedSideTab(
        _ edge: SideRailEdge,
        tabs: [DockEdgeTabItem],
        isRevealed: Bool,
        onSelect: (@MainActor (String) -> Void)?
    ) -> some View {
        let dockEdge: DockLocation = (edge == .leading) ? .leading : .trailing
        return VStack(spacing: theme.space.s1) {
            ForEach(tabs) { tab in
                VerticalTab(title: tab.title, edge: edge, isExpanded: false) {
                    onSelect?(tab.id)
                    updateHover(edge: dockEdge, tab: true)
                }
                .help("Hover or click to open \(tab.title)")
                .onHover { if $0 { onSelect?(tab.id) }; updateHover(edge: dockEdge, tab: $0) }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, theme.space.s2)
        .frame(width: theme.size.control)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(theme.color(\.bg100))
        .overlay(alignment: edge == .leading ? .trailing : .leading) {
            Hairline(.vertical)
        }
        .opacity(isRevealed ? 0 : 1)
        .allowsHitTesting(!isRevealed)
        .accessibilityHidden(isRevealed)
        .animation(Motion.animation(\.fast, in: theme, reduceMotion: reduceMotion), value: isRevealed)
    }

    private func unpinnedBottomTab(
        tabs: [DockEdgeTabItem],
        isRevealed: Bool,
        onSelect: (@MainActor (String) -> Void)?
    ) -> some View {
        HStack(spacing: theme.space.s2) {
            ForEach(tabs) { tab in
                Button {
                    onSelect?(tab.id)
                    updateHover(edge: .bottom, tab: true)
                } label: {
                    HStack(spacing: theme.space.s1_5) {
                        Image(systemName: "chevron.up")
                            .font(theme.font(\.caption, weight: .semibold))
                        Text(tab.title)
                            .font(theme.font(\.caption, weight: .medium))
                    }
                    .foregroundStyle(tab.isSelected ? theme.color(\.text100) : theme.color(\.text200))
                    .padding(.horizontal, theme.space.s2_5)
                    .frame(height: theme.size.controlSm)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .workshopCursor(.pointingHand)
                .help("Hover or click to open \(tab.title)")
                .accessibilityLabel("Preview \(tab.title)")
                .onHover { if $0 { onSelect?(tab.id) }; updateHover(edge: .bottom, tab: $0) }
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: theme.size.controlSm)
        .background(theme.color(\.bg100))
        .overlay(alignment: .top) { Hairline(.horizontal) }
        .opacity(isRevealed ? 0 : 1)
        .allowsHitTesting(!isRevealed)
        .accessibilityHidden(isRevealed)
        .animation(Motion.animation(\.fast, in: theme, reduceMotion: reduceMotion), value: isRevealed)
    }

    private func updateHover(edge: DockLocation, tab: Bool? = nil, panel: Bool? = nil, dragging: Bool? = nil) {
        switch edge {
        case .leading:
            if let tab { leadingHover.setTabHovered(tab) }
            if let panel { leadingHover.setPanelHovered(panel) }
            if let dragging { leadingHover.setDraggingResize(dragging) }
            reconcileOverlay(
                isVisibleNow: leadingHover.isOverlayVisible,
                task: &leadingCollapseTask,
                setShown: { leadingOverlayShown = $0 }
            )
        case .trailing:
            if let tab { trailingHover.setTabHovered(tab) }
            if let panel { trailingHover.setPanelHovered(panel) }
            if let dragging { trailingHover.setDraggingResize(dragging) }
            reconcileOverlay(
                isVisibleNow: trailingHover.isOverlayVisible,
                task: &trailingCollapseTask,
                setShown: { trailingOverlayShown = $0 }
            )
        case .bottom:
            if let tab { bottomHover.setTabHovered(tab) }
            if let panel { bottomHover.setPanelHovered(panel) }
            if let dragging { bottomHover.setDraggingResize(dragging) }
            reconcileOverlay(
                isVisibleNow: bottomHover.isOverlayVisible,
                task: &bottomCollapseTask,
                setShown: { bottomOverlayShown = $0 }
            )
        case .floating:
            break
        }
    }

    private func resetHover(edge: DockLocation) {
        switch edge {
        case .leading:
            leadingCollapseTask?.cancel()
            leadingCollapseTask = nil
            leadingHover.reset()
            leadingOverlayShown = false
        case .trailing:
            trailingCollapseTask?.cancel()
            trailingCollapseTask = nil
            trailingHover.reset()
            trailingOverlayShown = false
        case .bottom:
            bottomCollapseTask?.cancel()
            bottomCollapseTask = nil
            bottomHover.reset()
            bottomOverlayShown = false
        case .floating:
            break
        }
    }

    private func reconcileOverlay(
        isVisibleNow: Bool,
        task: inout Task<Void, Never>?,
        setShown: @escaping @MainActor (Bool) -> Void
    ) {
        task?.cancel()
        task = nil
        if isVisibleNow {
            setShown(true)
        } else {
            task = Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(140))
                guard !Task.isCancelled else { return }
                setShown(false)
            }
        }
    }

    private func recoveryTab(_ edge: SideRailEdge) -> some View {
        let title = edge == .leading ? "Left dock" : "Right dock"
        return VerticalTab(title: title, edge: edge, isExpanded: false) {
            onRevealSide?(edge == .leading ? .leading : .trailing)
        }
        .help(edge == .leading ? "Show left dock in place of right dock" : "Show right dock in place of left dock")
        .frame(width: theme.size.control)
        .frame(maxHeight: .infinity)
        .background(theme.color(\.bg100))
    }

    /// The widest that a drag can make a dock. It takes only the spare room of the center, so it never pushes the other dock away.
    nonisolated static func dragLimit(_ width: Double, center: Double, minimumCenter: Double) -> Double {
        width + max(0, center - minimumCenter)
    }

    @ViewBuilder
    private func verticalDivider(
        currentWidth: Double,
        limit: Double = .infinity,
        isLeading: Bool,
        onResize: ((Double) -> Void)?
    ) -> some View {
        if let onResize {
            let edge: DockLocation = isLeading ? .leading : .trailing
            let isDragging = isLeading ? (leadingDragStart != nil) : (trailingDragStart != nil)
            let isHovered = hoveredDivider == edge
            Rectangle()
                .fill(theme.color((isDragging || isHovered) ? \.accent : \.line200))
                .opacity(isDragging ? 1 : (isHovered ? 0.75 : 1))
                .frame(width: isDragging ? 2.5 : (isHovered ? 2 : Metrics.hairline))
                .frame(width: theme.space.s1_5)
                .background(isDragging ? theme.color(\.accentSoft) : .clear)
                .frame(maxHeight: .infinity)
                .splitterGrabArea(reach: 5)
                .onHover { hoveredDivider = $0 ? edge : (hoveredDivider == edge ? nil : hoveredDivider) }
                .workshopCursor(.resizeLeftRight)
            .gesture(
                DragGesture(minimumDistance: 1, coordinateSpace: .global)
                    .onChanged { value in
                        let start: Double
                        if isLeading {
                            if let existing = leadingDragStart {
                                start = existing
                            } else {
                                start = currentWidth
                                leadingDragStart = start
                                updateHover(edge: .leading, dragging: true)
                            }
                            onResize(min(limit, max(0, start + Double(value.translation.width))))
                        } else {
                            if let existing = trailingDragStart {
                                start = existing
                            } else {
                                start = currentWidth
                                trailingDragStart = start
                                updateHover(edge: .trailing, dragging: true)
                            }
                            onResize(min(limit, max(0, start - Double(value.translation.width))))
                        }
                    }
                    .onEnded { _ in
                        if isLeading {
                            leadingDragStart = nil
                            updateHover(edge: .leading, dragging: false)
                        } else {
                            trailingDragStart = nil
                            updateHover(edge: .trailing, dragging: false)
                        }
                    }
            )
            .accessibilityElement()
            .accessibilityLabel(isLeading ? "Resize left dock" : "Resize right dock")
            .accessibilityValue("\(Int(currentWidth)) points")
            .accessibilityAdjustableAction { direction in
                onResize(min(limit, currentWidth + (direction == .increment ? theme.space.s4 : -theme.space.s4)))
            }
            .zIndex(1)
        } else {
            Hairline(.vertical)
        }
    }

    @ViewBuilder
    private func horizontalDivider(
        currentHeight: Double,
        onResize: ((Double) -> Void)?
    ) -> some View {
        if let onResize {
            let isDragging = bottomDragStart != nil
            let isHovered = hoveredDivider == .bottom
            Rectangle()
                .fill(theme.color((isDragging || isHovered) ? \.accent : \.line200))
                .opacity(isDragging ? 1 : (isHovered ? 0.75 : 1))
                .frame(height: isDragging ? 2.5 : (isHovered ? 2 : Metrics.hairline))
                .frame(height: theme.space.s1_5)
                .background(isDragging ? theme.color(\.accentSoft) : .clear)
                .frame(maxWidth: .infinity)
                .splitterGrabArea(reach: 5)
                .onHover { hoveredDivider = $0 ? .bottom : (hoveredDivider == .bottom ? nil : hoveredDivider) }
                .workshopCursor(.resizeUpDown)
            .gesture(
                DragGesture(minimumDistance: 1, coordinateSpace: .global)
                    .onChanged { value in
                        let start: Double
                        if let existing = bottomDragStart {
                            start = existing
                        } else {
                            start = currentHeight
                            bottomDragStart = start
                            updateHover(edge: .bottom, dragging: true)
                        }
                        onResize(max(0, start - Double(value.translation.height)))
                    }
                    .onEnded { _ in
                        bottomDragStart = nil
                        updateHover(edge: .bottom, dragging: false)
                    }
            )
            .accessibilityElement()
            .accessibilityLabel("Resize bottom dock")
            .accessibilityValue("\(Int(currentHeight)) points")
            .accessibilityAdjustableAction { direction in
                onResize(currentHeight + (direction == .increment ? theme.space.s4 : -theme.space.s4))
            }
            .zIndex(1)
        } else {
            Hairline(.horizontal)
        }
    }
}

@available(macOS 14, *)
extension DockableWorkspaceHost where Floating == EmptyView {
    /// Backward-compatible initializer preserving the 0.10.1 signature.
    public init(
        leadingWidth: Double? = nil,
        trailingWidth: Double? = nil,
        bottomHeight: Double? = nil,
        minCenterWidth: Double = 480,
        leadingPinned: Bool = true,
        trailingPinned: Bool = true,
        bottomPinned: Bool = true,
        leadingTabTitle: String = "Left dock",
        trailingTabTitle: String = "Right dock",
        bottomTabTitle: String = "Bottom dock",
        preferTrailing: Bool = false,
        onRevealSide: (@MainActor (DockLocation) -> Void)? = nil,
        onResizeLeading: ((Double) -> Void)? = nil,
        onResizeTrailing: ((Double) -> Void)? = nil,
        onResizeBottom: ((Double) -> Void)? = nil,
        @ViewBuilder main: () -> Main,
        @ViewBuilder leading: () -> Leading,
        @ViewBuilder trailing: () -> Trailing,
        @ViewBuilder bottom: () -> Bottom
    ) {
        self.init(
            leadingWidth: leadingWidth,
            trailingWidth: trailingWidth,
            bottomHeight: bottomHeight,
            minCenterWidth: minCenterWidth,
            leadingPinned: leadingPinned,
            trailingPinned: trailingPinned,
            bottomPinned: bottomPinned,
            leadingTabTitle: leadingTabTitle,
            trailingTabTitle: trailingTabTitle,
            bottomTabTitle: bottomTabTitle,
            leadingEdgeTabs: [],
            trailingEdgeTabs: [],
            bottomEdgeTabs: [],
            onSelectLeadingTab: nil,
            onSelectTrailingTab: nil,
            onSelectBottomTab: nil,
            preferTrailing: preferTrailing,
            onRevealSide: onRevealSide,
            onResizeLeading: onResizeLeading,
            onResizeTrailing: onResizeTrailing,
            onResizeBottom: onResizeBottom,
            main: main,
            leading: leading,
            trailing: trailing,
            bottom: bottom,
            floating: { EmptyView() }
        )
    }

    public init(
        leadingWidth: Double? = nil,
        trailingWidth: Double? = nil,
        bottomHeight: Double? = nil,
        minCenterWidth: Double = 480,
        leadingPinned: Bool = true,
        trailingPinned: Bool = true,
        bottomPinned: Bool = true,
        leadingTabTitle: String = "Left dock",
        trailingTabTitle: String = "Right dock",
        bottomTabTitle: String = "Bottom dock",
        leadingEdgeTabs: [DockEdgeTabItem] = [],
        trailingEdgeTabs: [DockEdgeTabItem] = [],
        bottomEdgeTabs: [DockEdgeTabItem] = [],
        onSelectLeadingTab: (@MainActor (String) -> Void)? = nil,
        onSelectTrailingTab: (@MainActor (String) -> Void)? = nil,
        onSelectBottomTab: (@MainActor (String) -> Void)? = nil,
        preferTrailing: Bool = false,
        onRevealSide: (@MainActor (DockLocation) -> Void)? = nil,
        onResizeLeading: ((Double) -> Void)? = nil,
        onResizeTrailing: ((Double) -> Void)? = nil,
        onResizeBottom: ((Double) -> Void)? = nil,
        @ViewBuilder main: () -> Main,
        @ViewBuilder leading: () -> Leading,
        @ViewBuilder trailing: () -> Trailing,
        @ViewBuilder bottom: () -> Bottom
    ) {
        self.init(
            leadingWidth: leadingWidth,
            trailingWidth: trailingWidth,
            bottomHeight: bottomHeight,
            minCenterWidth: minCenterWidth,
            leadingPinned: leadingPinned,
            trailingPinned: trailingPinned,
            bottomPinned: bottomPinned,
            leadingTabTitle: leadingTabTitle,
            trailingTabTitle: trailingTabTitle,
            bottomTabTitle: bottomTabTitle,
            leadingEdgeTabs: leadingEdgeTabs,
            trailingEdgeTabs: trailingEdgeTabs,
            bottomEdgeTabs: bottomEdgeTabs,
            onSelectLeadingTab: onSelectLeadingTab,
            onSelectTrailingTab: onSelectTrailingTab,
            onSelectBottomTab: onSelectBottomTab,
            preferTrailing: preferTrailing,
            onRevealSide: onRevealSide,
            onResizeLeading: onResizeLeading,
            onResizeTrailing: onResizeTrailing,
            onResizeBottom: onResizeBottom,
            main: main,
            leading: leading,
            trailing: trailing,
            bottom: bottom,
            floating: { EmptyView() }
        )
    }
}
