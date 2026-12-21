import SwiftUI
import UIBase
import WorkshopTheme

/// Renders Debug Mode layer borders and labels or Developer Mode hover pills for inspectable components.
@available(macOS 14, *)
public struct InspectionOverlayView: View {
    public let context: InspectionOverlayContext
    @Environment(\.workshopTheme) private var theme

    public init(context: InspectionOverlayContext) {
        self.context = context
    }

    public var body: some View {
        switch context.mode {
        case .off:
            EmptyView()
        case .debug:
            debugOverlay
        case .developer:
            if context.isHovered {
                developerHoverOverlay
            }
        }
    }

    private var debugOverlay: some View {
        let accent = borderColor
        return ZStack(alignment: .topLeading) {
            Rectangle()
                .strokeBorder(
                    accent.color,
                    style: StrokeStyle(
                        lineWidth: context.isSelected ? Metrics.focusRingWidth : Metrics.hairline,
                        dash: context.descriptor.atomicLevel == .slot ? Metrics.dash : []
                    )
                )
            if context.showLabels {
                HStack(spacing: theme.space.s1) {
                    Text("L\(context.depth)")
                        .font(theme.monospaced(\.axis, weight: .bold))
                        .foregroundStyle(theme.color(\.onAccent))
                        .padding(.horizontal, theme.space.s1)
                        .background(accent.color)
                    Text(context.descriptor.atomicLevel.shortLabel)
                        .font(theme.monospaced(\.axis, weight: .semibold))
                        .foregroundStyle(accent.color)
                    Text(context.descriptor.name)
                        .font(theme.monospaced(\.axis))
                        .foregroundStyle(theme.color(\.text100))
                        .lineLimit(1)
                }
                .padding(.horizontal, theme.space.s1)
                .padding(.vertical, theme.space.s0_5)
                .background(theme.color(\.bg100).opacity(0.92))
                .surfaceBorder(accent)
            }
        }
    }

    private var developerHoverOverlay: some View {
        let accent = theme.colors.accent
        return ZStack(alignment: .topTrailing) {
            Rectangle()
                .strokeBorder(accent.color.opacity(0.7), lineWidth: Metrics.hairline)
            HStack(spacing: theme.space.s1) {
                Text(context.descriptor.atomicLevel.shortLabel)
                    .font(theme.monospaced(\.axis, weight: .semibold))
                    .foregroundStyle(theme.color(\.accentText))
                Text(context.descriptor.name)
                    .font(theme.monospaced(\.axis))
                    .foregroundStyle(theme.color(\.text100))
                    .lineLimit(1)
            }
            .padding(.horizontal, theme.space.s1_5)
            .padding(.vertical, theme.space.s0_5)
            .background(theme.color(\.bg200).opacity(0.94))
            .surfaceBorder(accent)
        }
    }

    private var borderColor: ThemeColor {
        if context.isSelected {
            return theme.colors.signal
        }
        switch context.descriptor.atomicLevel {
        case .slot: return theme.colors.accent
        case .atom: return theme.colors.info
        case .molecule: return theme.colors.success
        case .organism: return theme.colors.warning
        case .template, .page: return theme.colors.line300
        }
    }
}

/// Renders an interactive seam outline when inspecting a seam boundary.
@available(macOS 14, *)
public struct SeamBoundaryModifier: ViewModifier {
    public let interaction: SeamInteraction
    @Environment(\.workshopTheme) private var theme
    @State private var isHovered = false

    public init(interaction: SeamInteraction) {
        self.interaction = interaction
    }

    @MainActor
    static func makeHoverAction(_ isHovered: Binding<Bool>) -> (Bool) -> Void {
        { hovering in
            isHovered.wrappedValue = hovering
        }
    }

    @MainActor
    static func makeSelectAction(_ interaction: SeamInteraction) -> () -> Void {
        {
            interaction.onSelect()
        }
    }

    public func body(content: Content) -> some View {
        content
            .overlay(alignment: .topLeading) {
                if interaction.isInspecting {
                    let stroke = interaction.isSelected ? theme.colors.signal : (isHovered ? theme.colors.accent : theme.colors.line300)
                    ZStack(alignment: .topLeading) {
                        Rectangle()
                            .strokeBorder(
                                stroke.color,
                                style: StrokeStyle(
                                    lineWidth: interaction.isSelected ? Metrics.focusRingWidth : Metrics.hairline,
                                    dash: interaction.seam.kind == .slot ? Metrics.dash : []
                                )
                            )
                            .contentShape(Rectangle())
                            .onHover(perform: Self.makeHoverAction($isHovered))
                            .onTapGesture(perform: Self.makeSelectAction(interaction))
                        if interaction.isSelected || isHovered {
                            HStack(spacing: theme.space.s1) {
                                Text(interaction.seam.label)
                                    .font(theme.monospaced(\.axis, weight: .medium))
                                    .foregroundStyle(theme.color(\.text100))
                                    .lineLimit(1)
                                Button {
                                    interaction.onMention()
                                } label: {
                                    Text("@")
                                        .font(theme.monospaced(\.axis, weight: .bold))
                                        .foregroundStyle(theme.color(\.accentText))
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Mention \(interaction.seam.label)")
                            }
                            .padding(.horizontal, theme.space.s1_5)
                            .padding(.vertical, theme.space.s0_5)
                            .background(theme.color(\.bg100).opacity(0.94))
                            .surfaceBorder(stroke)
                        }
                    }
                }
            }
    }
}

@available(macOS 14, *)
public extension View {
    /// Attaches a themed seam boundary overlay driven by `UIBase.SeamInteraction`.
    func seamBoundary(_ interaction: SeamInteraction) -> some View {
        modifier(SeamBoundaryModifier(interaction: interaction))
    }
}
