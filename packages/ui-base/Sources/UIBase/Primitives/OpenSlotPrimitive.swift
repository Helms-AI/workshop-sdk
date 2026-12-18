import Foundation

/// Layout orientation for an extensible open slot container.
public enum OpenSlotAxis: String, Codable, CaseIterable, Sendable, Equatable, Hashable {
    case horizontal
    case vertical
}

/// Resolved presentation state for an open slot given its contributions and active inspection hook.
public enum OpenSlotMode: Sendable, Equatable {
    /// One or more provider contributions are mounted in this slot.
    case contributions([SlotContributionItem])
    /// Developer mode is active and holds an in-progress draft targeting this slot.
    case developerDraft(SlotDraftItem)
    /// Developer mode is active with no draft yet; render an interactive add/target trigger.
    case developerTrigger
    /// Debug inspection mode is active; render a passive outline for the empty slot.
    case debugOutline
    /// Slot is empty and inspection is off or filtered out; render nothing.
    case hidden
}

/// Pure state resolver for open extension slots.
public enum OpenSlotPrimitive: Sendable {
    /// Resolves how an open slot should render based on mounted contributions and the active `InspectionHook`.
    public static func resolve(
        slotID: String,
        contributions: [SlotContributionItem],
        hook: InspectionHook?
    ) -> OpenSlotMode {
        if !contributions.isEmpty {
            return .contributions(contributions)
        }
        guard let hook else { return .hidden }
        switch hook.mode {
        case .off:
            return .hidden
        case .debug:
            return hook.visibleLevels.contains(.slot) ? .debugOutline : .hidden
        case .developer:
            if let draft = hook.activeSlotDraft, draft.slotID == slotID {
                return .developerDraft(draft)
            }
            return hook.visibleLevels.contains(.slot) ? .developerTrigger : .hidden
        }
    }
}
