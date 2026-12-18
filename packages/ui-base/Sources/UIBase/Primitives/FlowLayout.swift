import SwiftUI

/// The computed placement origins and bounding size for a flow layout pass.
public struct FlowArrangement: Equatable, Sendable {
    public let origins: [CGPoint]
    public let size: CGSize

    public init(origins: [CGPoint], size: CGSize) {
        self.origins = origins
        self.size = size
    }
}

/// Lays subviews out in horizontal rows, wrapping to a new row when the available width is exceeded.
public struct FlowLayout: Layout {
    public let horizontalSpacing: Double
    public let verticalSpacing: Double

    public init(horizontalSpacing: Double = 0, verticalSpacing: Double = 0) {
        self.horizontalSpacing = max(0, horizontalSpacing)
        self.verticalSpacing = max(0, verticalSpacing)
    }

    public init(spacing: Double) {
        self.init(horizontalSpacing: spacing, verticalSpacing: spacing)
    }

    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        return Self.arrange(
            sizes: sizes,
            width: proposal.width ?? .infinity,
            horizontalSpacing: horizontalSpacing,
            verticalSpacing: verticalSpacing
        ).size
    }

    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let frames = Self.arrange(
            sizes: sizes,
            width: bounds.width,
            horizontalSpacing: horizontalSpacing,
            verticalSpacing: verticalSpacing
        ).origins
        for (subview, origin) in zip(subviews, frames) {
            subview.place(
                at: CGPoint(x: bounds.minX + origin.x, y: bounds.minY + origin.y),
                proposal: .unspecified
            )
        }
    }

    /// Computes item origins and total size for `sizes` wrapped within `width`.
    public static func arrange(
        sizes: [CGSize],
        width: CGFloat,
        horizontalSpacing: CGFloat = 0,
        verticalSpacing: CGFloat = 0
    ) -> FlowArrangement {
        let hSpacing = max(0, horizontalSpacing)
        let vSpacing = max(0, verticalSpacing)
        var origins: [CGPoint] = []
        origins.reserveCapacity(sizes.count)
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var widest: CGFloat = 0

        for size in sizes {
            if x > 0 && x + size.width > width {
                x = 0
                y += rowHeight + vSpacing
                rowHeight = 0
            }
            origins.append(CGPoint(x: x, y: y))
            x += size.width + hSpacing
            rowHeight = max(rowHeight, size.height)
            widest = max(widest, x - hSpacing)
        }

        let totalHeight = sizes.isEmpty ? 0 : y + rowHeight
        return FlowArrangement(origins: origins, size: CGSize(width: widest, height: totalHeight))
    }

    /// Convenience overload with uniform horizontal and vertical spacing.
    public static func arrange(
        sizes: [CGSize],
        width: CGFloat,
        spacing: CGFloat
    ) -> FlowArrangement {
        arrange(sizes: sizes, width: width, horizontalSpacing: spacing, verticalSpacing: spacing)
    }
}
