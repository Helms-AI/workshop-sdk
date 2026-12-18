import Foundation

/// A single UI contribution returned by a `ade/shell-slot@1` SPI provider for an open shell slot.
public struct ShellSlotContribution: Codable, Equatable, Sendable {
    public let slotID: String
    public let title: String
    public let role: String
    public let summary: String
    public let sourceProvider: String

    public init(
        slotID: String,
        title: String,
        role: String,
        summary: String,
        sourceProvider: String
    ) {
        self.slotID = slotID
        self.title = title
        self.role = role
        self.summary = summary
        self.sourceProvider = sourceProvider
    }
}

/// Aggregated result from 0..N error-isolated `ade/shell-slot@1` providers.
public struct ShellSlotCollectionResult: Codable, Equatable, Sendable {
    public let contributions: [ShellSlotContribution]
    public let succeededProviders: [String]
    public let failedProviders: [String]

    public init(
        contributions: [ShellSlotContribution],
        succeededProviders: [String],
        failedProviders: [String]
    ) {
        self.contributions = contributions
        self.succeededProviders = succeededProviders
        self.failedProviders = failedProviders
    }
}

private enum SlotPortPlanResolver {
    static func resolve(
        contract: String,
        range: String,
        container: SpiContainer,
        injectedProviders: [SpiProviderDescriptor]?
    ) -> SpiSelectionPlan {
        SpiContractPlanHelper.resolve(
            contract: contract, cardinality: "collection", range: range,
            requiredFeatures: [], container: container,
            injectedProviders: injectedProviders, explicitProvider: nil
        )
    }
}

/// Strictly typed fail-open collection port for `ade/shell-slot@1`.
/// Resolves 0..N external, internal, or system SPI providers contributing to open shell slots.
public struct ShellSlotPort: Sendable {
    public static let contract = "ade/shell-slot@1"
    public static let defaultRange = "^1.0.0"

    private struct WireContribution: Decodable {
        let slotID: String
        let title: String
        let role: String
        let summary: String?
    }

    private struct WirePayload: Decodable {
        let contributions: [WireContribution]
    }

    private let container: SpiContainer
    private let injectedProviders: [SpiProviderDescriptor]?
    private let range: String

    public init(
        container: SpiContainer,
        injectedProviders: [SpiProviderDescriptor]? = nil,
        range: String = ShellSlotPort.defaultRange
    ) {
        self.container = container
        self.injectedProviders = injectedProviders
        self.range = range
    }

    public func activePlan() -> SpiSelectionPlan {
        SlotPortPlanResolver.resolve(
            contract: Self.contract,
            range: range,
            container: container,
            injectedProviders: injectedProviders
        )
    }

    public func collect(slotID: String? = nil) -> ShellSlotCollectionResult {
        var params: [String: SpiJsonValue] = [:]
        if let slotID { params["slotID"] = .string(slotID) }

        let providers = activePlan().selected
        var items: [ShellSlotContribution] = []
        var succeeded: [String] = []
        var failed: [String] = []

        for provider in providers {
            guard let response = try? container.transport.invoke(
                    descriptor: provider,
                    op: "list_contributions",
                    params: params
                  ),
                  response.ok, let result = response.result,
                  let wire = try? result.decode(WirePayload.self) else {
                failed.append(provider.id)
                continue
            }
            for item in wire.contributions {
                if let slotID, item.slotID != slotID { continue }
                items.append(ShellSlotContribution(
                    slotID: item.slotID,
                    title: item.title,
                    role: item.role,
                    summary: item.summary ?? "",
                    sourceProvider: provider.id
                ))
            }
            succeeded.append(provider.id)
        }
        return ShellSlotCollectionResult(contributions: items, succeededProviders: succeeded, failedProviders: failed)
    }
}

/// Extension descriptor returned by a `ade/debug-inspector@1` SPI provider extending the topmost Debug layer.
public struct DebugExtensionDescriptor: Codable, Equatable, Sendable {
    public let extensionID: String
    public let title: String
    public let surface: String
    public let summary: String
    public let sourceProvider: String

    public init(
        extensionID: String,
        title: String,
        surface: String,
        summary: String,
        sourceProvider: String
    ) {
        self.extensionID = extensionID
        self.title = title
        self.surface = surface
        self.summary = summary
        self.sourceProvider = sourceProvider
    }
}

/// Aggregated result from 0..N error-isolated `ade/debug-inspector@1` providers.
public struct DebugExtensionCollectionResult: Codable, Equatable, Sendable {
    public let extensions: [DebugExtensionDescriptor]
    public let succeededProviders: [String]
    public let failedProviders: [String]

    public init(
        extensions: [DebugExtensionDescriptor],
        succeededProviders: [String],
        failedProviders: [String]
    ) {
        self.extensions = extensions
        self.succeededProviders = succeededProviders
        self.failedProviders = failedProviders
    }
}

/// Strictly typed fail-open collection port for `ade/debug-inspector@1`.
/// Allows internal and external plugins to extend the dedicated topmost Debug overlay layer.
public struct DebugInspectorPort: Sendable {
    public static let contract = "ade/debug-inspector@1"
    public static let defaultRange = "^1.0.0"

    private struct WireExtension: Decodable {
        let extensionID: String
        let title: String
        let surface: String
        let summary: String?
    }

    private struct WirePayload: Decodable {
        let extensions: [WireExtension]
    }

    private let container: SpiContainer
    private let injectedProviders: [SpiProviderDescriptor]?
    private let range: String

    public init(
        container: SpiContainer,
        injectedProviders: [SpiProviderDescriptor]? = nil,
        range: String = DebugInspectorPort.defaultRange
    ) {
        self.container = container
        self.injectedProviders = injectedProviders
        self.range = range
    }

    public func activePlan() -> SpiSelectionPlan {
        SlotPortPlanResolver.resolve(
            contract: Self.contract,
            range: range,
            container: container,
            injectedProviders: injectedProviders
        )
    }

    public func collect(surface: String? = nil) -> DebugExtensionCollectionResult {
        var params: [String: SpiJsonValue] = [:]
        if let surface { params["surface"] = .string(surface) }

        let providers = activePlan().selected
        var items: [DebugExtensionDescriptor] = []
        var succeeded: [String] = []
        var failed: [String] = []

        for provider in providers {
            guard let response = try? container.transport.invoke(
                    descriptor: provider,
                    op: "list_extensions",
                    params: params
                  ),
                  response.ok, let result = response.result,
                  let wire = try? result.decode(WirePayload.self) else {
                failed.append(provider.id)
                continue
            }
            for item in wire.extensions {
                if let surface, item.surface != surface { continue }
                items.append(DebugExtensionDescriptor(
                    extensionID: item.extensionID,
                    title: item.title,
                    surface: item.surface,
                    summary: item.summary ?? "",
                    sourceProvider: provider.id
                ))
            }
            succeeded.append(provider.id)
        }
        return DebugExtensionCollectionResult(extensions: items, succeededProviders: succeeded, failedProviders: failed)
    }
}
