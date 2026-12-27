#if canImport(AppKit)
import AppKit
#endif
import SwiftUI
import UIBase
import WorkshopTheme

@available(macOS 14, *)
extension View {
    /// Lets the pointer grab a splitter from a few points away, without a change to the layout.
    /// The splitter needs a higher `zIndex` than its neighbors, which would take the pointer otherwise.
    func splitterGrabArea(reach: CGFloat = 4) -> some View {
        contentShape(Rectangle().inset(by: -reach))
    }
}

/// A focusable vertical split divider with live drag preview, keyboard stepping,
/// double-click reset, AppKit resize cursor, and accessibility adjustable actions.
@available(macOS 14, *)
public struct ResizeDivider: InspectableComponent {
    public let width: Double
    public let defaultWidth: Double
    public let keyboardStep: Double
    public let accessibilityTitle: String
    private let externalDrag: GestureState<Double>?
    private let onCommit: (Double) -> Void

    @Environment(\.adeTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @GestureState private var localDrag: Double = 0
    @State private var isHovering = false
    @FocusState private var isFocused: Bool

    /// Creates a resize divider bound to an external drag gesture state for live split previews.
    public init(
        width: Double,
        defaultWidth: Double = 320,
        keyboardStep: Double = SplitLayoutMath.defaultKeyboardStep,
        accessibilityTitle: String = "Inspector width",
        drag: GestureState<Double>,
        onCommit: @escaping (Double) -> Void
    ) {
        self.width = width
        self.defaultWidth = defaultWidth
        self.keyboardStep = keyboardStep
        self.accessibilityTitle = accessibilityTitle
        self.externalDrag = drag
        self.onCommit = onCommit
    }

    /// Creates a standalone resize divider managing its own drag preview state.
    public init(
        width: Double,
        defaultWidth: Double = 320,
        keyboardStep: Double = SplitLayoutMath.defaultKeyboardStep,
        accessibilityTitle: String = "Inspector width",
        onCommit: @escaping (Double) -> Void
    ) {
        self.width = width
        self.defaultWidth = defaultWidth
        self.keyboardStep = keyboardStep
        self.accessibilityTitle = accessibilityTitle
        self.externalDrag = nil
        self.onCommit = onCommit
    }

    public var componentDescriptor: ComponentDescriptor {
        let slug = accessibilityTitle.lowercased().replacingOccurrences(of: " ", with: "-")
        return ComponentDescriptor(
            id: "atom.resize-divider.\(slug)",
            name: "Resize Divider",
            atomicLevel: .atom,
            kind: .control,
            properties: [
                ComponentProperty(name: "width", value: "\(Int(width.rounded()))", group: "Layout"),
                ComponentProperty(name: "defaultWidth", value: "\(Int(defaultWidth.rounded()))", group: "Layout"),
                ComponentProperty(name: "keyboardStep", value: "\(Int(keyboardStep.rounded()))", group: "Layout"),
            ]
        )
    }

    public var componentBody: some View {
        let dragState = externalDrag ?? $localDrag
        let isDragging = dragState.wrappedValue != 0
        let isActive = isHovering || isFocused || isDragging

        Rectangle()
            .fill(theme.color(isActive ? \.accent : \.line200))
            .frame(width: isDragging ? 2.5 : (isActive ? 2 : Metrics.hairline))
            .frame(width: max(theme.space.s2, 9))
            .background(isDragging ? theme.color(\.accentSoft) : .clear)
            .splitterGrabArea()
        .animation(isDragging ? nil : theme.animation(\.fast, reduceMotion: reduceMotion), value: isActive)
        .onHover { isHovering = $0 }
        .workshopCursor(.resizeLeftRight)
            .focusable()
            .focused($isFocused)
            .focusEffectDisabled()
            .onKeyPress(.leftArrow) {
                onCommit(width + keyboardStep)
                return .handled
            }
            .onKeyPress(.rightArrow) {
                onCommit(width - keyboardStep)
                return .handled
            }
            .onTapGesture(count: 2) {
                onCommit(defaultWidth)
            }
            .gesture(
                DragGesture(minimumDistance: 2, coordinateSpace: .global)
                    .updating(dragState) { move, state, _ in
                        state = Double(move.translation.width)
                    }
                    .onEnded { move in
                        onCommit(width - Double(move.translation.width))
                    }
            )
            .accessibilityElement()
            .accessibilityLabel(Text(accessibilityTitle))
            .accessibilityValue(Text("\(Int(width.rounded())) points"))
            .accessibilityAdjustableAction { direction in
                let delta = direction == .increment ? keyboardStep : -keyboardStep
                onCommit(width + delta)
            }
            .help("Drag or use the arrow keys to resize. Double-click to reset.")
    }
}

/// A two-pane horizontal split with a draggable, keyboard-accessible divider that clamps the
/// secondary pane width and automatically collapses below `collapseThreshold` to protect the primary stage.
@available(macOS 14, *)
public struct ResizableSplit<Primary: View, Secondary: View>: InspectableComponent {
    public let secondaryWidth: Double
    public let isSecondaryVisible: Bool
    public let minimumSecondaryWidth: Double
    public let maximumSecondaryWidth: Double
    public let mainMinimumWidth: Double
    public let collapseThreshold: Double
    public let defaultSecondaryWidth: Double
    public let dividerTitle: String
    private let onResize: (Double, Double) -> Void
    private let primary: Primary
    private let secondary: Secondary

    @Environment(\.adeTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @GestureState private var drag: Double = 0

    public init(
        secondaryWidth: Double,
        isSecondaryVisible: Bool = true,
        minimumSecondaryWidth: Double = 260,
        maximumSecondaryWidth: Double = 560,
        mainMinimumWidth: Double = 480,
        collapseThreshold: Double = 700,
        defaultSecondaryWidth: Double = 320,
        dividerTitle: String = "Inspector width",
        onResize: @escaping (Double, Double) -> Void,
        @ViewBuilder primary: () -> Primary,
        @ViewBuilder secondary: () -> Secondary
    ) {
        self.secondaryWidth = secondaryWidth
        self.isSecondaryVisible = isSecondaryVisible
        self.minimumSecondaryWidth = minimumSecondaryWidth
        self.maximumSecondaryWidth = maximumSecondaryWidth
        self.mainMinimumWidth = mainMinimumWidth
        self.collapseThreshold = collapseThreshold
        self.defaultSecondaryWidth = defaultSecondaryWidth
        self.dividerTitle = dividerTitle
        self.onResize = onResize
        self.primary = primary()
        self.secondary = secondary()
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "template.resizable-split",
            name: "Resizable Split",
            atomicLevel: .template,
            kind: .panel,
            properties: [
                ComponentProperty(name: "secondaryVisible", value: "\(isSecondaryVisible)", group: "State"),
                ComponentProperty(name: "collapseThreshold", value: "\(Int(collapseThreshold.rounded()))", group: "Layout"),
                ComponentProperty(name: "mainMinimumWidth", value: "\(Int(mainMinimumWidth.rounded()))", group: "Layout"),
            ]
        )
    }

    /// Returns `true` when the secondary pane is requested and the container width meets `collapseThreshold`.
    nonisolated public func showsSecondary(for availableWidth: Double) -> Bool {
        isSecondaryVisible && !SplitLayoutMath.shouldCollapse(available: availableWidth, threshold: collapseThreshold)
    }

    /// Clamps a proposed secondary width against `[minimumSecondaryWidth, maximumSecondaryWidth]`
    /// while preserving `mainMinimumWidth` for the primary pane.
    nonisolated public func resolvedSecondaryWidth(proposed: Double, availableWidth: Double) -> Double {
        SplitLayoutMath.clampWidth(
            proposed,
            available: availableWidth,
            minimum: minimumSecondaryWidth,
            maximum: maximumSecondaryWidth,
            mainMinimum: mainMinimumWidth
        )
    }

    public var componentBody: some View {
        GeometryReader { proxy in
            let available = Double(proxy.size.width)
            let showSecondary = showsSecondary(for: available)
            let committedWidth = resolvedSecondaryWidth(proposed: secondaryWidth, availableWidth: available)

            HStack(spacing: 0) {
                primary
                    .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .clipped()

                if showSecondary {
                    let liveWidth = resolvedSecondaryWidth(proposed: committedWidth - drag, availableWidth: available)
                    ResizeDivider(
                        width: committedWidth,
                        defaultWidth: defaultSecondaryWidth,
                        accessibilityTitle: dividerTitle,
                        drag: $drag
                    ) { proposed in
                        let clamped = resolvedSecondaryWidth(proposed: proposed, availableWidth: available)
                        onResize(clamped, available)
                    }
                    .zIndex(1)
                    secondary
                        .frame(width: liveWidth, alignment: .topLeading)
                        .frame(maxHeight: .infinity)
                        .clipped()
                }
            }
            .animation(theme.animation(\.fast, reduceMotion: reduceMotion), value: showSecondary)
        }
    }
}
