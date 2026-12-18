import SwiftUI

/// Tracks parent slot identity and nesting depth down the SwiftUI view hierarchy.
public struct SlotContext: Equatable, Hashable, Sendable {
    public let parentID: String?
    public let depth: Int

    public init(parentID: String? = nil, depth: Int = 0) {
        self.parentID = parentID
        self.depth = max(0, depth)
    }

    /// Returns a child context with `id` as the new parent and incremented depth.
    public func child(_ id: String) -> SlotContext {
        SlotContext(parentID: id, depth: depth + 1)
    }
}

public extension EnvironmentValues {
    @Entry var slotContext = SlotContext()
}

private struct SlotChildModifier: ViewModifier {
    let slotID: String
    @Environment(\.slotContext) private var slotContext

    func body(content: Content) -> some View {
        content.environment(\.slotContext, slotContext.child(slotID))
    }
}

public extension View {
    /// Propagates a child `SlotContext` for descendants of `slotID`.
    func slotChild(_ slotID: String) -> some View {
        modifier(SlotChildModifier(slotID: slotID))
    }
}
