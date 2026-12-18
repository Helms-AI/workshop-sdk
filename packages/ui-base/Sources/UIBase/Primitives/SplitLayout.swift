import Foundation

/// Pure layout math for resizable split panes.
public struct SplitLayoutMath: Sendable, Equatable {
    /// Default keyboard or accessibility resize increment in points.
    public static let defaultKeyboardStep: Double = 16

    public init() {}

    /// Clamps a proposed pane width to `[minimum, maximum]` while preserving `mainMinimum` for the sibling pane.
    public static func clampWidth(
        _ proposed: Double,
        available: Double,
        minimum: Double,
        maximum: Double,
        mainMinimum: Double
    ) -> Double {
        let low = max(0, min(minimum, maximum))
        let high = max(low, max(minimum, maximum))
        guard proposed.isFinite else { return low }
        let safeAvailable = available.isFinite ? max(0, available) : high
        let safeMainMin = mainMinimum.isFinite ? max(0, mainMinimum) : 0
        let budgetMax = max(low, safeAvailable - safeMainMin)
        let effectiveMax = min(high, budgetMax)
        return min(max(proposed, low), effectiveMax)
    }

    /// Returns `true` when the container width is too narrow for a side-by-side split.
    public static func shouldCollapse(available: Double, threshold: Double) -> Bool {
        guard available.isFinite, threshold.isFinite else { return false }
        return available < threshold
    }

    /// Steps a split pane width by `delta` and clamps the result into valid bounds.
    public static func stepped(
        from current: Double,
        delta: Double,
        available: Double,
        minimum: Double,
        maximum: Double,
        mainMinimum: Double
    ) -> Double {
        clampWidth(
            current + delta,
            available: available,
            minimum: minimum,
            maximum: maximum,
            mainMinimum: mainMinimum
        )
    }
}
