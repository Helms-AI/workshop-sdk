import Foundation

/// Pure keyboard-navigation and query-normalization helpers for search inputs and result lists.
public struct SearchHighlightState: Sendable, Equatable {
    public init() {}

    /// Moves a highlighted item ID by `step` within `ids`, clamping at both ends.
    /// When `current` is `nil` or missing from `ids`, moving backward picks the last item and moving forward picks the first.
    public static func move(_ current: String?, by step: Int, in ids: [String]) -> String? {
        guard !ids.isEmpty else { return nil }
        guard let current, let index = ids.firstIndex(of: current) else {
            return step < 0 ? ids.last : ids.first
        }
        let target = min(max(index + step, 0), ids.count - 1)
        return ids[target]
    }

    /// Trims and optionally length-clamps `text`, returning `nil` when unchanged from `previous`.
    public static func normalize(_ text: String, previous: String, limit: Int? = nil) -> String? {
        var trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let limit {
            trimmed = String(trimmed.prefix(max(0, limit)))
        }
        return trimmed == previous ? nil : trimmed
    }
}
