import SwiftUI

/// Active inspection mode supplied by a host or developer overlay.
public enum InspectionMode: String, Codable, CaseIterable, Sendable, Equatable, Hashable {
    case off
    case debug
    case developer
}

/// Summary of one extension contribution mounted into an open slot.
public struct SlotContributionItem: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: String
    public let title: String
    public let summary: String
    public let sourceProvider: String

    public init(id: String, title: String, summary: String, sourceProvider: String) {
        self.id = id
        self.title = title
        self.summary = summary
        self.sourceProvider = sourceProvider
    }
}

/// Summary of an active in-progress draft targeting a specific open slot.
public struct SlotDraftItem: Codable, Sendable, Equatable, Hashable {
    public let slotID: String
    public let title: String
    public let summary: String
    public let isReady: Bool

    public init(slotID: String, title: String, summary: String, isReady: Bool) {
        self.slotID = slotID
        self.title = title
        self.summary = summary
        self.isReady = isReady
    }
}

/// Contextual data passed to a host-provided overlay renderer when inspecting a component.
public struct InspectionOverlayContext: Sendable {
    public let descriptor: ComponentDescriptor
    public let depth: Int
    public let parentID: String?
    public let isSelected: Bool
    public let isHovered: Bool
    public let showLabels: Bool
    public let mode: InspectionMode

    public init(
        descriptor: ComponentDescriptor,
        depth: Int,
        parentID: String?,
        isSelected: Bool,
        isHovered: Bool,
        showLabels: Bool,
        mode: InspectionMode
    ) {
        self.descriptor = descriptor
        self.depth = depth
        self.parentID = parentID
        self.isSelected = isSelected
        self.isHovered = isHovered
        self.showLabels = showLabels
        self.mode = mode
    }
}

/// Unstyled dependency-injection hook connecting inspectable views to a host inspector overlay.
public struct InspectionHook: Sendable {
    public let mode: InspectionMode
    public let visibleLevels: Set<AtomicLevel>
    public let selectedID: String?
    public let hoveredID: String?
    public let showLabels: Bool
    public let activeSlotDraft: SlotDraftItem?
    public let onSelect: @MainActor @Sendable (ComponentDescriptor) -> Void
    public let onHover: @MainActor @Sendable (String?) -> Void
    public let onSelectOpenSlot: @MainActor @Sendable (String) -> Void
    public let renderOverlay: @MainActor @Sendable (InspectionOverlayContext) -> AnyView
    public let elementPickerActive: Bool
    public let onReportSnapshot: (@MainActor @Sendable (ComponentGeometrySnapshot) -> Void)?
    public let onOpenInEditor: (@MainActor @Sendable (SourceLocation) -> Void)?
    public let onAttachToAssistant: (@MainActor @Sendable (ElementContextPayload) -> Void)?

    public init(
        mode: InspectionMode = .off,
        visibleLevels: Set<AtomicLevel> = Set(AtomicLevel.allCases),
        selectedID: String? = nil,
        hoveredID: String? = nil,
        showLabels: Bool = true,
        activeSlotDraft: SlotDraftItem? = nil,
        onSelect: @escaping @MainActor @Sendable (ComponentDescriptor) -> Void = { _ in },
        onHover: @escaping @MainActor @Sendable (String?) -> Void = { _ in },
        onSelectOpenSlot: @escaping @MainActor @Sendable (String) -> Void = { _ in },
        renderOverlay: @escaping @MainActor @Sendable (InspectionOverlayContext) -> AnyView = { _ in AnyView(EmptyView()) },
        elementPickerActive: Bool = false,
        onReportSnapshot: (@MainActor @Sendable (ComponentGeometrySnapshot) -> Void)? = nil,
        onOpenInEditor: (@MainActor @Sendable (SourceLocation) -> Void)? = nil,
        onAttachToAssistant: (@MainActor @Sendable (ElementContextPayload) -> Void)? = nil
    ) {
        self.mode = mode
        self.visibleLevels = visibleLevels
        self.selectedID = selectedID
        self.hoveredID = hoveredID
        self.showLabels = showLabels
        self.activeSlotDraft = activeSlotDraft
        self.onSelect = onSelect
        self.onHover = onHover
        self.onSelectOpenSlot = onSelectOpenSlot
        self.renderOverlay = renderOverlay
        self.elementPickerActive = elementPickerActive
        self.onReportSnapshot = onReportSnapshot
        self.onOpenInEditor = onOpenInEditor
        self.onAttachToAssistant = onAttachToAssistant
    }

    /// Returns `true` when inspection is active and the descriptor's atomic level is enabled.
    public func shouldInspect(_ descriptor: ComponentDescriptor) -> Bool {
        mode != .off && visibleLevels.contains(descriptor.atomicLevel)
    }
}

public extension EnvironmentValues {
    @Entry var inspectionHook: InspectionHook? = nil
    @Entry var slotContributions: [String: [SlotContributionItem]] = [:]
}
