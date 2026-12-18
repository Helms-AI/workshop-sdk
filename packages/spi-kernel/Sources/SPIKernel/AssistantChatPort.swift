import Foundation

/// Capabilities advertised by an `ade/assistant-chat@1` SPI provider.
public struct AssistantChatCapabilities: Codable, Equatable, Sendable {
    public let streaming: Bool
    public let cancellation: Bool
    public let prewarming: Bool
    public let toolCalls: Bool
    public let effortSelection: Bool
    public let sessionResume: Bool

    public init(
        streaming: Bool = true,
        cancellation: Bool = true,
        prewarming: Bool = false,
        toolCalls: Bool = false,
        effortSelection: Bool = false,
        sessionResume: Bool = false
    ) {
        self.streaming = streaming
        self.cancellation = cancellation
        self.prewarming = prewarming
        self.toolCalls = toolCalls
        self.effortSelection = effortSelection
        self.sessionResume = sessionResume
    }
}

/// Strictly-typed inbound chat request envelope for `ade/assistant-chat@1`.
public struct AssistantChatRequest: Codable, Equatable, Sendable {
    public let correlationID: String
    public let prompt: String
    public let modelID: String
    public let effort: String
    public let projectID: String
    public let sessionID: String?

    public init(
        correlationID: String = UUID().uuidString,
        prompt: String,
        modelID: String,
        effort: String = "medium",
        projectID: String = "default",
        sessionID: String? = nil
    ) {
        self.correlationID = correlationID
        self.prompt = prompt
        self.modelID = modelID
        self.effort = effort
        self.projectID = projectID
        self.sessionID = sessionID
    }
}

/// Typed tool invocation snapshot emitted during an assistant chat turn.
public struct AssistantChatToolEvent: Codable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let summary: String
    public let ok: Bool?

    public init(id: String, name: String, summary: String, ok: Bool? = nil) {
        self.id = id
        self.name = name
        self.summary = summary
        self.ok = ok
    }
}

/// Discriminated streaming event stream for `ade/assistant-chat@1` providers.
public enum AssistantChatEvent: Codable, Equatable, Sendable {
    case thinking(String)
    case delta(String)
    case toolStarted(AssistantChatToolEvent)
    case toolCompleted(AssistantChatToolEvent)
    case usage(inputTokens: Int, outputTokens: Int)
    case completed(finalText: String)
    case cancelled
    case failed(message: String)
}

/// Lightweight, constant-size display verification snapshot (O(1) IPC, zero full-text serialization).
public struct AssistantChatDisplaySnapshot: Codable, Equatable, Sendable {
    public let runID: String
    public let textLength: Int
    public let checksum: UInt64
    public let deltaCount: Int
    public let toolCount: Int
    public let finished: Bool

    public init(
        runID: String,
        textLength: Int,
        checksum: UInt64,
        deltaCount: Int,
        toolCount: Int,
        finished: Bool
    ) {
        self.runID = runID
        self.textLength = textLength
        self.checksum = checksum
        self.deltaCount = deltaCount
        self.toolCount = toolCount
        self.finished = finished
    }
}

/// Streaming display event validated by `ade/assistant-display@1` providers.
public enum AssistantDisplayEvent: Codable, Equatable, Sendable {
    case runStarted(runID: String)
    case textDelta(runID: String, delta: String)
    case toolEvent(runID: String, name: String)
    case runFinished(runID: String)
}

/// Pluggable Harness SPI provider contract for Assistant Chat (`ade/assistant-chat@1`).
/// Any backend (ACP subprocesses, direct APIs, local models, or static fixtures) implements
/// this protocol and hot-swaps via `AssistantChatPort` without modifying UI surfaces.
public protocol AssistantChatProvider: Sendable {
    var descriptor: SpiProviderDescriptor { get }
    var capabilities: AssistantChatCapabilities { get }

    func warm(modelID: String, effort: String) async
    func send(_ request: AssistantChatRequest) -> AsyncThrowingStream<AssistantChatEvent, Error>
    func cancel(correlationID: String) async
    func close() async
}

public extension AssistantChatProvider {
    func warm(modelID: String, effort: String) async {}
    func cancel(correlationID: String) async {}
    func close() async {}
}

/// Pluggable Harness SPI provider contract for Assistant display/AG-UI validation (`ade/assistant-display@1`).
public protocol AssistantDisplayValidatorProvider: Sendable {
    var descriptor: SpiProviderDescriptor { get }
    func reset(runID: String) async
    func ingest(_ events: [AssistantDisplayEvent]) async throws -> AssistantChatDisplaySnapshot
}

/// Priority-ordered, hot-swappable Harness SPI port for Assistant Chat (`ade/assistant-chat@1`)
/// and Assistant Display validation (`ade/assistant-display@1`).
public struct AssistantChatPort: Sendable {
    public static let contract = "ade/assistant-chat@1"
    public static let displayContract = "ade/assistant-display@1"
    public static let defaultRange = "^1.0.0"

    /// Creates a `SpiProviderDescriptor` for an in-process or static `ade/assistant-chat@1` / `ade/assistant-display@1` provider.
    public static func makeDescriptor(
        id: String,
        contract: String = AssistantChatPort.contract,
        contractVersion: String = "1.0.0",
        enabled: Bool = true,
        priority: Int = 100,
        features: [String] = [],
        transport: String = "in-process"
    ) -> SpiProviderDescriptor {
        SpiProviderDescriptor(
            spiVersion: spiVersion,
            contract: contract,
            contractVersion: contractVersion,
            id: id,
            enabled: enabled,
            priority: priority,
            features: features,
            transport: transport,
            staticPayload: nil,
            state: nil,
            exec: nil,
            transports: nil,
            opRouting: nil,
            health: nil
        )
    }

    private let container: SpiContainer
    private let range: String
    private let chatProviders: [any AssistantChatProvider]
    private let displayProviders: [any AssistantDisplayValidatorProvider]

    public init(
        container: SpiContainer,
        range: String = AssistantChatPort.defaultRange,
        chatProviders: [any AssistantChatProvider] = [],
        displayProviders: [any AssistantDisplayValidatorProvider] = []
    ) {
        self.container = container
        self.range = range
        self.chatProviders = chatProviders
        self.displayProviders = displayProviders
    }

    /// Returns a copy of this port with additional or replaced in-process chat/display providers.
    public func registering(
        chatProviders: [any AssistantChatProvider]? = nil,
        displayProviders: [any AssistantDisplayValidatorProvider]? = nil
    ) -> AssistantChatPort {
        AssistantChatPort(
            container: container,
            range: range,
            chatProviders: chatProviders ?? self.chatProviders,
            displayProviders: displayProviders ?? self.displayProviders
        )
    }

    public func activePlan() -> SpiSelectionPlan {
        plan(Self.contract, local: chatProviders.map(\.descriptor))
    }

    public func displayPlan() -> SpiSelectionPlan {
        plan(Self.displayContract, local: displayProviders.map(\.descriptor))
    }

    public func resolveChatProvider(
        explicitProviderID: String? = nil,
        requiredFeatures: [String] = []
    ) -> (any AssistantChatProvider)? {
        let selection = plan(
            Self.contract, local: chatProviders.map(\.descriptor),
            requested: explicitProviderID, requiredFeatures: requiredFeatures
        )
        return chatProviders.first { $0.descriptor == selection.selected.first }
    }

    public func resolveDisplayValidator(
        explicitProviderID: String? = nil,
        requiredFeatures: [String] = []
    ) -> (any AssistantDisplayValidatorProvider)? {
        let selection = plan(
            Self.displayContract, local: displayProviders.map(\.descriptor),
            requested: explicitProviderID, requiredFeatures: requiredFeatures
        )
        return displayProviders.first { $0.descriptor == selection.selected.first }
    }

    private func plan(
        _ contract: String, local: [SpiProviderDescriptor],
        requested: String? = nil, requiredFeatures: [String] = []
    ) -> SpiSelectionPlan {
        let declared = container.resolve(
            contract: contract, cardinality: "single", contractRange: range,
            requiredFeatures: requiredFeatures
        )
        guard !local.isEmpty else { return declared }
        return SpiContractPlanHelper.resolve(
            contract: contract, cardinality: "single", range: range,
            requiredFeatures: requiredFeatures, container: container,
            injectedProviders: local, explicitProvider: requested ?? declared.selected.first?.id
        )
    }
}
