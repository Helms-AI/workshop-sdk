import SwiftUI
import UIBase
import WorkshopTheme

/// Resolved orientation for ``ResponsiveSplit``.
@available(macOS 14, *)
public enum ResponsiveSplitOrientation: String, Sendable, Equatable {
    case horizontal
    case vertical
}

/// An adaptive two-region layout that renders side-by-side at or above `breakpoint`
/// and cleanly stacks vertically below `breakpoint` with zero horizontal clipping.
@available(macOS 14, *)
public struct ResponsiveSplit<Leading: View, Trailing: View>: InspectableComponent {
    public let breakpoint: Double
    public let leadingFraction: Double
    public let leadingMinWidth: Double
    public let leadingMaxWidth: Double
    public let spacing: Double?
    public let showsDivider: Bool
    private let leading: Leading
    private let trailing: Trailing

    @Environment(\.adeTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(
        breakpoint: Double = 760,
        leadingFraction: Double = 0.48,
        leadingMinWidth: Double = 340,
        leadingMaxWidth: Double = 470,
        spacing: Double? = nil,
        showsDivider: Bool = true,
        @ViewBuilder leading: () -> Leading,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.breakpoint = breakpoint
        self.leadingFraction = leadingFraction
        self.leadingMinWidth = leadingMinWidth
        self.leadingMaxWidth = leadingMaxWidth
        self.spacing = spacing
        self.showsDivider = showsDivider
        self.leading = leading()
        self.trailing = trailing()
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "template.responsive-split",
            name: "Responsive Split",
            atomicLevel: .template,
            kind: .panel,
            properties: [
                ComponentProperty(name: "breakpoint", value: "\(Int(breakpoint.rounded()))", group: "Layout"),
                ComponentProperty(name: "showsDivider", value: "\(showsDivider)", group: "Layout"),
            ]
        )
    }

    /// Determines whether the split lays out horizontally or stacks vertically for `availableWidth`.
    nonisolated public func orientation(for availableWidth: Double) -> ResponsiveSplitOrientation {
        guard availableWidth.isFinite, breakpoint.isFinite else { return .horizontal }
        return availableWidth < breakpoint ? .vertical : .horizontal
    }

    /// Computes the clamped leading column width in horizontal mode so neither column clips.
    nonisolated public func resolvedLeadingWidth(for availableWidth: Double, gap: Double) -> Double {
        guard availableWidth.isFinite, availableWidth > 0 else { return 0 }
        let safeGap = gap.isFinite ? max(0, gap) : 0
        let dividerWidth = showsDivider ? Metrics.hairline : 0
        let maxBudget = max(0, availableWidth - safeGap - dividerWidth)
        let low = max(0, min(leadingMinWidth, leadingMaxWidth))
        let high = max(low, max(leadingMinWidth, leadingMaxWidth))
        let clampedFraction = min(max(leadingFraction.isFinite ? leadingFraction : 0.5, 0.1), 0.9)
        let proposed = availableWidth * clampedFraction
        let clamped = min(max(proposed, low), high)
        return min(clamped, maxBudget)
    }

    public var componentBody: some View {
        GeometryReader { proxy in
            let available = Double(proxy.size.width)
            let resolvedGap = spacing ?? theme.space.s4
            let mode = orientation(for: available)

            Group {
                switch mode {
                case .horizontal:
                    let leadingWidth = resolvedLeadingWidth(for: available, gap: resolvedGap)
                    HStack(alignment: .top, spacing: 0) {
                        leading
                            .frame(width: leadingWidth, alignment: .topLeading)
                            .frame(maxHeight: .infinity, alignment: .topLeading)
                            .clipped()

                        if showsDivider {
                            Hairline(.vertical)
                                .padding(.horizontal, resolvedGap / 2)
                        } else if resolvedGap > 0 {
                            Spacer().frame(width: resolvedGap)
                        }

                        trailing
                            .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                            .clipped()
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

                case .vertical:
                    VStack(alignment: .leading, spacing: 0) {
                        leading
                            .frame(minWidth: 0, maxWidth: .infinity, alignment: .topLeading)
                            .clipped()

                        if showsDivider {
                            Hairline(.horizontal)
                                .padding(.vertical, resolvedGap / 2)
                        } else if resolvedGap > 0 {
                            Spacer().frame(height: resolvedGap)
                        }

                        trailing
                            .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                            .clipped()
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
            }
            .animation(theme.animation(\.fast, reduceMotion: reduceMotion), value: mode)
        }
    }
}
