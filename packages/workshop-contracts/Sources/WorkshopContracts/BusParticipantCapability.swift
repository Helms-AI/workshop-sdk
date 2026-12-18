import Foundation

/// Cross-cutting Harness SPI capability contract for any entity that can register
/// under an operator and participate in Agent Bus rooms (`<operator>__<repo>_<name>`).
public enum ADEBusParticipantContract {
    public static let contractID = "ade/bus-participant@1"
}

/// Distinct domain contract identifier for the user's primary copilot surface.
public enum ADEAssistantContract {
    public static let contractID = "ade/assistant@1"
}

/// Distinct domain contract identifier for standalone autonomous task agents (builders, reviewers, workers).
public enum ADEAgentContract {
    public static let contractID = "ade/agent@1"
}

/// The domain kind advertised by an `ade/bus-participant@1` entity on Agent Bus.
/// Keeps Assistant, Pet, and autonomous Agent cleanly separated as distinct domain concepts.
public enum ADEBusParticipantKind: String, Codable, Equatable, Hashable, Sendable, CaseIterable {
    case assistant
    case pet
    case agent
    case custom
}

/// Errors thrown when an `ade/bus-participant@1` entity fails admission onto Agent Bus.
public enum ADEBusAdmissionError: Error, Equatable, Sendable, LocalizedError {
    case missingName
    case missingOperatorHandle
    case missingRepository
    case invalidName(ADENameValidationError)

    public var errorDescription: String? {
        switch self {
        case .missingName:
            return "Every participant must be given a name before admission to Agent Bus."
        case .missingOperatorHandle:
            return "An operator handle is required to register a participant on Agent Bus."
        case .missingRepository:
            return "A repository name is required to compute a canonical Agent Bus address."
        case .invalidName(let err):
            return err.errorDescription
        }
    }
}

/// An address projection only. The host decides who can join a room.
/// Canonical address format: `<operator>__<repo>_<name>`.
public struct ADEBusCanonicalIdentity: Codable, Equatable, Hashable, Sendable {
    public let name: String
    public let id: String
    public let operatorHandle: String
    public let operatorName: String
    public let repository: String
    public let kind: ADEBusParticipantKind

    public init(
        name: String,
        id: String,
        operatorHandle: String,
        operatorName: String,
        repository: String,
        kind: ADEBusParticipantKind
    ) {
        self.name = name
        self.id = id
        self.operatorHandle = operatorHandle
        self.operatorName = operatorName
        self.repository = repository
        self.kind = kind
    }
}

/// Typed room message delivered to an `ade/bus-participant@1` entity over Agent Bus.
public struct ADEBusRoomMessage: Equatable, Hashable, Sendable {
    public let id: String
    public let from: String
    public let room: String
    public let subject: String
    public let body: String
    public let addressed: Bool

    public init(id: String, from: String, room: String, subject: String, body: String, addressed: Bool) {
        self.id = id
        self.from = from
        self.room = room
        self.subject = subject
        self.body = body
        self.addressed = addressed
    }
}

/// Cross-cutting `ade/bus-participant@1` capability protocol.
/// Composes `ADENameableSubject` (`ade/nameable@1`) so Assistants (`ade/assistant@1`),
/// Pets (`ade/companion-character@1`), and autonomous Agents (`ade/agent@1`) all share
/// the same admission gate and room transport without conflating their domain roles.
@MainActor
public protocol ADEBusParticipant: ADENameableSubject {
    var participantKind: ADEBusParticipantKind { get }
    var isBusParticipantEnabled: Bool { get }
    func respondToBusMessage(_ message: ADEBusRoomMessage) async -> String?
}

/// Validates `ade/nameable@1` admission rules and computes canonical `<operator>__<repo>_<name>` addresses.
public enum ADEBusAdmissionGate {
    public static func admit(
        name rawName: String?,
        operatorHandle rawOperator: String,
        operatorName rawOperatorName: String,
        repository rawRepo: String,
        kind: ADEBusParticipantKind,
        policy: ADENamingPolicy = ADENamingPolicy()
    ) throws -> ADEBusCanonicalIdentity {
        let displayName: String
        do {
            displayName = try ADENameableValidator.validate(rawName, policy: policy)
        } catch let err as ADENameValidationError {
            if err == .empty || err == .noAlphanumericContent {
                throw ADEBusAdmissionError.missingName
            }
            throw ADEBusAdmissionError.invalidName(err)
        }

        let nameSlug = ADENameableValidator.slugify(displayName)
        guard !nameSlug.isEmpty else { throw ADEBusAdmissionError.missingName }

        let operatorSlug = ADENameableValidator.slugify(rawOperator)
        guard !operatorSlug.isEmpty else { throw ADEBusAdmissionError.missingOperatorHandle }

        let repoSlug = ADENameableValidator.slugify(rawRepo)
        guard !repoSlug.isEmpty else { throw ADEBusAdmissionError.missingRepository }

        let resolvedOperatorName = rawOperatorName.trimmingCharacters(in: .whitespacesAndNewlines)
        return ADEBusCanonicalIdentity(
            name: displayName,
            id: "\(operatorSlug)__\(repoSlug)_\(nameSlug)",
            operatorHandle: operatorSlug,
            operatorName: resolvedOperatorName.isEmpty ? operatorSlug : resolvedOperatorName,
            repository: repoSlug,
            kind: kind
        )
    }

    /// Admits an `ADEBusParticipant`, ensuring it is named first (auto-naming if its policy permits).
    @MainActor
    public static func admit(
        participant: any ADEBusParticipant,
        operatorHandle: String,
        operatorName: String,
        repository: String
    ) throws -> ADEBusCanonicalIdentity {
        let resolvedName: String
        if let valid = try? ADENameableValidator.validate(participant.currentName, policy: participant.namingPolicy) {
            resolvedName = valid
        } else if participant.namingPolicy.allowAutoGenerate {
            resolvedName = participant.applyGeneratedName(hint: nil)
        } else {
            throw ADEBusAdmissionError.missingName
        }
        return try admit(
            name: resolvedName,
            operatorHandle: operatorHandle,
            operatorName: operatorName,
            repository: repository,
            kind: participant.participantKind,
            policy: participant.namingPolicy
        )
    }
}
