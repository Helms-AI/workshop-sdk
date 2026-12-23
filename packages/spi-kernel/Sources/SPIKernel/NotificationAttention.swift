import Foundation

/// Why a source needs the person. Urgency follows from the kind, so a source cannot claim more of it.
public enum NotificationAttentionKind: String, Codable, Sendable, Equatable, Hashable, CaseIterable {
    case question
    case approval
    case finished
    case failed

    /// Whether work is stopped until the person responds.
    public var isWaitingOnPerson: Bool {
        switch self {
        case .question, .approval: true
        case .finished, .failed: false
        }
    }
}

/// The place that answers a notification. The host checks it before it opens anything.
public struct NotificationTarget: Codable, Sendable, Equatable, Hashable {
    public let surfaceID: String
    public let projectID: String?
    public let worktreePath: String?
    public let threadID: String?

    public init(surfaceID: String, projectID: String? = nil, worktreePath: String? = nil, threadID: String? = nil) {
        self.surfaceID = surfaceID
        self.projectID = projectID
        self.worktreePath = worktreePath
        self.threadID = threadID
    }
}

/// Marks a notification as a request for the person's attention.
///
/// The correlation ID is unique within the caller's scope. Posting it again replaces the earlier request, and
/// withdrawing it removes the request everywhere it was shown.
public struct NotificationAttention: Codable, Sendable, Equatable, Hashable {
    public static let correlationIDByteLimit = 128

    public let kind: NotificationAttentionKind
    public let correlationID: String
    public let target: NotificationTarget

    public init(kind: NotificationAttentionKind, correlationID: String, target: NotificationTarget) {
        self.kind = kind
        self.correlationID = correlationID
        self.target = target
    }

    var hasUsableCorrelationID: Bool {
        (1...Self.correlationIDByteLimit).contains(correlationID.utf8.count)
    }
}

extension NotificationRequest {
    /// The same notification, asking for the person's attention.
    public func requestingAttention(_ attention: NotificationAttention) -> NotificationRequest {
        var request = self
        request.attention = attention
        return request
    }
}

extension NotificationProvider {
    /// Providers written before attention requests existed have nothing to withdraw.
    public func withdraw(correlationID: String, by scope: NotificationCallerScope) async -> Bool { false }
}

extension NotificationDestinationProvider {
    /// Destinations that cannot remove what they showed report false.
    public func withdraw(correlationID: String, from scope: NotificationCallerScope) async -> Bool { false }
}
