import Foundation

/// Versioned contract for the pluggable Debug Inspector system plugin and its pluggable presentation modes.
/// The host builds a read-only `DebugProjection` filtered by developer level. Nothing here invokes a plugin
/// or exposes credentials or permission decisions.
public enum DebugInspectorContract {
    public static let contractID = "ade/debug-inspector@0.1"
    public static let modeContractID = "ade/debug-inspector-mode@0.1"
}

/// The active developer visibility tier used by the host to filter seams, contracts and hierarchy metadata.
public enum DebugDeveloperLevel: String, Codable, CaseIterable, Sendable, Equatable, Hashable, Identifiable {
    case external
    case internalDeveloper
    case system

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .external: "External"
        case .internalDeveloper: "Internal"
        case .system: "System"
        }
    }

    public var badge: String {
        switch self {
        case .external: "EXT DEV"
        case .internalDeveloper: "INT DEV"
        case .system: "SYS DEV"
        }
    }
}

/// What kind of pluggable component a debug node represents.
public enum DebugPluginKind: String, Codable, CaseIterable, Sendable, Equatable, Hashable {
    case surface
    case panel
    case seam
    case service
    case openSlot

    public var displayName: String {
        switch self {
        case .surface: "Surface slot"
        case .panel: "Installed panel"
        case .seam: "Extension seam"
        case .service: "Service"
        case .openSlot: "Open plugin slot"
        }
    }
}

/// Whether a pluggable component is backed by a real live implementation, a static/fake fixture, an unimplemented UI stub, or an open available slot.
public enum DebugImplementationState: String, Codable, CaseIterable, Sendable, Equatable, Hashable, Identifiable {
    case live
    case fixture
    case unimplemented
    case open

    public var id: String { rawValue }

    public var shortLabel: String {
        switch self {
        case .live: "LIVE"
        case .fixture: "MOCK"
        case .unimplemented: "STUB"
        case .open: "OPEN"
        }
    }

    public var displayName: String {
        switch self {
        case .live: "Live implementation"
        case .fixture: "Static / Fake fixture"
        case .unimplemented: "Unimplemented UI"
        case .open: "Open plugin slot"
        }
    }
}

public extension ProviderBacking {
    /// Maps a self-describing `ProviderDescriptor.backing` to its Debug Inspector implementation state.
    var implementationState: DebugImplementationState {
        switch self {
        case .live: .live
        case .fixture: .fixture
        case .unimplemented: .unimplemented
        }
    }
}

/// Built-in presentation mode identifier.
public enum DebugPresentationModeID: String, Codable, CaseIterable, Sendable, Equatable, Hashable, Identifiable {
    case unified = "unified"

    public var id: String { rawValue }

    public var displayName: String { "Debug Studio" }
    public var shortName: String { "Studio" }
}

/// One declared contract or extension seam exposed by a pluggable component.
public struct DebugSeamDescriptor: Codable, Equatable, Hashable, Sendable, Identifiable {
    public let id: String
    public let contract: String
    public let operation: String?
    public let publicContract: Bool
    public let spiVersion: String?
    public let transport: String?
    public let audience: [PluginAudience]

    public init(
        id: String? = nil,
        contract: String,
        operation: String? = nil,
        publicContract: Bool,
        spiVersion: String? = nil,
        transport: String? = nil,
        audience: [PluginAudience] = []
    ) {
        self.id = id ?? (operation.map { contract + "#" + $0 } ?? contract)
        self.contract = contract
        self.operation = operation
        self.publicContract = publicContract
        self.spiVersion = spiVersion
        self.transport = transport
        self.audience = audience
    }
}

/// One declared capability or feature advertised by a plugin's descriptor.
public struct DebugCapabilityDescriptor: Codable, Equatable, Hashable, Sendable, Identifiable {
    public let id: String
    public let name: String
    public let detail: String?

    public init(id: String? = nil, name: String, detail: String? = nil) {
        self.id = id ?? name
        self.name = name
        self.detail = detail
    }
}

/// A typed, read-only property row projected by the host for inspection.
public struct DebugPropertyField: Codable, Equatable, Hashable, Sendable, Identifiable {
    public enum Group: String, Codable, CaseIterable, Sendable, Equatable, Hashable {
        case identity
        case contract
        case hierarchy
        case runtime
    }

    public let id: String
    public let name: String
    public let value: String
    public let group: Group

    public init(name: String, value: String, group: Group = .identity) {
        self.id = group.rawValue + ":" + name
        self.name = name
        self.value = value
        self.group = group
    }
}

/// One live SPI or command envelope captured by the host Wire Tap on a seam.
public struct DebugTraceEntry: Codable, Equatable, Hashable, Sendable, Identifiable {
    public let id: String
    public let contract: String
    public let operation: String
    public let status: String
    public let latencyMs: Int?
    public let correlationID: String?
    public let responsePreview: String?

    public init(
        id: String,
        contract: String,
        operation: String,
        status: String,
        latencyMs: Int? = nil,
        correlationID: String? = nil,
        responsePreview: String? = nil
    ) {
        self.id = id
        self.contract = contract
        self.operation = operation
        self.status = status
        self.latencyMs = latencyMs
        self.correlationID = correlationID
        self.responsePreview = responsePreview
    }
}

/// One compatible provider that can be hot-swapped into a slot in place.
public struct DebugCompatibleProvider: Codable, Equatable, Hashable, Sendable, Identifiable {
    public let id: String
    public let name: String
    public let contract: String
    public let backing: DebugImplementationState
    public let active: Bool

    public init(id: String, name: String, contract: String, backing: DebugImplementationState, active: Bool) {
        self.id = id
        self.name = name
        self.contract = contract
        self.backing = backing
        self.active = active
    }
}

/// Machine-readable Mock → Live readiness radar computed directly from the inferred workbench graph.
public struct DebugMigrationSummary: Codable, Equatable, Sendable {
    public let liveCount: Int
    public let mockCount: Int
    public let stubCount: Int
    public let openCount: Int

    public init(nodes: [DebugNode]) {
        self.liveCount = nodes.filter { $0.implementation == .live }.count
        self.mockCount = nodes.filter { $0.implementation == .fixture }.count
        self.stubCount = nodes.filter { $0.implementation == .unimplemented }.count
        self.openCount = nodes.filter { $0.implementation == .open }.count
    }

    public var implementedTotal: Int { liveCount + mockCount + stubCount }
    public var livePercentage: Int {
        guard implementedTotal > 0 else { return 100 }
        return Int((Double(liveCount) / Double(implementedTotal) * 100.0).rounded())
    }
}

/// Typed Slot Context Envelope emitted to AI agents (`WorkshopMCP` / Assistant) to fill an open slot or graduate a mock.
public struct DebugSlotEnvelope: Codable, Equatable, Sendable {
    public let action: String
    public let slotID: String
    public let name: String
    public let contract: String
    public let origin: PluginAudience
    public let implementation: DebugImplementationState
    public let depth: Int
    public let parentID: String?
    public let capabilities: [String]

    public init(action: String, node: DebugNode) {
        self.action = action
        self.slotID = node.id
        self.name = node.name
        self.contract = node.primaryContract ?? "ade/shell-slot@1"
        self.origin = node.origin
        self.implementation = node.implementation
        self.depth = node.depth
        self.parentID = node.parentID
        self.capabilities = node.capabilities.map(\.name)
    }

    public var promptSummary: String {
        let caps = capabilities.isEmpty ? "render" : capabilities.joined(separator: ", ")
        return """
        [\(action)] \(name) (\(slotID))
        Contract: \(contract) · Origin: \(origin.rawValue) · Backing: \(implementation.shortLabel) · Layer: L\(depth)
        Parent: \(parentID ?? "root") · Capabilities: \(caps)
        """
    }
}

/// Executable, serializable workbench slot graph shared by Debug Studio, CI guardrails, and `WorkshopMCP`.
public struct ADEWorkbenchGraph: Codable, Equatable, Sendable {
    public static let schemaVersion = 1
    public let schema: Int
    public let projectName: String
    public let developerLevel: DebugDeveloperLevel
    public let summary: DebugMigrationSummary
    public let nodes: [DebugNode]

    public init(projection: DebugProjection) {
        self.schema = Self.schemaVersion
        self.projectName = projection.projectName
        self.developerLevel = projection.developerLevel
        self.summary = DebugMigrationSummary(nodes: projection.nodes)
        self.nodes = projection.nodes
    }

    /// Evaluates architectural invariants for CI guardrails (returns empty array when all invariants hold).
    public func validateInvariants() -> [String] {
        var issues: [String] = []
        let byID = Dictionary(nodes.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        if byID.count != nodes.count {
            issues.append("Duplicate node IDs detected in workbench graph.")
        }
        for node in nodes {
            if let parentID = node.parentID {
                if let parent = byID[parentID] {
                    if node.depth <= parent.depth {
                        issues.append("Depth inversion on \(node.id) (L\(node.depth)) under \(parentID) (L\(parent.depth)).")
                    }
                } else {
                    issues.append("Orphan node \(node.id) references missing parent \(parentID).")
                }
            }
            if node.implementation == .live && node.seams.isEmpty && developerLevel != .external {
                issues.append("Live node \(node.id) has no declared contract seam.")
            }
            if node.kind == .openSlot && node.seams.isEmpty && developerLevel != .external {
                issues.append("Open slot \(node.id) has no declared slot contract seam.")
            }
            if node.origin == .thirdParty && node.parentID == "surface:toolbar" {
                issues.append("Third-party node \(node.id) mounted directly in system toolbar without slot boundary.")
            }
        }
        return issues
    }
}

/// A single inspectable plugin, slot, seam or service projected by the host.
public struct DebugNode: Codable, Equatable, Hashable, Sendable, Identifiable {
    public let id: String
    public let name: String
    public let pluginID: String
    public let origin: PluginAudience
    public let kind: DebugPluginKind
    public let implementation: DebugImplementationState
    public let version: String
    public let enabled: Bool
    public let depth: Int
    public let parentID: String?
    public let childIDs: [String]
    public let replacedProvider: Bool
    public let seams: [DebugSeamDescriptor]
    public let capabilities: [DebugCapabilityDescriptor]
    public let properties: [DebugPropertyField]
    public let compatibleProviders: [DebugCompatibleProvider]
    public let recentTraces: [DebugTraceEntry]
    public let canToggleEnabled: Bool

    public init(
        id: String,
        name: String,
        pluginID: String,
        origin: PluginAudience,
        kind: DebugPluginKind,
        implementation: DebugImplementationState = .live,
        version: String,
        enabled: Bool,
        depth: Int,
        parentID: String? = nil,
        childIDs: [String] = [],
        replacedProvider: Bool = false,
        seams: [DebugSeamDescriptor] = [],
        capabilities: [DebugCapabilityDescriptor] = [],
        properties: [DebugPropertyField] = [],
        compatibleProviders: [DebugCompatibleProvider] = [],
        recentTraces: [DebugTraceEntry] = [],
        canToggleEnabled: Bool = false
    ) {
        self.id = id
        self.name = name
        self.pluginID = pluginID
        self.origin = origin
        self.kind = kind
        self.implementation = implementation
        self.version = version
        self.enabled = enabled
        self.depth = max(0, depth)
        self.parentID = parentID
        self.childIDs = childIDs
        self.replacedProvider = replacedProvider
        self.seams = seams
        self.capabilities = capabilities
        self.properties = properties
        self.compatibleProviders = compatibleProviders
        self.recentTraces = recentTraces
        self.canToggleEnabled = canToggleEnabled
    }

    public var primaryContract: String? {
        seams.first?.contract
    }
}

/// Interactive filter controlling which plugin boundaries and layers are highlighted.
public struct DebugFilter: Codable, Equatable, Hashable, Sendable {
    public var origins: Set<PluginAudience>
    public var implementations: Set<DebugImplementationState>
    public var isolatedDepth: Int?
    public var showLabels: Bool
    public var pickMode: Bool
    public var hideFilteredContent: Bool

    public init(
        origins: Set<PluginAudience> = Set(PluginAudience.allCases),
        implementations: Set<DebugImplementationState> = Set(DebugImplementationState.allCases),
        isolatedDepth: Int? = nil,
        showLabels: Bool = false,
        pickMode: Bool = true,
        hideFilteredContent: Bool = false
    ) {
        self.origins = origins
        self.implementations = implementations
        self.isolatedDepth = isolatedDepth
        self.showLabels = showLabels
        self.pickMode = pickMode
        self.hideFilteredContent = hideFilteredContent
    }

    public func matches(_ node: DebugNode) -> Bool {
        guard origins.contains(node.origin), implementations.contains(node.implementation) else { return false }
        if let isolatedDepth, node.depth != isolatedDepth { return false }
        return true
    }

    public mutating func toggleOrigin(_ origin: PluginAudience) {
        if origins.contains(origin) {
            origins.remove(origin)
        } else {
            origins.insert(origin)
        }
    }

    public mutating func toggleImplementation(_ state: DebugImplementationState) {
        if implementations.contains(state) {
            implementations.remove(state)
        } else {
            implementations.insert(state)
        }
    }
}

/// Read-only host snapshot of all visible plugins, slots, seams and services for the active project and developer tier.
public struct DebugProjection: Codable, Equatable, Sendable {
    public let projectName: String
    public let developerLevel: DebugDeveloperLevel
    public let canSwitchDeveloperLevel: Bool
    public let nodes: [DebugNode]
    public let maxDepth: Int
    public let telemetrySummary: String?
    public let serviceGraph: ADEServiceGraph?

    public init(
        projectName: String,
        developerLevel: DebugDeveloperLevel,
        canSwitchDeveloperLevel: Bool = false,
        nodes: [DebugNode],
        telemetrySummary: String? = nil,
        serviceGraph: ADEServiceGraph? = nil
    ) {
        self.projectName = projectName
        self.developerLevel = developerLevel
        self.canSwitchDeveloperLevel = canSwitchDeveloperLevel
        self.nodes = nodes
        self.maxDepth = nodes.map(\.depth).max() ?? 0
        self.telemetrySummary = telemetrySummary
        self.serviceGraph = serviceGraph
    }

    public func node(id: String) -> DebugNode? {
        nodes.first { $0.id == id }
    }

    public func ancestry(of id: String) -> [DebugNode] {
        var chain: [DebugNode] = []
        var visited = Set<String>()
        var cursor = node(id: id)
        while let current = cursor, visited.insert(current.id).inserted {
            chain.append(current)
            cursor = current.parentID.flatMap { node(id: $0) }
        }
        return chain.reversed()
    }

    public func children(of id: String) -> [DebugNode] {
        nodes.filter { $0.parentID == id }
    }

    public var rootNodes: [DebugNode] {
        let ids = Set(nodes.map(\.id))
        return nodes.filter { node in
            guard let parentID = node.parentID else { return true }
            return !ids.contains(parentID)
        }
    }

    public func count(for origin: PluginAudience) -> Int {
        nodes.filter { $0.origin == origin }.count
    }

    public func count(for implementation: DebugImplementationState) -> Int {
        nodes.filter { $0.implementation == implementation }.count
    }

    public func visibleNodes(matching filter: DebugFilter) -> [DebugNode] {
        nodes.filter { filter.matches($0) }
    }
}
