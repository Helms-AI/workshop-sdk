import CryptoKit
import Foundation

// MARK: - Normative Models (session-wakeup@1)

public enum SessionWakeupMode: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case notify
    case resume
    case launch
}

public enum SessionWakeupState: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case unknown
    case pending
    case accepted
    case declined
}

public struct WakeReceipt: Codable, Equatable, Hashable, Sendable {
    public let requestId: String
    public let state: SessionWakeupState

    public init(requestId: String, state: SessionWakeupState) {
        self.requestId = requestId
        self.state = state
    }
}

public struct SessionWakeupCapabilities: Codable, Equatable, Hashable, Sendable {
    public let modes: [SessionWakeupMode]

    public init(modes: [SessionWakeupMode]) {
        self.modes = modes
    }
}

/// Deterministic validation and SHA-256 request identifier derivation for `session-wakeup@1`.
public enum SessionWakeupRequestID {
    /// Returns `true` iff `value` is an exact 64-character lowercase hexadecimal digest (`^[a-f0-9]{64}$`).
    public static func isValid(_ value: String) -> Bool {
        let utf8 = value.utf8
        guard utf8.count == 64 else { return false }
        for byte in utf8 {
            let isDigit = byte >= 48 && byte <= 57
            let isLowerHex = byte >= 97 && byte <= 102
            if !isDigit && !isLowerHex {
                return false
            }
        }
        return true
    }

    /// Derives a deterministic 64-character lowercase hex `requestId` from `namespace` and `eventKey`.
    public static func derive(namespace: String, eventKey: String) -> String {
        let payload = Data("\(namespace)::\(eventKey)".utf8)
        let digest = SHA256.hash(data: payload)
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}

// MARK: - Fail-Closed Singleton Port (session-wakeup@1)

/// Fail-closed singleton Harness SPI port for `session-wakeup@1`.
/// Requests attention from a locally bound session and inspects its receipt without transferring content.
public struct SessionWakeupPort: Sendable {
    public static let contract = "session-wakeup@1"
    public static let defaultRange = "^1.0.0"

    private let container: SpiContainer
    private let injectedProviders: [SpiProviderDescriptor]?
    private let explicitProvider: String?
    private let range: String

    public init(
        container: SpiContainer,
        injectedProviders: [SpiProviderDescriptor]? = nil,
        explicitProvider: String? = nil,
        range: String = SessionWakeupPort.defaultRange
    ) {
        self.container = container
        self.injectedProviders = injectedProviders
        self.explicitProvider = explicitProvider
        self.range = range
    }

    public func activePlan(requiredFeatures: [String] = []) -> SpiSelectionPlan {
        SpiContractPlanHelper.resolve(
            contract: Self.contract,
            cardinality: "singleton",
            range: range,
            requiredFeatures: requiredFeatures,
            container: container,
            injectedProviders: injectedProviders,
            explicitProvider: explicitProvider
        )
    }

    public func capabilities() throws -> SessionWakeupCapabilities {
        let plan = activePlan(requiredFeatures: ["capabilities"])
        guard let result: SessionWakeupCapabilities = try SpiContractPlanHelper.invokeSingleton(
            plan: plan,
            container: container,
            op: "capabilities",
            params: [:]
        ) else {
            throw SpiProviderError(code: "UNBOUND", message: "No session-wakeup@1 provider is bound.")
        }
        return result
    }

    public func wake(requestId: String, mode: SessionWakeupMode) throws -> WakeReceipt {
        guard SessionWakeupRequestID.isValid(requestId) else {
            throw SpiProviderError(
                code: "INVALID_PARAMS",
                message: "requestId must be a 64-character lowercase hex digest"
            )
        }
        let plan = activePlan(requiredFeatures: ["wake"])
        guard let result: WakeReceipt = try SpiContractPlanHelper.invokeSingleton(
            plan: plan,
            container: container,
            op: "wake",
            params: [
                "requestId": .string(requestId),
                "mode": .string(mode.rawValue)
            ]
        ) else {
            throw SpiProviderError(code: "UNBOUND", message: "No session-wakeup@1 provider is bound.")
        }
        return result
    }

    public func status(requestId: String) throws -> WakeReceipt {
        guard SessionWakeupRequestID.isValid(requestId) else {
            throw SpiProviderError(
                code: "INVALID_PARAMS",
                message: "requestId must be a 64-character lowercase hex digest"
            )
        }
        let plan = activePlan(requiredFeatures: ["status"])
        guard let result: WakeReceipt = try SpiContractPlanHelper.invokeSingleton(
            plan: plan,
            container: container,
            op: "status",
            params: ["requestId": .string(requestId)]
        ) else {
            throw SpiProviderError(code: "UNBOUND", message: "No session-wakeup@1 provider is bound.")
        }
        return result
    }
}
