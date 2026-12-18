import Foundation

/// Category of an inspectable seam boundary.
public enum SeamKind: String, Codable, CaseIterable, Sendable, Equatable, Hashable {
    case slot
    case control
    case surface
}

/// Identifies a single seam boundary in a view hierarchy.
public struct SeamDescriptor: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: String
    public let label: String
    public let kind: SeamKind

    public init(id: String, label: String, kind: SeamKind) {
        self.id = id
        self.label = label
        self.kind = kind
    }
}

/// Interaction contract for selecting or mentioning a seam while inspecting.
public struct SeamInteraction: Sendable {
    public let seam: SeamDescriptor
    public let isInspecting: Bool
    public let isSelected: Bool
    public let onSelect: @MainActor @Sendable () -> Void
    public let onMention: @MainActor @Sendable () -> Void

    public init(
        seam: SeamDescriptor,
        isInspecting: Bool,
        isSelected: Bool,
        onSelect: @escaping @MainActor @Sendable () -> Void = {},
        onMention: @escaping @MainActor @Sendable () -> Void = {}
    ) {
        self.seam = seam
        self.isInspecting = isInspecting
        self.isSelected = isSelected
        self.onSelect = onSelect
        self.onMention = onMention
    }
}
