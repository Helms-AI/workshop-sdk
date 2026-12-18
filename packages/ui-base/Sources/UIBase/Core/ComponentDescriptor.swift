import Foundation

/// Structural role of an inspectable component in a user interface.
public enum ComponentKind: String, Codable, CaseIterable, Sendable, Equatable, Hashable {
    case surface
    case panel
    case seam
    case service
    case openSlot
    case control
}

/// Implementation maturity of a component or slot.
public enum ComponentImplementationState: String, Codable, CaseIterable, Sendable, Equatable, Hashable, Identifiable {
    case live
    case fixture
    case unimplemented
    case open

    public var id: String { rawValue }

    /// Compact uppercase status label.
    public var shortLabel: String {
        switch self {
        case .live: "LIVE"
        case .fixture: "FIXTURE"
        case .unimplemented: "STUB"
        case .open: "OPEN"
        }
    }

    /// Human-readable status label.
    public var displayName: String {
        switch self {
        case .live: "Live"
        case .fixture: "Fixture"
        case .unimplemented: "Unimplemented"
        case .open: "Open"
        }
    }
}

/// One typed key-value metadata entry attached to a component descriptor.
public struct ComponentProperty: Codable, Equatable, Hashable, Sendable, Identifiable {
    public let id: String
    public let name: String
    public let value: String
    public let group: String

    public init(id: String? = nil, name: String, value: String, group: String = "General") {
        self.id = id ?? "\(group).\(name)"
        self.name = name
        self.value = value
        self.group = group
    }
}

/// Static, inspectable metadata describing one UI component, surface, or slot.
public struct ComponentDescriptor: Codable, Equatable, Hashable, Sendable, Identifiable {
    public let id: String
    public let name: String
    public let atomicLevel: AtomicLevel
    public let kind: ComponentKind
    public let contractID: String?
    public let implementation: ComponentImplementationState
    public let zTier: Int
    public let properties: [ComponentProperty]
    public let sourceLocation: SourceLocation?

    public init(
        id: String,
        name: String,
        atomicLevel: AtomicLevel,
        kind: ComponentKind,
        contractID: String? = nil,
        implementation: ComponentImplementationState = .live,
        zTier: Int? = nil,
        properties: [ComponentProperty] = [],
        sourceLocation: SourceLocation? = nil,
        filePath: StaticString = #fileID,
        line: UInt = #line
    ) {
        self.id = id
        self.name = name
        self.atomicLevel = atomicLevel
        self.kind = kind
        self.contractID = contractID
        self.implementation = implementation
        self.zTier = zTier ?? atomicLevel.defaultZTier
        self.properties = properties
        self.sourceLocation = sourceLocation ?? SourceLocation(filePath: "\(filePath)", line: Int(line))
    }
}
