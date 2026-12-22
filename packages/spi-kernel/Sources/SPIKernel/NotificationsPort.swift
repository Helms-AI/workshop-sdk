import Foundation

/// Visual severity tone of a toast notification.
public enum NotificationTone: String, Codable, Sendable, Equatable, Hashable, CaseIterable {
    case info
    case success
    case warning
    case error
    case system
}

/// Priority level (`critical` is restricted to the internal system seam).
public enum NotificationPriority: String, Codable, Sendable, Equatable, Hashable {
    case normal
    case high
    case critical
}

/// Requested scope is untrusted. Providers must authorize the caller independently.
public enum NotificationCallerScope: Codable, Sendable, Equatable, Hashable {
    /// Privileged host & first-party system plugin seam: supports persistent toasts, critical priority,
    /// multi-action buttons, progress bars, dedupe updates, and clearing.
    case internalSystem(subsystem: String)
    /// Sandboxed external plugin / script / MCP seam: supports standard toasts (clamped duration 2...12s,
    /// max 1 action, never persistent, never critical).
    case external(pluginID: String)

    public var isInternal: Bool {
        if case .internalSystem = self { return true }
        return false
    }

    public var sourceLabel: String {
        switch self {
        case .internalSystem(let subsystem): subsystem
        case .external(let pluginID): pluginID
        }
    }
}

/// Interactive button attached to a notification toast.
public struct NotificationAction: Codable, Sendable, Equatable, Hashable, Identifiable {
    public enum Style: String, Codable, Sendable, Equatable, Hashable {
        case primary
        case quiet
    }

    public let id: String
    public let label: String
    public let style: Style

    public init(id: String, label: String, style: Style = .quiet) {
        self.id = id
        self.label = label
        self.style = style
    }
}

public typealias NotificationProjection = (sanitized: NotificationRequest, clamped: [String])

/// Strictly typed EIP Envelope representing a notification request across `ade/notifications@1`.
public struct NotificationRequest: Codable, Sendable, Equatable, Hashable, Identifiable {
    public let id: String
    public let dedupeKey: String?
    public let scope: NotificationCallerScope
    public let tone: NotificationTone
    public let priority: NotificationPriority
    public let title: String
    public let message: String
    public let symbol: String?
    public let durationSeconds: Double
    public let persistent: Bool
    public let actions: [NotificationAction]
    public let progress: Double?
    public let createdAt: Date
    /// Set when the person is needed. Nil keeps the notification an ordinary toast.
    public internal(set) var attention: NotificationAttention?

    public init(
        id: String = UUID().uuidString,
        dedupeKey: String? = nil,
        scope: NotificationCallerScope,
        tone: NotificationTone = .info,
        priority: NotificationPriority = .normal,
        title: String,
        message: String,
        symbol: String? = nil,
        durationSeconds: Double = 5.0,
        persistent: Bool = false,
        actions: [NotificationAction] = [],
        progress: Double? = nil,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.dedupeKey = dedupeKey
        self.scope = scope
        self.tone = tone
        self.priority = priority
        self.title = title
        self.message = message
        self.symbol = symbol
        self.durationSeconds = durationSeconds
        self.persistent = persistent
        self.actions = actions
        self.progress = progress
        self.createdAt = createdAt
    }

    /// Applies seam policy enforcement: internal callers keep full capabilities; external callers
    /// are cleanly clamped (non-persistent, non-critical, <= 1 action, 2...12s duration).
    public func sanitizedForSeam() -> NotificationProjection {
        if scope.isInternal {
            return (self, [])
        }
        var reasons: [String] = []
        let safePersistent = false
        if persistent { reasons.append("persistent downgraded") }
        let safePriority: NotificationPriority = priority == .critical ? .high : priority
        if priority == .critical { reasons.append("critical priority downgraded") }
        let safeDuration = min(12.0, max(2.0, durationSeconds))
        if safeDuration != durationSeconds { reasons.append("duration clamped to 2...12s") }
        let safeActions = Array(actions.prefix(1))
        if actions.count > 1 { reasons.append("actions limited to 1") }
        let safeProgress: Double? = nil
        if progress != nil { reasons.append("progress restricted to internal seam") }

        var cleaned = NotificationRequest(
            id: id,
            dedupeKey: dedupeKey.map { "ext:\(scope.sourceLabel):\($0)" },
            scope: scope,
            tone: tone == .system ? .info : tone,
            priority: safePriority,
            title: String(title.prefix(80)),
            message: String(message.prefix(240)),
            symbol: symbol,
            durationSeconds: safeDuration,
            persistent: safePersistent,
            actions: safeActions,
            progress: safeProgress,
            createdAt: createdAt
        )
        if let attention {
            if attention.hasUsableCorrelationID {
                cleaned.attention = attention
            } else {
                reasons.append("attention needs a correlation ID of 1 to \(NotificationAttention.correlationIDByteLimit) bytes")
            }
        }
        return (cleaned, reasons)
    }
}

/// Receipt returned when posting through `ade/notifications@1`.
public struct NotificationReceipt: Codable, Sendable, Equatable, Hashable {
    public let id: String
    public let accepted: Bool
    public let clampedReasons: [String]

    public init(id: String, accepted: Bool, clampedReasons: [String] = []) {
        self.id = id
        self.accepted = accepted
        self.clampedReasons = clampedReasons
    }
}

/// Descriptor for a pluggable notification destination contributed via `ade/notification-destination@1`
/// (e.g. Desktop Toast overlay, 3D Companion Pet speech bubble, macOS Notification Center).
public struct NotificationDestinationDescriptor: Codable, Sendable, Equatable, Hashable, Identifiable {
    public let id: String
    public let displayName: String
    public let detail: String
    public let symbol: String
    public let supportsActions: Bool

    public init(
        id: String,
        displayName: String,
        detail: String,
        symbol: String,
        supportsActions: Bool = false
    ) {
        self.id = id
        self.displayName = displayName
        self.detail = detail
        self.symbol = symbol
        self.supportsActions = supportsActions
    }
}

/// Pluggable Harness SPI destination seam (`ade/notification-destination@1`).
public protocol NotificationDestinationProvider: Sendable {
    var descriptor: NotificationDestinationDescriptor { get }
    func isAvailable() async -> Bool
    func present(_ request: NotificationRequest) async -> Bool
    /// Removes a resolved attention request that `scope` posted.
    func withdraw(correlationID: String, from scope: NotificationCallerScope) async -> Bool
}

/// Pluggable Harness SPI provider contract for `ade/notifications@1`.
public protocol NotificationProvider: Sendable {
    var providerID: String { get }
    var priority: Int { get }
    func deliver(_ request: NotificationRequest) async -> NotificationReceipt
    func dismiss(id: String, by scope: NotificationCallerScope) async -> Bool
    func clearAll(by scope: NotificationCallerScope) async -> Bool
    /// Withdraws an attention request. Only the scope that posted it may do so.
    func withdraw(correlationID: String, by scope: NotificationCallerScope) async -> Bool
}

/// Priority-ordered, hot-swappable Harness SPI consumer port for `ade/notifications@1`
/// and `ade/notification-destination@1`.
/// Previews presentation constraints before dispatch. This port issues no grants.
public actor NotificationsPort {
    public static let contract = "ade/notifications@1"
    public static let destinationContract = "ade/notification-destination@1"
    public static let internalSeam = "notifications.internal"
    public static let externalSeam = "notifications.external"

    private var providers: [any NotificationProvider] = []

    public init(providers: [any NotificationProvider] = []) {
        self.providers = providers.sorted { $0.priority > $1.priority }
    }

    public func register(_ provider: any NotificationProvider) {
        providers.removeAll { $0.providerID == provider.providerID }
        providers.append(provider)
        providers.sort { $0.priority > $1.priority }
    }

    public var activeProviderID: String? {
        providers.first?.providerID
    }

    @discardableResult
    public func post(_ request: NotificationRequest) async -> NotificationReceipt {
        let (sanitized, clamped) = request.sanitizedForSeam()
        guard let provider = providers.first else {
            return NotificationReceipt(id: sanitized.id, accepted: false, clampedReasons: clamped)
        }
        let receipt = await provider.deliver(sanitized)
        return NotificationReceipt(
            id: receipt.id,
            accepted: receipt.accepted,
            clampedReasons: clamped + receipt.clampedReasons
        )
    }

    public func dismiss(id: String, by scope: NotificationCallerScope) async -> Bool {
        await providers.first?.dismiss(id: id, by: scope) ?? false
    }

    public func withdraw(correlationID: String, by scope: NotificationCallerScope) async -> Bool {
        await providers.first?.withdraw(correlationID: correlationID, by: scope) ?? false
    }

    public func clearAll(by scope: NotificationCallerScope) async -> Bool {
        guard scope.isInternal else { return false }
        return await providers.first?.clearAll(by: scope) ?? false
    }
}
