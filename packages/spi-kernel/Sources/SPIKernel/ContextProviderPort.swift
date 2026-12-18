import Foundation

/// Ranked context snippet contributed by a `context-provider@1` plugin.
public struct ContextSnippet: Codable, Equatable, Sendable {
    public let title: String
    public let content: String
    public let priority: Int
    public let sourceProvider: String

    public init(title: String, content: String, priority: Int = 50, sourceProvider: String) {
        self.title = title
        self.content = content
        self.priority = priority
        self.sourceProvider = sourceProvider
    }
}

/// Aggregated result from 0..N error-isolated `context-provider@1` contributors.
public struct ContextCollectionResult: Codable, Equatable, Sendable {
    public let items: [ContextSnippet]
    public let succeededProviders: [String]
    public let failedProviders: [String]

    public init(items: [ContextSnippet], succeededProviders: [String], failedProviders: [String]) {
        self.items = items
        self.succeededProviders = succeededProviders
        self.failedProviders = failedProviders
    }
}

/// Strictly typed fail-open collection port for `context-provider@1`.
/// Aggregates 0..N context contributors with per-provider error isolation.
public struct ContextProviderPort: Sendable {
    public static let contract = "context-provider@1"
    public static let defaultRange = "^1.0.0"

    private struct WireItem: Decodable {
        let title: String
        let content: String
        let priority: Int?
    }

    private struct CollectWirePayload: Decodable {
        let items: [WireItem]
    }

    private let container: SpiContainer
    private let injectedProviders: [SpiProviderDescriptor]?
    private let range: String

    public init(
        container: SpiContainer,
        injectedProviders: [SpiProviderDescriptor]? = nil,
        range: String = ContextProviderPort.defaultRange
    ) {
        self.container = container
        self.injectedProviders = injectedProviders
        self.range = range
    }

    public func activePlan() -> SpiSelectionPlan {
        SpiContractPlanHelper.resolve(
            contract: Self.contract, cardinality: "collection", range: range,
            requiredFeatures: [], container: container,
            injectedProviders: injectedProviders, explicitProvider: nil
        )
    }

    public func collect(
        repoRoot: String? = nil,
        harness: String? = nil,
        maxTokens: Int = 2000
    ) -> ContextCollectionResult {
        var params: [String: SpiJsonValue] = ["maxTokens": .int(Int64(max(1, maxTokens)))]
        if let repoRoot { params["repoRoot"] = .string(repoRoot) }
        if let harness { params["harness"] = .string(harness) }

        let contributors = activePlan().selected
        var collected: [ContextSnippet] = []
        var succeeded: [String] = []
        var failed: [String] = []

        for provider in contributors {
            guard let response = try? container.transport.invoke(descriptor: provider, op: "collect", params: params),
                  response.ok, let result = response.result,
                  let decoded = try? result.decode(CollectWirePayload.self) else {
                failed.append(provider.id)
                continue
            }
            succeeded.append(provider.id)
            for item in decoded.items {
                collected.append(ContextSnippet(
                    title: item.title,
                    content: item.content,
                    priority: item.priority ?? provider.effectivePriority,
                    sourceProvider: provider.id
                ))
            }
        }
        collected.sort { lhs, rhs in
            if lhs.priority != rhs.priority { return lhs.priority > rhs.priority }
            return lhs.title < rhs.title
        }
        return ContextCollectionResult(items: collected, succeededProviders: succeeded, failedProviders: failed)
    }
}
