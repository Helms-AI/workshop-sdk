import Foundation

/// Connectivity snapshot from `agent-messaging@1::status`.
public struct AgentMessagingStatus: Codable, Equatable, Sendable {
    public let connected: Bool
    public let identity: String?
    public let transport: String?
    public let endpoint: String?
    public let actorKind: String?
    public let providerId: String?

    public init(
        connected: Bool,
        identity: String? = nil,
        transport: String? = nil,
        endpoint: String? = nil,
        actorKind: String? = nil,
        providerId: String? = nil
    ) {
        self.connected = connected
        self.identity = identity
        self.transport = transport
        self.endpoint = endpoint
        self.actorKind = actorKind
        self.providerId = providerId
    }
}

/// Outbound message envelope for `agent-messaging@1::send`.
public struct AgentMessagingSendRequest: Codable, Equatable, Sendable {
    public let to: String
    public let body: String
    public let room: String?
    public let subject: String?
    public let marker: String?
    public let replyTo: String?
    public let submissionId: String?
    public let correlationId: String?

    public init(
        to: String,
        body: String,
        room: String? = nil,
        subject: String? = nil,
        marker: String? = nil,
        replyTo: String? = nil,
        submissionId: String? = nil,
        correlationId: String? = nil
    ) {
        self.to = to
        self.body = body
        self.room = room
        self.subject = subject
        self.marker = marker
        self.replyTo = replyTo
        self.submissionId = submissionId
        self.correlationId = correlationId
    }

    func wireParams() -> [String: SpiJsonValue] {
        var params: [String: SpiJsonValue] = [
            "to": .string(to),
            "body": .string(body)
        ]
        if let room { params["room"] = .string(room) }
        if let subject { params["subject"] = .string(subject) }
        if let marker { params["marker"] = .string(marker) }
        if let replyTo { params["replyTo"] = .string(replyTo) }
        if let submissionId { params["submissionId"] = .string(submissionId) }
        if let correlationId { params["correlationId"] = .string(correlationId) }
        return params
    }
}

/// Delivery receipt from `agent-messaging@1::send`.
public struct AgentMessagingSendReceipt: Codable, Equatable, Sendable {
    public let delivered: Bool
    public let messageId: String?
    public let providerId: String?

    public init(delivered: Bool, messageId: String? = nil, providerId: String? = nil) {
        self.delivered = delivered
        self.messageId = messageId
        self.providerId = providerId
    }
}

/// Room entry from `agent-messaging@1::rooms`.
public struct AgentMessagingRoom: Codable, Equatable, Sendable {
    public let name: String
    public let state: String?

    public init(name: String, state: String? = nil) {
        self.name = name
        self.state = state
    }
}

/// Strictly typed consumer port for `agent-messaging@1` backed by `SpiContainer`.
/// Allows Workshop to hot-swap `agent-bus`, `xdg-maildir-spool`, or any conformant messaging provider without coupling.
public struct AgentMessagingPort: Sendable {
    public static let contract = "agent-messaging@1"
    public static let defaultRange = "^1.0.0"

    private struct StatusWirePayload: Decodable {
        let connected: Bool
        let identity: String?
        let transport: String?
        let endpoint: String?
        let actorKind: String?
    }

    private struct SendWirePayload: Decodable {
        let delivered: Bool
        let messageId: String?
    }

    private struct RoomsWirePayload: Decodable {
        let rooms: [AgentMessagingRoom]
    }

    private let container: SpiContainer
    private let injectedProviders: [SpiProviderDescriptor]?
    private let explicitProvider: String?
    private let range: String

    public init(
        container: SpiContainer,
        injectedProviders: [SpiProviderDescriptor]? = nil,
        explicitProvider: String? = nil,
        range: String = AgentMessagingPort.defaultRange
    ) {
        self.container = container
        self.injectedProviders = injectedProviders
        self.explicitProvider = explicitProvider
        self.range = range
    }

    public func activePlan() -> SpiSelectionPlan {
        SpiContractPlanHelper.resolve(
            contract: Self.contract, cardinality: "singleton", range: range,
            requiredFeatures: [], container: container,
            injectedProviders: injectedProviders, explicitProvider: explicitProvider
        )
    }

    private func invoke(op: String, params: [String: SpiJsonValue]) throws -> SpiWireResponse? {
        guard let provider = activePlan().selected.first else { return nil }
        do {
            return try container.transport.invoke(descriptor: provider, op: op, params: params)
        } catch let err as SpiProviderError where err.code == "UNAVAILABLE" {
            return nil
        }
    }

    public func status() throws -> AgentMessagingStatus {
        guard let response = try invoke(op: "status", params: [:]) else {
            return AgentMessagingStatus(connected: false, providerId: nil)
        }
        if response.ok, let result = response.result,
           let decoded = try? result.decode(StatusWirePayload.self) {
            return AgentMessagingStatus(
                connected: decoded.connected,
                identity: decoded.identity,
                transport: decoded.transport,
                endpoint: decoded.endpoint,
                actorKind: decoded.actorKind,
                providerId: response.provider
            )
        }
        if let error = response.error, error.code == "DENIED" {
            throw error
        }
        return AgentMessagingStatus(connected: false, providerId: response.provider)
    }

    public func send(_ request: AgentMessagingSendRequest) throws -> AgentMessagingSendReceipt {
        guard let response = try invoke(op: "send", params: request.wireParams()) else {
            throw SpiProviderError(code: "UNAVAILABLE", message: "No agent-messaging@1 provider accepted send")
        }
        if response.ok, let result = response.result,
           let decoded = try? result.decode(SendWirePayload.self) {
            return AgentMessagingSendReceipt(
                delivered: decoded.delivered,
                messageId: decoded.messageId,
                providerId: response.provider
            )
        }
        if let error = response.error {
            throw error
        }
        throw SpiProviderError(code: "UNAVAILABLE", message: "No agent-messaging@1 provider accepted send")
    }

    public func rooms(includeArchived: Bool = false, limit: Int? = nil) throws -> [AgentMessagingRoom] {
        var params: [String: SpiJsonValue] = ["includeArchived": .bool(includeArchived)]
        if let limit { params["limit"] = .int(Int64(limit)) }
        guard let response = try invoke(op: "rooms", params: params) else {
            return []
        }
        if response.ok, let result = response.result,
           let decoded = try? result.decode(RoomsWirePayload.self) {
            return decoded.rooms
        }
        if let error = response.error, error.code == "DENIED" {
            throw error
        }
        return []
    }
}
