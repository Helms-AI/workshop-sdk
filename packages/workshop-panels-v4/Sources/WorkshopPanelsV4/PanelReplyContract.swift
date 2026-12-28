import Foundation
import Observation
import SwiftUI

/// Wire contract identifier for closed-loop user-to-agent structured replies from Generative UI surfaces.
public enum PanelReplyContractID: Sendable {
    public static let canonical = "@helms-ai/panel-reply@1"
}

/// Delivery outcome for a structured reply emitted by an interactive Generative UI surface.
public enum PanelReplyDeliveryStatus: String, Sendable, Equatable, Codable {
    case sent
    case queued
    case refused
    case unavailable
}

/// Typed host response returned after routing a `PanelStructuredReply` through the Assistant submit pipeline.
public struct PanelReplyDeliveryResult: Sendable, Equatable, Codable {
    public let correlationID: String
    public let status: PanelReplyDeliveryStatus
    public let message: String

    public init(
        correlationID: String,
        status: PanelReplyDeliveryStatus,
        message: String
    ) {
        self.correlationID = correlationID
        self.status = status
        self.message = message
    }
}

/// Strictly-typed closed-loop reply emitted when a user clicks a `reply:` action, submits a `Form(..., onReply:)`,
/// or triggers `window.workshopReply(actionID, payload)` inside a Tier-2 Canvas.
public struct PanelStructuredReply: Sendable, Equatable, Codable {
    public let surfaceID: String
    public let blockID: String
    public let sourceThreadID: String?
    public let actionID: String
    public let label: String
    public let payload: [String: PolyglotJSONValue]
    public let summaryMarkdown: String

    public init(
        surfaceID: String,
        blockID: String,
        sourceThreadID: String? = nil,
        actionID: String,
        label: String,
        payload: [String: PolyglotJSONValue] = [:],
        summaryMarkdown: String = ""
    ) {
        self.surfaceID = surfaceID
        self.blockID = blockID
        self.sourceThreadID = sourceThreadID
        self.actionID = actionID
        self.label = label
        self.payload = payload
        self.summaryMarkdown = summaryMarkdown
    }

    /// Formats the reply into a concise, human-readable + machine-grounded user message suitable
    /// for `AssistantSubmitChain` (subject to `context-pipeline@1`, `dlp-sanitizer@0.1`, and `turn-middleware@1`).
    public func formattedUserMessage() -> String {
        let trimmedSummary = summaryMarkdown.trimmingCharacters(in: .whitespacesAndNewlines)
        let headline = trimmedSummary.isEmpty
            ? (label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? actionID : label)
            : trimmedSummary

        let header = "[panel-reply:\(actionID)] \(headline)"
        guard !payload.isEmpty else { return header }

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(payload),
              let json = String(data: data, encoding: .utf8),
              !json.isEmpty else {
            return header
        }
        return "\(header)\n```json\n\(json)\n```"
    }
}

/// Host-authorized `@helms-ai/panel-reply@1` dispatcher routing structured panel replies
/// back through the Assistant submit chain or originating thread `send()`.
@MainActor
public protocol PanelReplyDispatching: AnyObject {
    func dispatchReply(_ reply: PanelStructuredReply) async -> PanelReplyDeliveryResult
}

/// Default host-owned `@Observable` implementation of `PanelReplyDispatching` with audit trail.
@MainActor
@Observable
public final class HostPanelReplyDispatcher: PanelReplyDispatching {
    public typealias Handler = @MainActor (PanelStructuredReply) async -> PanelReplyDeliveryResult

    public private(set) var auditTrail: [PanelStructuredReply] = []
    public private(set) var lastResult: PanelReplyDeliveryResult?

    @ObservationIgnored
    private var handler: Handler?

    @ObservationIgnored
    private var nextCorrelationSeq: Int = 0

    public init(handler: Handler? = nil) {
        self.handler = handler
    }

    public func setHandler(_ handler: Handler?) {
        self.handler = handler
    }

    public func dispatchReply(_ reply: PanelStructuredReply) async -> PanelReplyDeliveryResult {
        nextCorrelationSeq += 1
        let correlationID = "panel-reply-\(nextCorrelationSeq)"
        auditTrail.append(reply)

        let result: PanelReplyDeliveryResult
        if let handler {
            result = await handler(reply)
        } else {
            result = PanelReplyDeliveryResult(
                correlationID: correlationID,
                status: .unavailable,
                message: "No active assistant session is attached for reply '\(reply.actionID)'."
            )
        }
        lastResult = result
        return result
    }
}

public extension EnvironmentValues {
    /// Host-authorized `@helms-ai/panel-reply@1` dispatcher inherited by inline OpenUI, A2UI, and Canvas surfaces.
    @Entry var panelReplyDispatcher: (any PanelReplyDispatching)? = nil

    /// Originating thread identifier when a Generative UI surface renders inside a parallel thread transcript or card.
    @Entry var panelReplySourceThreadID: String? = nil
}
