import Foundation

/// Direction for `dlp-sanitizer@0.1` payload inspection and redaction.
public enum DlpDirection: String, Codable, Equatable, Sendable {
    case egress
    case ingress
    case `internal`
}

/// Fail-closed scan verdict from `dlp-sanitizer@0.1::scan-payload`.
public struct DlpScanVerdict: Codable, Equatable, Sendable {
    public let decision: PolicyDecision
    public let findingsCount: Int
    public let failClosed: Bool
    public let executedStages: Int
    public let reason: String?

    public init(
        decision: PolicyDecision,
        findingsCount: Int,
        failClosed: Bool,
        executedStages: Int,
        reason: String? = nil
    ) {
        self.decision = decision
        self.findingsCount = findingsCount
        self.failClosed = failClosed
        self.executedStages = executedStages
        self.reason = reason
    }
}

/// Result of chaining `dlp-sanitizer@0.1::redact-payload` across all ordered stages.
public struct DlpRedactionResult: Codable, Equatable, Sendable {
    public let text: String
    public let redactedCount: Int
    public let executedStages: Int

    public init(text: String, redactedCount: Int, executedStages: Int) {
        self.text = text
        self.redactedCount = redactedCount
        self.executedStages = executedStages
    }
}

/// Strictly typed fail-closed pipeline port for `dlp-sanitizer@0.1`.
public struct DLPSanitizerPort: Sendable {
    public static let contract = "dlp-sanitizer@0.1"
    public static let defaultRange = "^0.1.0"

    private struct ScanWirePayload: Decodable {
        let decision: PolicyDecision
        let findingsCount: Int?
        let reason: String?
    }

    private struct RedactWirePayload: Decodable {
        let text: String
        let redactedCount: Int?
    }

    private let container: SpiContainer
    private let injectedProviders: [SpiProviderDescriptor]?
    private let range: String

    public init(
        container: SpiContainer,
        injectedProviders: [SpiProviderDescriptor]? = nil,
        range: String = DLPSanitizerPort.defaultRange
    ) {
        self.container = container
        self.injectedProviders = injectedProviders
        self.range = range
    }

    public func activePlan() -> SpiSelectionPlan {
        SpiContractPlanHelper.resolve(
            contract: Self.contract, cardinality: "pipeline", range: range,
            requiredFeatures: [], container: container,
            injectedProviders: injectedProviders, explicitProvider: nil
        )
    }

    public func scanPayload(
        text: String,
        direction: DlpDirection = .egress,
        channel: String? = nil
    ) -> DlpScanVerdict {
        let stages = activePlan().selected
        guard !stages.isEmpty else {
            return DlpScanVerdict(
                decision: .deny,
                findingsCount: 0,
                failClosed: true,
                executedStages: 0,
                reason: "No dlp-sanitizer@0.1 provider available (fail-closed)"
            )
        }
        var params: [String: SpiJsonValue] = [
            "text": .string(text),
            "direction": .string(direction.rawValue)
        ]
        if let channel { params["channel"] = .string(channel) }
        var overall: PolicyDecision = .allow
        var totalFindings = 0
        var askReason: String?
        var executed = 0
        for provider in stages {
            executed += 1
            guard let response = try? container.transport.invoke(descriptor: provider, op: "scan-payload", params: params),
                  response.ok, let result = response.result,
                  let decoded = try? result.decode(ScanWirePayload.self) else {
                return DlpScanVerdict(
                    decision: .deny,
                    findingsCount: totalFindings,
                    failClosed: true,
                    executedStages: executed,
                    reason: "DLP stage \(provider.id) failed (fail-closed)"
                )
            }
            totalFindings += max(0, decoded.findingsCount ?? 0)
            switch decoded.decision {
            case .deny:
                return DlpScanVerdict(
                    decision: .deny,
                    findingsCount: totalFindings,
                    failClosed: false,
                    executedStages: executed,
                    reason: decoded.reason
                )
            case .ask:
                if overall == .allow {
                    overall = .ask
                    askReason = decoded.reason
                }
            case .allow:
                break
            }
        }
        return DlpScanVerdict(
            decision: overall,
            findingsCount: totalFindings,
            failClosed: false,
            executedStages: executed,
            reason: askReason
        )
    }

    /// Runs `dlp-redact-chain`: feeds each stage's redacted text into the next stage, failing closed on any error.
    public func redactPayload(
        text: String,
        replacement: String = "[REDACTED]",
        direction: DlpDirection = .egress,
        channel: String? = nil
    ) throws -> DlpRedactionResult {
        let stages = activePlan().selected
        guard !stages.isEmpty else {
            throw SpiProviderError(code: "UNAVAILABLE", message: "No dlp-sanitizer@0.1 provider available (fail-closed)")
        }
        var current = text
        var totalRedacted = 0
        var executed = 0
        for provider in stages {
            executed += 1
            var params: [String: SpiJsonValue] = [
                "text": .string(current),
                "replacement": .string(replacement),
                "direction": .string(direction.rawValue)
            ]
            if let channel { params["channel"] = .string(channel) }
            let response = try container.transport.invoke(descriptor: provider, op: "redact-payload", params: params)
            guard response.ok, let result = response.result,
                  let decoded = try? result.decode(RedactWirePayload.self) else {
                throw response.error ?? SpiProviderError(code: "INTERNAL", message: "DLP redaction failed at \(provider.id)")
            }
            current = decoded.text
            totalRedacted += max(0, decoded.redactedCount ?? 0)
        }
        return DlpRedactionResult(text: current, redactedCount: totalRedacted, executedStages: executed)
    }
}
