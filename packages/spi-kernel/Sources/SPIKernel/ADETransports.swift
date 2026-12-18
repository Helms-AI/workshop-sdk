import Foundation

/// Deterministic, disconnected `SpiTransport` for static demo and fixture execution.
public struct StaticDemoSpiTransport: SpiTransport {
    public typealias Handler = @Sendable (SpiProviderDescriptor, [String: SpiJsonValue]) throws -> SpiJsonValue

    private struct RouteKey: Hashable, Sendable {
        let providerId: String
        let op: String
    }

    private let handlers: [RouteKey: Handler]
    private let defaultHandlers: [String: Handler]

    public init(
        handlers: [String: [String: Handler]] = [:],
        defaultHandlers: [String: Handler] = [:]
    ) {
        var flat: [RouteKey: Handler] = [:]
        for (providerId, ops) in handlers {
            for (op, handler) in ops {
                flat[RouteKey(providerId: providerId, op: op)] = handler
            }
        }
        self.handlers = flat
        self.defaultHandlers = defaultHandlers
    }

    private init(
        flatHandlers: [RouteKey: Handler],
        defaultHandlers: [String: Handler]
    ) {
        self.handlers = flatHandlers
        self.defaultHandlers = defaultHandlers
    }

    /// Merges multiple static demo transports into one composite transport.
    /// Later transports override matching `(providerId, op)` or default routes.
    public static func combining(_ transports: [StaticDemoSpiTransport]) -> StaticDemoSpiTransport {
        var flat: [RouteKey: Handler] = [:]
        var defaults: [String: Handler] = [:]
        for transport in transports {
            for (key, handler) in transport.handlers {
                flat[key] = handler
            }
            for (op, handler) in transport.defaultHandlers {
                defaults[op] = handler
            }
        }
        return StaticDemoSpiTransport(flatHandlers: flat, defaultHandlers: defaults)
    }

    public func invoke(
        descriptor: SpiProviderDescriptor,
        op: String,
        params: [String: SpiJsonValue]
    ) throws -> SpiWireResponse {
        let id = UUID().uuidString
        if op == "spi.ping" {
            return SpiWireResponse(
                spi: spiVersion,
                id: id,
                ok: true,
                provider: descriptor.id,
                contractVersion: descriptor.contractVersion,
                result: .object(["pong": .bool(true), "mode": .string("static-demo")])
            )
        }
        guard let handler = handlers[RouteKey(providerId: descriptor.id, op: op)] ?? defaultHandlers[op] else {
            return SpiWireResponse(
                spi: spiVersion,
                id: id,
                ok: false,
                provider: descriptor.id,
                contractVersion: descriptor.contractVersion,
                error: SpiProviderError(
                    code: "UNSUPPORTED_OP",
                    message: "Static demo transport has no handler for \(descriptor.id)::\(op)"
                )
            )
        }
        do {
            let value = try handler(descriptor, params)
            return SpiWireResponse(spi: spiVersion, id: id, ok: true, provider: descriptor.id, contractVersion: descriptor.contractVersion, result: value)
        } catch let err as SpiProviderError {
            return SpiWireResponse(spi: spiVersion, id: id, ok: false, provider: descriptor.id, contractVersion: descriptor.contractVersion, error: err)
        } catch {
            return SpiWireResponse(
                spi: spiVersion,
                id: id,
                ok: false,
                provider: descriptor.id,
                contractVersion: descriptor.contractVersion,
                error: SpiProviderError(code: "INTERNAL", message: error.localizedDescription)
            )
        }
    }
}

/// Host-gated `SpiTransport` decorator enforcing explicit authorization before any provider invocation.
/// Denied requests return a structured `DENIED` error without invoking the wrapped transport.
public struct AuthorizedSpiTransport: SpiTransport {
    public typealias Authorizer = @Sendable (SpiProviderDescriptor, String) -> Bool

    private let wrapped: any SpiTransport
    private let authorize: Authorizer

    public init(wrapping wrapped: any SpiTransport = SpiDefaultTransport(), authorize: @escaping Authorizer) {
        self.wrapped = wrapped
        self.authorize = authorize
    }

    public func invoke(
        descriptor: SpiProviderDescriptor,
        op: String,
        params: [String: SpiJsonValue]
    ) throws -> SpiWireResponse {
        guard authorize(descriptor, op) else {
            return SpiWireResponse(
                spi: spiVersion,
                id: UUID().uuidString,
                ok: false,
                provider: descriptor.id,
                contractVersion: descriptor.contractVersion,
                error: SpiProviderError(
                    code: "DENIED",
                    message: "Host denied operation \(op) for provider \(descriptor.id)"
                )
            )
        }
        return try wrapped.invoke(descriptor: descriptor, op: op, params: params)
    }
}

/// Builds a disconnected container backed by explicit handlers.
public enum ADESpiMode: Sendable {
    case staticDemo(transport: StaticDemoSpiTransport)

    public func makeContainer() -> SpiContainer {
        switch self {
        case .staticDemo(let transport):
            return SpiContainer(transport: transport)
        }
    }

    /// Registered default descriptors for the 8 Workshop Settings SPI 0.2 ports.
    public static var defaultSettingsDescriptors: [SpiProviderDescriptor] {
        ADESettingsDefaultDescriptors.all
    }
}

/// Canonical default static-demo descriptors for the 8 Workshop Settings SPI 0.2 ports.
public enum ADESettingsDefaultDescriptors {
    public static let settingsSchema = SpiProviderDescriptor(
        spiVersion: spiVersion,
        contract: SettingsSchemaPort.contract,
        contractVersion: "1.0.0",
        id: "workshop-static-settings-schema",
        enabled: true,
        priority: 100,
        features: ["listSchemas", "describeField", "validateValue"],
        transport: "static"
    )

    public static let settingsDestination = SpiProviderDescriptor(
        spiVersion: spiVersion,
        contract: SettingsDestinationPort.contract,
        contractVersion: "1.0.0",
        id: "workshop-static-settings-destination",
        enabled: true,
        priority: 100,
        features: ["listScopes", "readSnapshot", "resolveEffective", "previewPatch", "applyWrite"],
        transport: "static"
    )

    public static let gitHubSettingsSync = SpiProviderDescriptor(
        spiVersion: spiVersion,
        contract: GitHubSettingsSyncPort.contract,
        contractVersion: "1.0.0",
        id: "workshop-static-github-settings-sync",
        enabled: true,
        priority: 100,
        features: ["inspectStatus", "checkBranchProtection", "previewSyncPlan", "applySync"],
        transport: "static"
    )

    public static let accountPool = SpiProviderDescriptor(
        spiVersion: spiVersion,
        contract: AccountPoolPort.contract,
        contractVersion: "1.0.0",
        id: "workshop-static-account-pool",
        enabled: true,
        priority: 100,
        features: ["getPool", "setPool", "getContinuationPolicy", "setContinuationPolicy", "simulateFailover"],
        transport: "static"
    )

    public static let themeAppearance = SpiProviderDescriptor(
        spiVersion: spiVersion,
        contract: ThemeAppearancePort.contract,
        contractVersion: "1.0.0",
        id: "workshop-static-theme-appearance",
        enabled: true,
        priority: 100,
        features: ["getAppearance", "setAppearance", "listThemePacks", "previewTokens"],
        transport: "static"
    )

    public static let harnessInstallerPolicy = SpiProviderDescriptor(
        spiVersion: spiVersion,
        contract: HarnessInstallerPolicyPort.contract,
        contractVersion: "1.0.0",
        id: "workshop-static-harness-installer-policy",
        enabled: true,
        priority: 100,
        features: ["getPolicy", "setPolicy", "evaluateInstall", "listAllowedRules"],
        transport: "static"
    )

    public static let collaborationPolicy = SpiProviderDescriptor(
        spiVersion: spiVersion,
        contract: CollaborationPolicyPort.contract,
        contractVersion: "1.0.0",
        id: "workshop-static-collaboration-policy",
        enabled: true,
        priority: 100,
        features: [
            "getPolicy",
            "setPolicy",
            "listAllowlist",
            "upsertAllowlistEntry",
            "removeAllowlistEntry",
            "evaluateAccess"
        ],
        transport: "static"
    )

    public static let wikiProvisioner = SpiProviderDescriptor(
        spiVersion: spiVersion,
        contract: WikiProvisionerPort.contract,
        contractVersion: "1.0.0",
        id: "workshop-static-wiki-provisioner",
        enabled: true,
        priority: 100,
        features: ["inspectStatus", "planProvision", "provision", "syncPages"],
        transport: "static"
    )

    public static let all: [SpiProviderDescriptor] = [
        settingsSchema,
        settingsDestination,
        gitHubSettingsSync,
        accountPool,
        themeAppearance,
        harnessInstallerPolicy,
        collaborationPolicy,
        wikiProvisioner
    ]

    public static func descriptor(for contract: String) -> SpiProviderDescriptor? {
        all.first { $0.contract == contract }
    }
}
