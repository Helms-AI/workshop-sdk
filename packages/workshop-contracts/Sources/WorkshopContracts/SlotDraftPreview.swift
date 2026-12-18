import Foundation

/// Lifecycle phase of an in-progress plugin being constructed live inside an open workbench slot.
public enum SlotDraftPhase: String, Codable, CaseIterable, Sendable, Equatable, Hashable {
    case planning
    case wiringSeams
    case previewing
    case readyForApproval

    public var badgeLabel: String {
        switch self {
        case .planning: "PLANNING"
        case .wiringSeams: "WIRING"
        case .previewing: "PREVIEW"
        case .readyForApproval: "READY"
        }
    }
}

/// Declarative, token-rendered live preview of a plugin being constructed in real time inside an open slot.
/// Never executes unapproved code; requires explicit host approval before activation.
public struct SlotDraftPreview: Codable, Equatable, Hashable, Sendable, Identifiable {
    public let id: String
    public let slotID: String
    public let containerName: String
    public let title: String
    public let symbol: String
    public let role: String
    public let phase: SlotDraftPhase
    public let boundContracts: [String]
    public let previewText: String
    public let summary: String

    public init(
        id: String = UUID().uuidString,
        slotID: String,
        containerName: String,
        title: String,
        symbol: String = "hammer.fill",
        role: String = "status",
        phase: SlotDraftPhase,
        boundContracts: [String] = [],
        previewText: String,
        summary: String = ""
    ) {
        self.id = id
        self.slotID = slotID
        self.containerName = containerName
        self.title = title
        self.symbol = symbol
        self.role = role
        self.phase = phase
        self.boundContracts = boundContracts
        self.previewText = previewText
        self.summary = summary
    }
}
