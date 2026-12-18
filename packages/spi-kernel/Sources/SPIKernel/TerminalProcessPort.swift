import Foundation

// MARK: - Normative Models (@helms-ai/terminal-process@1)

public enum TerminalProcessOrigin: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case shell
    case harness
    case build
    case test
    case plugin
}

public enum TerminalProcessChannel: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case stdout
    case stderr
    case ptyCombined
    case control
}

public enum TerminalProcessLifecycle: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case starting
    case running
    case exited
    case terminated
    case failed
}

public struct TerminalRunSpawnRequest: Codable, Equatable, Hashable, Sendable {
    public let projectID: String
    public let paneID: String
    public let worktreePath: String?
    public let origin: TerminalProcessOrigin
    public let revision: String?
    public let command: String
    public let args: [String]?
    public let workingDirectory: String
    public let cols: Int?
    public let rows: Int?
    public let environment: [String: String]?

    public init(
        projectID: String,
        paneID: String,
        worktreePath: String? = nil,
        origin: TerminalProcessOrigin = .shell,
        revision: String? = nil,
        command: String,
        args: [String]? = nil,
        workingDirectory: String,
        cols: Int? = nil,
        rows: Int? = nil,
        environment: [String: String]? = nil
    ) {
        self.projectID = projectID
        self.paneID = paneID
        self.worktreePath = worktreePath
        self.origin = origin
        self.revision = revision
        self.command = command
        self.args = args
        self.workingDirectory = workingDirectory
        self.cols = cols
        self.rows = rows
        self.environment = environment
    }
}

public struct TerminalRunDescriptor: Identifiable, Codable, Equatable, Hashable, Sendable {
    public var id: String { runID }
    public let runID: String
    public let projectID: String
    public let paneID: String
    public let worktreePath: String?
    public let origin: TerminalProcessOrigin
    public let revision: String?
    public let command: String
    public let workingDirectory: String
    public let lifecycle: TerminalProcessLifecycle
    public let pid: Int?
    public let exitCode: Int?
    public let startedAt: String

    public init(
        runID: String,
        projectID: String,
        paneID: String,
        worktreePath: String? = nil,
        origin: TerminalProcessOrigin,
        revision: String? = nil,
        command: String,
        workingDirectory: String,
        lifecycle: TerminalProcessLifecycle,
        pid: Int? = nil,
        exitCode: Int? = nil,
        startedAt: String
    ) {
        self.runID = runID
        self.projectID = projectID
        self.paneID = paneID
        self.worktreePath = worktreePath
        self.origin = origin
        self.revision = revision
        self.command = command
        self.workingDirectory = workingDirectory
        self.lifecycle = lifecycle
        self.pid = pid
        self.exitCode = exitCode
        self.startedAt = startedAt
    }
}

public struct TerminalByteFrame: Identifiable, Codable, Equatable, Hashable, Sendable {
    public var id: String { "\(runID)#\(seq)" }
    public let runID: String
    public let seq: Int
    public let channel: TerminalProcessChannel
    public let dataBase64: String
    public let timestamp: String

    public init(
        runID: String,
        seq: Int,
        channel: TerminalProcessChannel,
        dataBase64: String,
        timestamp: String
    ) {
        self.runID = runID
        self.seq = seq
        self.channel = channel
        self.dataBase64 = dataBase64
        self.timestamp = timestamp
    }

    public var decodedData: Data? {
        Data(base64Encoded: dataBase64)
    }
}

public enum TerminalStreamCaptureSource: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case fixture
    case osPTY
    case pipe
    case remote
}

public struct TerminalReplayRequest: Codable, Equatable, Hashable, Sendable {
    public let runID: String
    public let afterSeq: Int
    public let maxFrames: Int?
    public let maxBytes: Int?
    public let channels: [TerminalProcessChannel]?

    public init(
        runID: String,
        afterSeq: Int = 0,
        maxFrames: Int? = nil,
        maxBytes: Int? = nil,
        channels: [TerminalProcessChannel]? = nil
    ) {
        self.runID = runID
        self.afterSeq = max(0, afterSeq)
        self.maxFrames = maxFrames.map { max(0, $0) }
        self.maxBytes = maxBytes.map { max(0, $0) }
        self.channels = channels
    }

    private enum CodingKeys: String, CodingKey {
        case runID
        case afterSeq
        case maxFrames
        case maxBytes
        case channels
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let runID = try container.decode(String.self, forKey: .runID)
        let afterSeq = try container.decodeIfPresent(Int.self, forKey: .afterSeq) ?? 0
        let maxFrames = try container.decodeIfPresent(Int.self, forKey: .maxFrames)
        let maxBytes = try container.decodeIfPresent(Int.self, forKey: .maxBytes)
        let channels = try container.decodeIfPresent([TerminalProcessChannel].self, forKey: .channels)
        self.init(
            runID: runID,
            afterSeq: afterSeq,
            maxFrames: maxFrames,
            maxBytes: maxBytes,
            channels: channels
        )
    }
}

public struct TerminalReplayBatch: Codable, Equatable, Hashable, Sendable {
    public let run: TerminalRunDescriptor
    public let frames: [TerminalByteFrame]
    public let latestSeq: Int
    public let earliestAvailableSeq: Int?
    public let truncated: Bool?
    public let hasMore: Bool?
    public let captureSource: TerminalStreamCaptureSource?

    public init(
        run: TerminalRunDescriptor,
        frames: [TerminalByteFrame],
        latestSeq: Int,
        earliestAvailableSeq: Int? = nil,
        truncated: Bool? = nil,
        hasMore: Bool? = nil,
        captureSource: TerminalStreamCaptureSource? = nil
    ) {
        self.run = run
        self.frames = frames
        self.latestSeq = latestSeq
        self.earliestAvailableSeq = earliestAvailableSeq
        self.truncated = truncated
        self.hasMore = hasMore
        self.captureSource = captureSource
    }
}

public struct TerminalOrderedByteChunk: Identifiable, Codable, Equatable, Hashable, Sendable {
    public var id: String { "\(runID)#\(seq)" }
    public let runID: String
    public let seq: Int
    public let channel: TerminalProcessChannel
    public let bytes: Data
    public let timestamp: String

    public init(
        runID: String,
        seq: Int,
        channel: TerminalProcessChannel,
        bytes: Data,
        timestamp: String
    ) {
        self.runID = runID
        self.seq = seq
        self.channel = channel
        self.bytes = bytes
        self.timestamp = timestamp
    }
}

public struct TerminalStreamGap: Codable, Equatable, Hashable, Sendable {
    public let runID: String
    public let expectedSeq: Int
    public let observedSeq: Int

    public var missingCount: Int {
        max(0, observedSeq - expectedSeq)
    }

    public init(runID: String, expectedSeq: Int, observedSeq: Int) {
        self.runID = runID
        self.expectedSeq = expectedSeq
        self.observedSeq = observedSeq
    }
}

public enum TerminalFrameAnomaly: Codable, Equatable, Hashable, Sendable {
    case duplicateSeq(runID: String, seq: Int)
    case crossRunMismatch(expectedRunID: String, actualRunID: String, seq: Int)
    case invalidSequence(runID: String, seq: Int)
    case invalidBase64(runID: String, seq: Int)
    case reorderBufferOverflow(runID: String, seq: Int, maxBufferedFrames: Int)
}

public struct TerminalReplayIngestionResult: Codable, Equatable, Hashable, Sendable {
    public let releasedChunks: [TerminalOrderedByteChunk]
    public let gaps: [TerminalStreamGap]
    public let anomalies: [TerminalFrameAnomaly]
    public let lastDeliveredSeq: Int
    public let bufferedCount: Int

    public init(
        releasedChunks: [TerminalOrderedByteChunk],
        gaps: [TerminalStreamGap] = [],
        anomalies: [TerminalFrameAnomaly] = [],
        lastDeliveredSeq: Int,
        bufferedCount: Int
    ) {
        self.releasedChunks = releasedChunks
        self.gaps = gaps
        self.anomalies = anomalies
        self.lastDeliveredSeq = lastDeliveredSeq
        self.bufferedCount = bufferedCount
    }

    /// Concatenated raw bytes across all released chunks in strict sequence order.
    public var concatenatedBytes: Data {
        var combined = Data()
        for chunk in releasedChunks {
            combined.append(chunk.bytes)
        }
        return combined
    }
}

/// Pure, `Sendable` byte-stream state machine for a single terminal run.
///
/// Enforces monotonic sequence release, duplicate dropping, cross-run rejection,
/// bounded out-of-order buffering, and explicit sequence-gap detection without
/// performing lossy per-chunk UTF-8 decoding.
public struct TerminalByteStreamAssembler: Equatable, Sendable {
    public static let defaultMaxPendingFrames: Int = 512

    public let runID: String
    public let maxPendingFrames: Int
    public private(set) var lastDeliveredSeq: Int
    public private(set) var totalBytesReleased: Int
    private var pendingBySeq: [Int: TerminalOrderedByteChunk]

    public init(
        runID: String,
        initialSeq: Int = 0,
        maxPendingFrames: Int = TerminalByteStreamAssembler.defaultMaxPendingFrames
    ) {
        self.runID = runID
        self.lastDeliveredSeq = max(0, initialSeq)
        self.maxPendingFrames = max(1, maxPendingFrames)
        self.totalBytesReleased = 0
        self.pendingBySeq = [:]
    }

    public var expectedNextSeq: Int {
        lastDeliveredSeq + 1
    }

    public var pendingCount: Int {
        pendingBySeq.count
    }

    public var pendingSequenceNumbers: [Int] {
        pendingBySeq.keys.sorted()
    }

    public var currentGap: TerminalStreamGap? {
        guard let minPending = pendingBySeq.keys.min(), minPending > expectedNextSeq else {
            return nil
        }
        return TerminalStreamGap(runID: runID, expectedSeq: expectedNextSeq, observedSeq: minPending)
    }

    public var detectedGaps: [TerminalStreamGap] {
        let sortedKeys = pendingBySeq.keys.sorted()
        guard !sortedKeys.isEmpty else {
            return []
        }
        var gaps: [TerminalStreamGap] = []
        var cursor = expectedNextSeq
        for seq in sortedKeys {
            if seq > cursor {
                gaps.append(TerminalStreamGap(runID: runID, expectedSeq: cursor, observedSeq: seq))
            }
            cursor = seq + 1
        }
        return gaps
    }

    public mutating func ingest(_ frame: TerminalByteFrame) -> TerminalReplayIngestionResult {
        ingest([frame])
    }

    public mutating func ingest(_ frames: [TerminalByteFrame]) -> TerminalReplayIngestionResult {
        var released: [TerminalOrderedByteChunk] = []
        var anomalies: [TerminalFrameAnomaly] = []

        for frame in frames {
            if frame.runID != runID {
                anomalies.append(
                    .crossRunMismatch(expectedRunID: runID, actualRunID: frame.runID, seq: frame.seq)
                )
                continue
            }

            if frame.seq <= 0 {
                anomalies.append(.invalidSequence(runID: frame.runID, seq: frame.seq))
                continue
            }

            if frame.seq <= lastDeliveredSeq || pendingBySeq[frame.seq] != nil {
                anomalies.append(.duplicateSeq(runID: frame.runID, seq: frame.seq))
                continue
            }

            guard let decodedBytes = frame.decodedData else {
                anomalies.append(.invalidBase64(runID: frame.runID, seq: frame.seq))
                continue
            }

            let chunk = TerminalOrderedByteChunk(
                runID: frame.runID,
                seq: frame.seq,
                channel: frame.channel,
                bytes: decodedBytes,
                timestamp: frame.timestamp
            )

            if frame.seq == expectedNextSeq {
                released.append(chunk)
                lastDeliveredSeq = chunk.seq
                totalBytesReleased += chunk.bytes.count
                drainContiguousPending(into: &released)
            } else {
                if pendingBySeq.count >= maxPendingFrames {
                    anomalies.append(
                        .reorderBufferOverflow(
                            runID: frame.runID,
                            seq: frame.seq,
                            maxBufferedFrames: maxPendingFrames
                        )
                    )
                    continue
                }
                pendingBySeq[frame.seq] = chunk
            }
        }

        return TerminalReplayIngestionResult(
            releasedChunks: released,
            gaps: detectedGaps,
            anomalies: anomalies,
            lastDeliveredSeq: lastDeliveredSeq,
            bufferedCount: pendingBySeq.count
        )
    }

    public mutating func ingest(_ batch: TerminalReplayBatch) -> TerminalReplayIngestionResult {
        if batch.run.runID != runID {
            let anomalies: [TerminalFrameAnomaly]
            if batch.frames.isEmpty {
                anomalies = [
                    .crossRunMismatch(expectedRunID: runID, actualRunID: batch.run.runID, seq: batch.latestSeq)
                ]
            } else {
                anomalies = batch.frames.map { frame in
                    .crossRunMismatch(expectedRunID: runID, actualRunID: batch.run.runID, seq: frame.seq)
                }
            }
            return TerminalReplayIngestionResult(
                releasedChunks: [],
                gaps: detectedGaps,
                anomalies: anomalies,
                lastDeliveredSeq: lastDeliveredSeq,
                bufferedCount: pendingBySeq.count
            )
        }

        let base = ingest(batch.frames)
        var gaps = base.gaps

        if let earliest = batch.earliestAvailableSeq,
           earliest > expectedNextSeq,
           !gaps.contains(where: { $0.expectedSeq <= expectedNextSeq && $0.observedSeq >= earliest }) {
            gaps.insert(
                TerminalStreamGap(runID: runID, expectedSeq: expectedNextSeq, observedSeq: earliest),
                at: 0
            )
        }

        return TerminalReplayIngestionResult(
            releasedChunks: base.releasedChunks,
            gaps: gaps,
            anomalies: base.anomalies,
            lastDeliveredSeq: base.lastDeliveredSeq,
            bufferedCount: base.bufferedCount
        )
    }

    /// Explicitly advances past the earliest unrecovered gap (for example after ring-buffer eviction)
    /// and drains all newly contiguous buffered chunks.
    public mutating func skipCurrentGapAndDrain() -> TerminalReplayIngestionResult {
        guard let gap = currentGap else {
            return TerminalReplayIngestionResult(
                releasedChunks: [],
                gaps: [],
                anomalies: [],
                lastDeliveredSeq: lastDeliveredSeq,
                bufferedCount: pendingBySeq.count
            )
        }

        var released: [TerminalOrderedByteChunk] = []
        lastDeliveredSeq = gap.observedSeq - 1
        drainContiguousPending(into: &released)

        var allGaps: [TerminalStreamGap] = [gap]
        allGaps.append(contentsOf: detectedGaps)

        return TerminalReplayIngestionResult(
            releasedChunks: released,
            gaps: allGaps,
            anomalies: [],
            lastDeliveredSeq: lastDeliveredSeq,
            bufferedCount: pendingBySeq.count
        )
    }

    public mutating func reset(toSeq seq: Int = 0) {
        lastDeliveredSeq = max(0, seq)
        totalBytesReleased = 0
        pendingBySeq.removeAll(keepingCapacity: false)
    }

    private mutating func drainContiguousPending(into released: inout [TerminalOrderedByteChunk]) {
        while let nextChunk = pendingBySeq.removeValue(forKey: expectedNextSeq) {
            released.append(nextChunk)
            lastDeliveredSeq = nextChunk.seq
            totalBytesReleased += nextChunk.bytes.count
        }
    }
}

public struct TerminalResizeRequest: Codable, Equatable, Hashable, Sendable {
    public let runID: String
    public let cols: Int
    public let rows: Int

    public init(runID: String, cols: Int, rows: Int) {
        self.runID = runID
        self.cols = cols
        self.rows = rows
    }
}

public struct TerminalResizeResult: Codable, Equatable, Hashable, Sendable {
    public let ok: Bool
    public let runID: String
    public let cols: Int
    public let rows: Int

    public init(ok: Bool, runID: String, cols: Int, rows: Int) {
        self.ok = ok
        self.runID = runID
        self.cols = cols
        self.rows = rows
    }
}

public struct TerminalInputRequest: Codable, Equatable, Hashable, Sendable {
    public let runID: String
    public let dataBase64: String
    public let authorizationToken: String?

    public init(runID: String, dataBase64: String, authorizationToken: String? = nil) {
        self.runID = runID
        self.dataBase64 = dataBase64
        self.authorizationToken = authorizationToken
    }
}

public struct TerminalInputResult: Codable, Equatable, Hashable, Sendable {
    public let accepted: Bool
    public let bytesWritten: Int

    public init(accepted: Bool, bytesWritten: Int) {
        self.accepted = accepted
        self.bytesWritten = bytesWritten
    }
}

public struct TerminalTerminateResult: Codable, Equatable, Hashable, Sendable {
    public let runID: String
    public let alreadyFinished: Bool
    public let lifecycle: TerminalProcessLifecycle
    public let exitCode: Int?

    public init(
        runID: String,
        alreadyFinished: Bool,
        lifecycle: TerminalProcessLifecycle,
        exitCode: Int? = nil
    ) {
        self.runID = runID
        self.alreadyFinished = alreadyFinished
        self.lifecycle = lifecycle
        self.exitCode = exitCode
    }
}

// MARK: - Fail-Closed Singleton Port (@helms-ai/terminal-process@1)

/// Fail-closed singleton port over `@helms-ai/terminal-process@1`.
public struct TerminalProcessPort: Sendable {
    public static let contract = "@helms-ai/terminal-process@1"
    public static let defaultRange = "^1.0.0"

    private struct RunsWire: Decodable {
        let runs: [TerminalRunDescriptor]
    }

    private let container: SpiContainer
    private let injectedProviders: [SpiProviderDescriptor]?
    private let explicitProvider: String?
    private let range: String

    public init(
        container: SpiContainer,
        injectedProviders: [SpiProviderDescriptor]? = nil,
        explicitProvider: String? = nil,
        range: String = TerminalProcessPort.defaultRange
    ) {
        self.container = container
        self.injectedProviders = injectedProviders
        self.explicitProvider = explicitProvider
        self.range = range
    }

    public func activePlan(requiredFeatures: [String] = []) -> SpiSelectionPlan {
        // An optional operation belongs to the same supervisor as spawn. Filtering candidates
        // before choosing the owner could route a run's input to a different process provider.
        let plan = SpiContractPlanHelper.resolve(
            contract: Self.contract,
            cardinality: "singleton",
            range: range,
            requiredFeatures: [],
            container: container,
            injectedProviders: injectedProviders,
            explicitProvider: explicitProvider
        )
        guard let provider = plan.selected.first,
              !requiredFeatures.allSatisfy(provider.effectiveFeatures.contains) else { return plan }
        return SpiSelectionPlan(
            contract: plan.contract, cardinality: plan.cardinality,
            tier: plan.tier, directive: plan.directive, selected: []
        )
    }

    /// Resolve once at the admission boundary. Existing runs retain this supervisor even if a
    /// workspace preference changes while output is being replayed.
    public func pinned(to providerID: String) -> TerminalProcessPort? {
        guard let descriptor = activePlan(requiredFeatures: ["spawn", "replay", "terminate"]).selected.first,
              descriptor.id == providerID else { return nil }
        return TerminalProcessPort(
            container: container, injectedProviders: [descriptor], explicitProvider: descriptor.id, range: range
        )
    }

    public func spawn(_ request: TerminalRunSpawnRequest) throws -> TerminalRunDescriptor {
        let plan = activePlan(requiredFeatures: ["spawn"])
        let params = try SpiContractPlanHelper.encodeParams(request)
        guard let result: TerminalRunDescriptor = try SpiContractPlanHelper.invokeSingleton(
            plan: plan,
            container: container,
            op: "spawn",
            params: params
        ) else {
            throw SpiProviderError(code: "UNBOUND", message: "No @helms-ai/terminal-process@1 provider is bound.")
        }
        return result
    }

    public func listRuns(projectID: String? = nil) throws -> [TerminalRunDescriptor] {
        let plan = activePlan(requiredFeatures: ["listRuns"])
        var params: [String: SpiJsonValue] = [:]
        if let projectID {
            params["projectID"] = .string(projectID)
        }
        guard let result: RunsWire = try SpiContractPlanHelper.invokeSingleton(
            plan: plan,
            container: container,
            op: "listRuns",
            params: params
        ) else {
            throw SpiProviderError(code: "UNBOUND", message: "No @helms-ai/terminal-process@1 provider is bound.")
        }
        return result.runs
    }

    public func replay(runID: String, afterSeq: Int = 0) throws -> TerminalReplayBatch {
        try replay(TerminalReplayRequest(runID: runID, afterSeq: afterSeq))
    }

    /// Structured replay request supporting optional pagination, byte budgets, and channel filters
    /// while remaining wire- and source-compatible with `@helms-ai/terminal-process@1` providers
    /// that only consume `runID` and `afterSeq`.
    public func replay(_ request: TerminalReplayRequest) throws -> TerminalReplayBatch {
        let plan = activePlan(requiredFeatures: ["replay"])
        let params = try SpiContractPlanHelper.encodeParams(request)
        guard let result: TerminalReplayBatch = try SpiContractPlanHelper.invokeSingleton(
            plan: plan,
            container: container,
            op: "replay",
            params: params
        ) else {
            throw SpiProviderError(code: "UNBOUND", message: "No @helms-ai/terminal-process@1 provider is bound.")
        }
        return Self.applyReplayConstraints(to: result, request: request)
    }

    public func resize(_ request: TerminalResizeRequest) throws -> TerminalResizeResult {
        let plan = activePlan(requiredFeatures: ["resize"])
        let params = try SpiContractPlanHelper.encodeParams(request)
        guard let result: TerminalResizeResult = try SpiContractPlanHelper.invokeSingleton(
            plan: plan,
            container: container,
            op: "resize",
            params: params
        ) else {
            throw SpiProviderError(code: "UNBOUND", message: "No @helms-ai/terminal-process@1 provider supports resize.")
        }
        return result
    }

    public func writeInput(_ request: TerminalInputRequest) throws -> TerminalInputResult {
        let plan = activePlan(requiredFeatures: ["writeInput"])
        let params = try SpiContractPlanHelper.encodeParams(request)
        guard let result: TerminalInputResult = try SpiContractPlanHelper.invokeSingleton(
            plan: plan,
            container: container,
            op: "writeInput",
            params: params
        ) else {
            throw SpiProviderError(code: "UNBOUND", message: "No @helms-ai/terminal-process@1 provider supports writeInput.")
        }
        return result
    }

    public func terminate(runID: String) throws -> TerminalTerminateResult {
        let plan = activePlan(requiredFeatures: ["terminate"])
        guard let result: TerminalTerminateResult = try SpiContractPlanHelper.invokeSingleton(
            plan: plan,
            container: container,
            op: "terminate",
            params: ["runID": .string(runID)]
        ) else {
            throw SpiProviderError(code: "UNBOUND", message: "No @helms-ai/terminal-process@1 provider is bound.")
        }
        return result
    }

    private static func applyReplayConstraints(
        to batch: TerminalReplayBatch,
        request: TerminalReplayRequest
    ) -> TerminalReplayBatch {
        guard request.channels != nil || request.maxFrames != nil || request.maxBytes != nil else {
            return batch
        }

        let channelFiltered: [TerminalByteFrame]
        if let allowedChannels = request.channels {
            let allowedSet = Set(allowedChannels)
            channelFiltered = batch.frames.filter { allowedSet.contains($0.channel) }
        } else {
            channelFiltered = batch.frames
        }

        let maxFrames = request.maxFrames.map { max(0, $0) }
        let maxBytes = request.maxBytes.map { max(0, $0) }

        var accepted: [TerminalByteFrame] = []
        var accumulatedBytes = 0
        var limitedByConstraint = false

        for frame in channelFiltered {
            if let maxFrames, accepted.count >= maxFrames {
                limitedByConstraint = true
                break
            }
            if let maxBytes {
                let frameByteCount = frame.decodedData?.count ?? frame.dataBase64.utf8.count
                if accumulatedBytes + frameByteCount > maxBytes {
                    limitedByConstraint = true
                    break
                }
                accumulatedBytes += frameByteCount
            }
            accepted.append(frame)
        }

        if !limitedByConstraint && accepted == batch.frames {
            return batch
        }

        let resolvedHasMore: Bool? = (batch.hasMore ?? false) || limitedByConstraint ? true : batch.hasMore
        return TerminalReplayBatch(
            run: batch.run,
            frames: accepted,
            latestSeq: batch.latestSeq,
            earliestAvailableSeq: batch.earliestAvailableSeq,
            truncated: batch.truncated,
            hasMore: resolvedHasMore,
            captureSource: batch.captureSource
        )
    }
}

// MARK: - Provider-Agnostic Streaming & Lifecycle Event Protocol

/// Unified byte-stream and run-lifecycle event delivered by in-process PTY supervisors
/// and out-of-process `@helms-ai/terminal-process@1` SPI providers alike.
public enum TerminalProcessStreamEvent: Equatable, Sendable {
    case bytes(TerminalByteFrame)
    case rawBytes(runID: String, seq: Int, channel: TerminalProcessChannel, data: Data, timestamp: String)
    case lifecycle(TerminalRunDescriptor)
}

/// Provider-agnostic event stream source for observing live output
/// and lifecycle transitions identically across local PTY and swapped external SPI providers.
public protocol TerminalProcessEventStreamSource: AnyObject, Sendable {
    var sourceProviderID: String { get }

    @discardableResult
    func subscribeEvents(
        runID: String,
        handler: @escaping @Sendable (TerminalProcessStreamEvent) -> Void
    ) -> UUID

    func unsubscribeEvents(_ token: UUID)
}

/// Sources capable of atomically installing a listener and delivering replay before live events.
public protocol TerminalAtomicProcessEventStreamSource: TerminalProcessEventStreamSource {
    /// Acknowledging a stop request can precede the final output and exit status.
    var awaitsExitStatus: Bool { get }

    @discardableResult
    func subscribeEvents(
        runID: String, afterSeq: Int, deliverReplay: Bool,
        handler: @escaping @Sendable (TerminalProcessStreamEvent) -> Void
    ) -> UUID
}

/// Origin scope associated with an issued terminal input authorization token.
public enum TerminalInputScope: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case interactiveUser
    case autoWake
    case agentOrRemote
}
