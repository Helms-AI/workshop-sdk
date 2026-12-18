import Foundation

/// Lifecycle status of a detached, restart-surviving assistant turn.
public enum DetachedTurnStatus: String, Codable, Sendable, Equatable, Hashable {
    case running
    case completed
    case cancelled
    case interrupted
    case failed
}

/// Metadata persisted for a detached turn so a restarted UI can discover and re-attach to it.
public struct DetachedTurnDescriptor: Codable, Sendable, Equatable, Hashable, Identifiable {
    public let turnID: String
    public let projectID: String
    public let workerPID: Int32
    public let journalPath: String
    public let startedAt: Date
    public let status: DetachedTurnStatus

    public var id: String { turnID }

    public init(
        turnID: String,
        projectID: String,
        workerPID: Int32,
        journalPath: String,
        startedAt: Date = Date(),
        status: DetachedTurnStatus = .running
    ) {
        self.turnID = turnID
        self.projectID = projectID
        self.workerPID = workerPID
        self.journalPath = journalPath
        self.startedAt = startedAt
        self.status = status
    }
}

/// Kind of sequenced event appended to a detached turn's durable NDJSON journal.
public enum DetachedTurnEventKind: String, Codable, Sendable, Equatable, Hashable {
    case textDelta
    case thoughtDelta
    case toolCall
    case plan
    case usage
    case sessionStatus
    case completed
    case cancelled
    case failed
}

/// Sequenced EIP envelope written by the detached worker and replayed/tailed by the UI after restart.
public struct DetachedTurnEvent: Codable, Sendable, Equatable, Hashable, Identifiable {
    public let turnID: String
    public let seq: Int64
    public let kind: DetachedTurnEventKind
    public let payload: String
    public let timestamp: Date

    public var id: String { "\(turnID)#\(seq)" }

    public init(
        turnID: String,
        seq: Int64,
        kind: DetachedTurnEventKind,
        payload: String,
        timestamp: Date = Date()
    ) {
        self.turnID = turnID
        self.seq = seq
        self.kind = kind
        self.payload = payload
        self.timestamp = timestamp
    }
}

/// Pluggable Harness SPI provider contract for `ade/detached-turn-runner@1`.
/// Enables restart-surviving turn execution, journal catch-up (`afterSeq`), liveness checks, and cancellation.
public protocol DetachedTurnRunnerProvider: Sendable {
    var providerID: String { get }
    var priority: Int { get }
    func isWorkerAlive(pid: Int32) -> Bool
    func appendEvent(_ event: DetachedTurnEvent, to journalPath: String) async throws
    func readEvents(from journalPath: String, afterSeq: Int64) async -> [DetachedTurnEvent]
    func tailEvents(
        turnID: String,
        journalPath: String,
        workerPID: Int32,
        afterSeq: Int64
    ) -> AsyncStream<DetachedTurnEvent>
    func requestCancel(pid: Int32) async -> Bool
}

/// Priority-ordered, hot-swappable Harness SPI consumer port for `ade/detached-turn-runner@1`.
public actor DetachedTurnRunnerPort {
    public static let contract = "ade/detached-turn-runner@1"

    private var providers: [any DetachedTurnRunnerProvider] = []

    public init(providers: [any DetachedTurnRunnerProvider] = []) {
        self.providers = providers.sorted { $0.priority > $1.priority }
    }

    public func register(_ provider: any DetachedTurnRunnerProvider) {
        providers.removeAll { $0.providerID == provider.providerID }
        providers.append(provider)
        providers.sort { $0.priority > $1.priority }
    }

    public var activeProvider: (any DetachedTurnRunnerProvider)? {
        providers.first
    }

    public func isWorkerAlive(pid: Int32) -> Bool {
        providers.first?.isWorkerAlive(pid: pid) ?? false
    }

    public func appendEvent(_ event: DetachedTurnEvent, to journalPath: String) async throws {
        guard let provider = providers.first else {
            throw SpiProviderError(code: "UNAVAILABLE", message: "No detached turn provider is bound.")
        }
        try await provider.appendEvent(event, to: journalPath)
    }

    public func readEvents(from journalPath: String, afterSeq: Int64) async -> [DetachedTurnEvent] {
        await providers.first?.readEvents(from: journalPath, afterSeq: afterSeq) ?? []
    }

    public func tailEvents(
        turnID: String,
        journalPath: String,
        workerPID: Int32,
        afterSeq: Int64
    ) -> AsyncStream<DetachedTurnEvent> {
        guard let provider = providers.first else {
            return AsyncStream { $0.finish() }
        }
        return provider.tailEvents(turnID: turnID, journalPath: journalPath, workerPID: workerPID, afterSeq: afterSeq)
    }

    public func requestCancel(pid: Int32) async -> Bool {
        await providers.first?.requestCancel(pid: pid) ?? false
    }
}
