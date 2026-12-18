import Foundation

/// Pure rules for docked shell drawers: how wide the centre stays and which drawers give way.
public enum ADEShellDockingPolicy {
    /// The centre stage never shrinks below this width.
    public static let minimumCenterWidth: Double = 480

    /// One docked drawer. A lower `priority` collapses first.
    public struct Claim: Equatable, Sendable {
        public let id: String
        public let width: Double
        public let priority: Int

        public init(id: String, width: Double, priority: Int) {
            self.id = id
            self.width = max(0, width)
            self.priority = priority
        }
    }

    public static func centerWidth(total: Double, claims: [Claim]) -> Double {
        total - claims.reduce(0) { $0 + $1.width }
    }

    /// Drawer ids to collapse, lowest priority first, so the centre reaches `minimumCenter`.
    public static func idsToCollapse(
        total: Double,
        claims: [Claim],
        minimumCenter: Double = minimumCenterWidth
    ) -> [String] {
        var remaining = claims
        var collapsed: [String] = []
        for claim in claims.sorted(by: { $0.priority < $1.priority }) {
            guard centerWidth(total: total, claims: remaining) < minimumCenter else { break }
            collapsed.append(claim.id)
            remaining.removeAll { $0.id == claim.id }
        }
        return collapsed
    }

    /// Top inset that keeps toasts below a right drawer's header row and its close button.
    public static func toastTopInset(rightDrawerOpen: Bool, headerHeight: Double = 52) -> Double {
        rightDrawerOpen ? headerHeight : 0
    }
}

/// Remembers a mode that a temporary state replaced so leaving that state can restore it.
public struct ADEDockModeMemory<Mode: Equatable & Sendable>: Sendable {
    private var saved: Mode?

    public init() {}

    /// Stores `mode` unless one is already stored. Re-entering never overwrites the original.
    public mutating func remember(_ mode: Mode) {
        if saved == nil { saved = mode }
    }

    /// Returns the stored mode once, then clears it.
    public mutating func restore() -> Mode? {
        defer { saved = nil }
        return saved
    }
}
