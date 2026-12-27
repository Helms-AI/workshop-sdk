#if canImport(AppKit)
import AppKit
#endif
import SwiftUI
import UIBase
import WorkshopTheme

/// Three-zone side-rail shell with outer vertical edge tabs (shown only when collapsed to avoid double rail chrome),
/// pin/unpin controls, docked vs. floating overlay rail presentations, draggable resize handles,
/// and main-zone transient dismissal.
@available(macOS 14, *)
public struct SideRailShell<Leading: View, Main: View, Trailing: View>: InspectableComponent {
    @Binding private var layout: SideRailLayout
    private let leadingTitle: String
    private let trailingTitle: String
    @ViewBuilder private let leading: () -> Leading
    @ViewBuilder private let main: () -> Main
    @ViewBuilder private let trailing: () -> Trailing

    @Environment(\.workshopTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var leadingDragStart: Double?
    @State private var trailingDragStart: Double?
    @State private var hoveringLeadingResize = false
    @State private var hoveringTrailingResize = false

    public init(
        layout: Binding<SideRailLayout>,
        leadingTitle: String,
        trailingTitle: String,
        @ViewBuilder leading: @escaping () -> Leading,
        @ViewBuilder main: @escaping () -> Main,
        @ViewBuilder trailing: @escaping () -> Trailing
    ) {
        self._layout = layout
        self.leadingTitle = leadingTitle
        self.trailingTitle = trailingTitle
        self.leading = leading
        self.main = main
        self.trailing = trailing
    }

    private var hasOverlay: Bool {
        if case .overlay = layout.leading.presentation { return true }
        if case .overlay = layout.trailing.presentation { return true }
        return false
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "template.side-rail-shell",
            name: "SideRailShell",
            atomicLevel: .template,
            kind: .panel,
            properties: [
                ComponentProperty(name: "leadingTitle", value: leadingTitle, group: "content"),
                ComponentProperty(name: "trailingTitle", value: trailingTitle, group: "content"),
                ComponentProperty(
                    name: "leadingExpanded",
                    value: layout.leading.isExpanded ? "true" : "false",
                    group: "layout"
                ),
                ComponentProperty(
                    name: "trailingExpanded",
                    value: layout.trailing.isExpanded ? "true" : "false",
                    group: "layout"
                ),
            ]
        )
    }

    public var componentBody: some View {
        HStack(spacing: 0) {
            if layout.leading.showsOuterStrip {
                outerEdgeStrip(edge: .leading, title: leadingTitle)
                Hairline(.vertical)
            }

            GeometryReader { geo in
                let available = Double(geo.size.width)
                let docked = layout.fittedWidths(available: available)
                let overlayCapLeading = max(layout.leading.minimumWidth, available - Double(theme.space.s8))
                let overlayCapTrailing = max(layout.trailing.minimumWidth, available - Double(theme.space.s8))

                ZStack(alignment: .top) {
                    HStack(spacing: 0) {
                        if case .docked = layout.leading.presentation, docked.leading > 0 {
                            railPane(edge: .leading, title: leadingTitle, isOverlay: false, content: leading)
                                .frame(width: docked.leading)
                                .clipped()
                            railResizeHandle(edge: .leading, title: leadingTitle, shownWidth: docked.leading)
                        }

                        main()
                            .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity)
                            .clipped()
                            .contentShape(Rectangle())
                            .simultaneousGesture(
                                TapGesture().onEnded {
                                    guard hasOverlay else { return }
                                    withAnimation(theme.animation(\.fast, reduceMotion: reduceMotion)) {
                                        layout.dismissTransient()
                                    }
                                }
                            )

                        if case .docked = layout.trailing.presentation, docked.trailing > 0 {
                            railResizeHandle(edge: .trailing, title: trailingTitle, shownWidth: docked.trailing)
                            railPane(edge: .trailing, title: trailingTitle, isOverlay: false, content: trailing)
                                .frame(width: docked.trailing)
                                .clipped()
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    if case .overlay(let width) = layout.leading.presentation {
                        HStack(spacing: 0) {
                            railPane(edge: .leading, title: leadingTitle, isOverlay: true, content: leading)
                                .frame(width: min(width, overlayCapLeading))
                                .clipped()
                            railResizeHandle(edge: .leading, title: leadingTitle, shownWidth: min(width, overlayCapLeading))
                            Spacer(minLength: 0)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                        .transition(.move(edge: .leading).combined(with: .opacity))
                    }

                    if case .overlay(let width) = layout.trailing.presentation {
                        HStack(spacing: 0) {
                            Spacer(minLength: 0)
                            railResizeHandle(edge: .trailing, title: trailingTitle, shownWidth: min(width, overlayCapTrailing))
                            railPane(edge: .trailing, title: trailingTitle, isOverlay: true, content: trailing)
                                .frame(width: min(width, overlayCapTrailing))
                                .clipped()
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity)

            if layout.trailing.showsOuterStrip {
                Hairline(.vertical)
                outerEdgeStrip(edge: .trailing, title: trailingTitle)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.color(\.bg000))
    }

    // MARK: - Outer Edge Vertical Strip

    private func outerEdgeStrip(edge: SideRailEdge, title: String) -> some View {
        let state = layout[edge]
        return VStack(spacing: theme.space.s1_5) {
            VerticalTab(title: title, edge: edge, isExpanded: state.isExpanded) {
                withAnimation(theme.animation(\.fast, reduceMotion: reduceMotion)) {
                    layout[edge].toggle()
                }
            }

            Button {
                withAnimation(theme.animation(\.fast, reduceMotion: reduceMotion)) {
                    layout[edge].togglePin()
                }
            } label: {
                Image(systemName: state.isPinned ? "pin.fill" : "pin")
                    .font(theme.font(\.caption))
                    .foregroundStyle(state.isPinned && state.isExpanded ? theme.color(\.signal) : theme.color(\.text300))
                    .padding(theme.space.s1)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(state.isPinned ? "Unpin \(title)" : "Pin \(title)")
            .accessibilityLabel(state.isPinned ? "Unpin \(title)" : "Pin \(title)")

            Spacer(minLength: 0)
        }
        .padding(.vertical, theme.space.s2)
        .background(theme.color(\.bg100))
    }

    // MARK: - Rail Pane Chrome

    private func railPane<Content: View>(
        edge: SideRailEdge,
        title: String,
        isOverlay: Bool,
        @ViewBuilder content: () -> Content
    ) -> some View {
        let state = layout[edge]
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: theme.space.s2) {
                SectionKicker(title)

                Button {
                    withAnimation(theme.animation(\.fast, reduceMotion: reduceMotion)) {
                        layout[edge].togglePin()
                    }
                } label: {
                    Image(systemName: state.isPinned ? "pin.fill" : "pin")
                        .font(theme.font(\.caption, weight: .semibold))
                        .foregroundStyle(state.isPinned ? theme.color(\.signal) : theme.color(\.text300))
                        .padding(theme.space.s1)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(state.isPinned ? "Unpin \(title) (float over canvas)" : "Pin \(title) (dock beside canvas)")
                .accessibilityLabel(state.isPinned ? "Unpin \(title)" : "Pin \(title)")

                Button {
                    withAnimation(theme.animation(\.fast, reduceMotion: reduceMotion)) {
                        layout[edge].toggle()
                    }
                } label: {
                    Image(systemName: edge == .leading ? "chevron.left" : "chevron.right")
                        .font(theme.font(\.caption, weight: .semibold))
                        .foregroundStyle(theme.color(\.text300))
                        .padding(theme.space.s1)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Collapse \(title)")
                .accessibilityLabel("Collapse \(title)")
            }
            .padding(.horizontal, theme.space.s3)
            .padding(.vertical, theme.space.s2)
            .background(theme.color(\.bg100))

            Hairline()

            content()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background {
            if isOverlay {
                Rectangle()
                    .fill(theme.color(\.bg100))
                    .shadow(
                        color: theme.color(\.scrim).opacity(0.32),
                        radius: theme.space.s3,
                        x: edge == .leading ? theme.space.s1 : -theme.space.s1,
                        y: 0
                    )
            } else {
                theme.color(\.bg100)
            }
        }
        .overlay(alignment: edge == .leading ? .trailing : .leading) {
            if isOverlay {
                Rectangle()
                    .fill(theme.color(\.line200))
                    .frame(width: Metrics.hairline)
            }
        }
    }

    // MARK: - Resize Handle

    /// - Parameter shownWidth: The width on screen. The saved width can be larger than the window allows.
    private func railResizeHandle(edge: SideRailEdge, title: String, shownWidth: Double) -> some View {
        let isDragging = edge == .leading ? leadingDragStart != nil : trailingDragStart != nil
        let isHovered = edge == .leading ? hoveringLeadingResize : hoveringTrailingResize

        return Rectangle()
            .fill(theme.color((isDragging || isHovered) ? \.accent : \.line200))
            .opacity(isDragging ? 1 : (isHovered ? 0.75 : 1))
            .frame(width: isDragging ? 2.5 : (isHovered ? 2 : Metrics.hairline))
            .frame(width: max(theme.space.s2, 8))
            .background(isDragging ? theme.color(\.accentSoft) : .clear)
        .frame(maxHeight: .infinity)
        .splitterGrabArea()
        .gesture(
            // The handle moves with the drag, so its own coordinates would make the rail shake.
            DragGesture(minimumDistance: 1, coordinateSpace: .global)
                .onChanged { value in
                    let start: Double
                    switch edge {
                    case .leading:
                        if let existing = leadingDragStart {
                            start = existing
                        } else {
                            start = shownWidth
                            leadingDragStart = start
                        }
                    case .trailing:
                        if let existing = trailingDragStart {
                            start = existing
                        } else {
                            start = shownWidth
                            trailingDragStart = start
                        }
                    }
                    layout[edge] = layout[edge].resized(
                        from: start,
                        translation: Double(value.translation.width),
                        edge: edge
                    )
                }
                .onEnded { _ in
                    switch edge {
                    case .leading: leadingDragStart = nil
                    case .trailing: trailingDragStart = nil
                    }
                }
        )
        .onHover { inside in
            switch edge {
            case .leading: hoveringLeadingResize = inside
            case .trailing: hoveringTrailingResize = inside
            }
        }
        .workshopCursor(.resizeLeftRight)
        .accessibilityElement()
        .accessibilityLabel(Text("Resize \(title)"))
        .accessibilityValue(Text("\(Int(layout[edge].width)) points"))
        .accessibilityAdjustableAction { direction in
            let delta: Double
            switch (edge, direction) {
            case (.leading, .increment), (.trailing, .decrement):
                delta = SideRailState.keyboardStep
            case (.leading, .decrement), (.trailing, .increment):
                delta = -SideRailState.keyboardStep
            @unknown default:
                return
            }
            layout[edge].step(by: delta)
        }
        .zIndex(1)
    }
}

#if DEBUG
@available(macOS 14, *)
private struct SideRailShellPreviewHarness: View {
    @Environment(\.workshopTheme) private var theme
    @State private var layout = SideRailLayout(
        leading: SideRailState(isExpanded: true, isPinned: true, width: 180, minimumWidth: 140, maximumWidth: 260),
        trailing: SideRailState(isExpanded: true, isPinned: false, width: 200, minimumWidth: 140, maximumWidth: 280),
        mainMinimumWidth: 220
    )

    var body: some View {
        SideRailShell(
            layout: $layout,
            leadingTitle: "Rooms",
            trailingTitle: "Inspector",
            leading: {
                Text("Leading rail")
                    .font(theme.font(\.caption))
                    .foregroundStyle(theme.color(\.text200))
                    .padding(theme.space.s3)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            },
            main: {
                Text("Main stage")
                    .font(theme.font(\.ui))
                    .foregroundStyle(theme.color(\.text100))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            },
            trailing: {
                Text("Overlay inspector")
                    .font(theme.font(\.caption))
                    .foregroundStyle(theme.color(\.text200))
                    .padding(theme.space.s3)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        )
        .frame(height: 220)
    }
}

#Preview("SideRailShell") {
    ThemeGallery {
        SideRailShellPreviewHarness()
    }
}
#endif
