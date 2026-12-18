import Foundation

/// Versioned SPI contract for inspecting invisible backend/service layers, delegates, subscriptions and channels.
public enum ServiceGraphContract {
    public static let contractID = "ade/service-graph@1"
    public static let lifecycleContractID = "ade/lifecycle-inspector@1"
}

/// Architectural plane grouping invisible backend services in the Debug Studio `Services` drawer.
public enum ServicePlane: String, Codable, CaseIterable, Sendable, Equatable, Hashable, Identifiable {
    case spiKernel
    case runtimeHost
    case channels
    case stores
    case remoteEdge

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .spiKernel: "SPI Kernel"
        case .runtimeHost: "Runtime Host"
        case .channels: "Channels & Routers"
        case .stores: "Stores & Caches"
        case .remoteEdge: "Remote Edge"
        }
    }

    public var shortLabel: String {
        switch self {
        case .spiKernel: "SPI"
        case .runtimeHost: "HOST"
        case .channels: "EIP"
        case .stores: "STORE"
        case .remoteEdge: "EDGE"
        }
    }
}

/// Reactive plumbing handle tracked for delegate, subscription, async task and capability grant inspection.
public enum ServiceBindingKind: String, Codable, CaseIterable, Sendable, Equatable, Hashable {
    case delegate
    case subscription
    case asyncTask
    case grant

    public var shortLabel: String {
        switch self {
        case .delegate: "DEL"
        case .subscription: "SUB"
        case .asyncTask: "TASK"
        case .grant: "GRANT"
        }
    }
}

/// One active or revoked delegate, subscription, async task or capability grant. Never contains credentials.
public struct ServiceLifecycleHandle: Codable, Equatable, Hashable, Sendable, Identifiable {
    public let id: String
    public let name: String
    public let kind: ServiceBindingKind
    public let owner: String
    public let active: Bool
    public let detail: String?

    public init(
        id: String,
        name: String,
        kind: ServiceBindingKind,
        owner: String,
        active: Bool,
        detail: String? = nil
    ) {
        self.id = id
        self.name = name
        self.kind = kind
        self.owner = owner
        self.active = active
        self.detail = detail
    }
}

/// Fault-injection mode that System developers can toggle on a backend service seam to verify degraded UI states.
public enum ServiceFaultMode: String, Codable, CaseIterable, Sendable, Equatable, Hashable, Identifiable {
    case none
    case offline
    case denyPermission
    case cacheMiss

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .none: "Normal"
        case .offline: "Simulate Offline"
        case .denyPermission: "Deny Permission"
        case .cacheMiss: "Force Cache Miss"
        }
    }

    public var shortBadge: String? {
        switch self {
        case .none: nil
        case .offline: "OFFLINE"
        case .denyPermission: "DENIED"
        case .cacheMiss: "MISS"
        }
    }
}

/// Live invocation counters and latency metrics observed on a backend service seam.
public struct ServiceMetrics: Codable, Equatable, Hashable, Sendable {
    public let callCount: Int
    public let errorCount: Int
    public let lastLatencyMs: Int?

    public init(callCount: Int = 0, errorCount: Int = 0, lastLatencyMs: Int? = nil) {
        self.callCount = callCount
        self.errorCount = errorCount
        self.lastLatencyMs = lastLatencyMs
    }
}

/// Reusable feature flags allowing Debug Mode, Developer Mode, and custom plugins to compose
/// only the inspection capabilities they need from the shared component suite.
public enum InspectorCapabilityFeature: String, Codable, CaseIterable, Sendable, Equatable, Hashable {
    case boundaries
    case hideFiltered
    case layersDrawer
    case propertiesDrawer
    case servicesDrawer
    case wireTap
    case lifecycleHandles
    case serviceProbe
    case serviceZoom
    case faultInjection
    case hotSwap
    case slotAuthoring
    case bindingSnippets

    public static let debugModeDefault: Set<InspectorCapabilityFeature> = Set(allCases)
    public static let developerModeDefault: Set<InspectorCapabilityFeature> = [
        .layersDrawer, .propertiesDrawer, .servicesDrawer, .wireTap,
        .serviceProbe, .serviceZoom, .hotSwap, .slotAuthoring, .bindingSnippets
    ]
}

/// One invisible backend service, SPI port, channel, store or remote edge worker projected by the host.
public struct ServiceNode: Codable, Equatable, Hashable, Sendable, Identifiable {
    public let id: String
    public let name: String
    public let plane: ServicePlane
    public let contract: String
    public let origin: PluginAudience
    public let implementation: DebugImplementationState
    public let backingSummary: String
    public let providers: [String]
    public let upstreamUINodeIDs: [String]
    public let downstreamServiceIDs: [String]
    public let delegates: [ServiceLifecycleHandle]
    public let properties: [DebugPropertyField]
    public let metrics: ServiceMetrics
    public let faultMode: ServiceFaultMode
    public let canProbe: Bool
    public let canInjectFault: Bool

    public init(
        id: String,
        name: String,
        plane: ServicePlane,
        contract: String,
        origin: PluginAudience,
        implementation: DebugImplementationState,
        backingSummary: String,
        providers: [String] = [],
        upstreamUINodeIDs: [String] = [],
        downstreamServiceIDs: [String] = [],
        delegates: [ServiceLifecycleHandle] = [],
        properties: [DebugPropertyField] = [],
        metrics: ServiceMetrics = ServiceMetrics(),
        faultMode: ServiceFaultMode = .none,
        canProbe: Bool = true,
        canInjectFault: Bool = false
    ) {
        self.id = id
        self.name = name
        self.plane = plane
        self.contract = contract
        self.origin = origin
        self.implementation = implementation
        self.backingSummary = backingSummary
        self.providers = providers
        self.upstreamUINodeIDs = upstreamUINodeIDs
        self.downstreamServiceIDs = downstreamServiceIDs
        self.delegates = delegates
        self.properties = properties
        self.metrics = metrics
        self.faultMode = faultMode
        self.canProbe = canProbe
        self.canInjectFault = canInjectFault
    }

    /// Encodes a single binding as JSON, preserving literal contract and provider IDs.
    public var bindingSnippet: String {
        struct Binding: Encodable {
            let provider: String
        }
        struct Snippet: Encodable {
            let bindings: [String: Binding]
        }
        let binding = Binding(provider: providers.first ?? "my-provider-id")
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .withoutEscapingSlashes]
        guard let data = try? encoder.encode(Snippet(bindings: [contract: binding])) else { return "" }
        return String(decoding: data, as: UTF8.self)
    }

    /// Converts a backend service into a `DebugNode` so the unified Properties panel can inspect it seamlessly.
    public var asDebugNode: DebugNode {
        var props = [
            DebugPropertyField(name: "Plane", value: plane.displayName, group: .hierarchy),
            DebugPropertyField(name: "Backing", value: backingSummary, group: .runtime)
        ]
        if !providers.isEmpty {
            props.append(DebugPropertyField(name: "Providers", value: providers.joined(separator: ", "), group: .contract))
        }
        if !upstreamUINodeIDs.isEmpty {
            props.append(DebugPropertyField(name: "UI Consumers", value: upstreamUINodeIDs.joined(separator: ", "), group: .hierarchy))
        }
        if !downstreamServiceIDs.isEmpty {
            props.append(DebugPropertyField(name: "Downstream", value: downstreamServiceIDs.joined(separator: ", "), group: .hierarchy))
        }
        if metrics.callCount > 0 || metrics.errorCount > 0 {
            let lat = metrics.lastLatencyMs.map { " · \($0)ms" } ?? ""
            props.append(DebugPropertyField(name: "Metrics", value: "\(metrics.callCount) calls · \(metrics.errorCount) err\(lat)", group: .runtime))
        }
        if faultMode != .none {
            props.append(DebugPropertyField(name: "Fault Active", value: faultMode.displayName, group: .runtime))
        }
        props.append(contentsOf: properties)
        return DebugNode(
            id: id,
            name: name,
            pluginID: providers.first ?? id,
            origin: origin,
            kind: implementation == .open ? .openSlot : .service,
            implementation: implementation,
            version: "1.0.0",
            enabled: true,
            depth: 1,
            parentID: "surface:workbench",
            seams: [DebugSeamDescriptor(contract: contract, operation: "invoke", publicContract: true, spiVersion: "1.0", transport: plane.rawValue)],
            capabilities: providers.map { DebugCapabilityDescriptor(name: $0, detail: "Bound backend provider") },
            properties: props
        )
    }
}

/// Host-owned read-only projection of all invisible backend services, reactive lifecycle handles, and live wire-tap traces.
public struct ADEServiceGraph: Codable, Equatable, Sendable {
    public let services: [ServiceNode]
    public let lifecycleHandles: [ServiceLifecycleHandle]
    public let recentTraces: [DebugTraceEntry]

    public init(
        services: [ServiceNode],
        lifecycleHandles: [ServiceLifecycleHandle] = [],
        recentTraces: [DebugTraceEntry] = []
    ) {
        self.services = services
        self.lifecycleHandles = lifecycleHandles
        self.recentTraces = recentTraces
    }

    public var liveCount: Int { services.filter { $0.implementation == .live }.count }
    public var mockCount: Int { services.filter { $0.implementation == .fixture }.count }
    public var stubCount: Int { services.filter { $0.implementation == .unimplemented }.count }
    public var openCount: Int { services.filter { $0.implementation == .open }.count }

    public var livePercentage: Int {
        let total = liveCount + mockCount + stubCount
        guard total > 0 else { return 100 }
        return Int((Double(liveCount) / Double(total) * 100.0).rounded())
    }

    public func services(in plane: ServicePlane) -> [ServiceNode] {
        services.filter { $0.plane == plane }
    }

    public func services(forUINodeID uiNodeID: String) -> [ServiceNode] {
        services.filter { $0.upstreamUINodeIDs.contains(uiNodeID) }
    }

    public func service(id: String) -> ServiceNode? {
        services.first { $0.id == id }
    }
}

/// Full-stack executable SPI graph combining the visible Frontend Slot Graph and invisible Backend Service Graph.
public struct ADEFullStackGraph: Codable, Equatable, Sendable {
    public static let schemaVersion = 1
    public let schema: Int
    public let frontend: ADEWorkbenchGraph
    public let backend: ADEServiceGraph

    public init(frontend: ADEWorkbenchGraph, backend: ADEServiceGraph) {
        self.schema = Self.schemaVersion
        self.frontend = frontend
        self.backend = backend
    }

    /// Evaluates full-stack architectural invariants for CI guardrails.
    public func validateFullStackInvariants() -> [String] {
        var issues = frontend.validateInvariants()
        let serviceIDs = Set(backend.services.map(\.id))
        if serviceIDs.count != backend.services.count {
            issues.append("Duplicate service IDs detected in backend service graph.")
        }
        for service in backend.services {
            for targetID in service.downstreamServiceIDs where !serviceIDs.contains(targetID) {
                issues.append("Service \(service.id) references missing downstream service \(targetID).")
            }
        }
        return issues
    }
}
