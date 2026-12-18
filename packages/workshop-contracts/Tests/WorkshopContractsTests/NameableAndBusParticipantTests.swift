import WorkshopContracts
import Testing

@MainActor
private final class MockBusParticipant: ADEBusParticipant {
    let nameableID: String
    let namingPolicy: ADENamingPolicy
    let participantKind: ADEBusParticipantKind
    var isBusParticipantEnabled: Bool
    var currentName: String

    init(
        id: String,
        name: String,
        kind: ADEBusParticipantKind,
        policy: ADENamingPolicy = ADENamingPolicy(),
        enabled: Bool = true
    ) {
        self.nameableID = id
        self.currentName = name
        self.participantKind = kind
        self.namingPolicy = policy
        self.isBusParticipantEnabled = enabled
    }

    @discardableResult
    func applyName(_ proposed: String) throws -> String {
        let validated = try ADENameableValidator.validate(proposed, policy: namingPolicy)
        currentName = validated
        return validated
    }

    @discardableResult
    func applyGeneratedName(hint: String?) -> String {
        let generated = FixedStyleNameGenerator().generateName(
            for: ADENameGeneratorRequest(style: namingPolicy.style, hint: hint, excluding: currentName)
        )
        currentName = generated
        return generated
    }

    func respondToBusMessage(_ message: ADEBusRoomMessage) async -> String? {
        "\(currentName) heard: \(message.body)"
    }
}

private struct FixedStyleNameGenerator: ADENameGeneratorProvider {
    let providerID = "test.fixed-pet-namer"
    let priority = 100
    let supportedStyles: Set<ADENameStyle> = [.oneSyllable]

    func generateName(for request: ADENameGeneratorRequest) -> String {
        "Mochi"
    }
}

@Suite("WorkshopContracts Nameable & BusParticipant SPI")
struct NameableAndBusParticipantTests {
    @Test("Keeps domain contract IDs cleanly separated")
    func separatesDomainContracts() {
        #expect(ADENameableContract.contractID == "ade/nameable@1")
        #expect(ADENameGeneratorContract.contractID == "ade/name-generator@1")
        #expect(ADEBusParticipantContract.contractID == "ade/bus-participant@1")
        #expect(ADEAssistantContract.contractID == "ade/assistant@1")
        #expect(ADEAgentContract.contractID == "ade/agent@1")
    }

    @Test("Validates names and rejects empty or punctuation-only names")
    func validatesNames() throws {
        #expect(try ADENameableValidator.validate("  Pip  ") == "Pip")
        #expect(throws: ADENameValidationError.empty) {
            try ADENameableValidator.validate("   ")
        }
        #expect(throws: ADENameValidationError.noAlphanumericContent) {
            try ADENameableValidator.validate("---")
        }
        #expect(throws: ADENameValidationError.tooLong(max: 5)) {
            try ADENameableValidator.validate("TooLongName", policy: ADENamingPolicy(maxLength: 5))
        }
    }

    @Test("Name generator port selects highest-priority provider matching style")
    @MainActor
    func selectsPriorityNameGenerator() throws {
        let port = ADENameGeneratorPort(providers: [FixedStyleNameGenerator()])
        let petName = try port.generate(for: ADENameGeneratorRequest(style: .oneSyllable))
        #expect(petName == "Mochi")
    }

    @Test("Bus admission gate enforces naming and formats <operator>__<repo>_<name>")
    @MainActor
    func admitsNamedAndAutoNamedParticipants() throws {
        let assistant = MockBusParticipant(id: "ade.assistant", name: "Atlas", kind: .assistant)
        let id1 = try ADEBusAdmissionGate.admit(
            participant: assistant,
            operatorHandle: "sample",
            operatorName: "Sample Operator",
            repository: "notes"
        )
        #expect(id1.name == "Atlas")
        #expect(id1.id == "sample__notes_atlas")
        #expect(id1.kind == .assistant)

        let unnamedPet = MockBusParticipant(
            id: "ade.pet",
            name: "",
            kind: .pet,
            policy: ADENamingPolicy(style: .oneSyllable, allowAutoGenerate: true)
        )
        let id2 = try ADEBusAdmissionGate.admit(
            participant: unnamedPet,
            operatorHandle: "sample",
            operatorName: "Sample Operator",
            repository: "notes"
        )
        #expect(!id2.name.isEmpty)
        #expect(id2.id.hasPrefix("sample__notes_"))
        #expect(id2.kind == .pet)

        let unnamedAgent = MockBusParticipant(
            id: "ade.worker",
            name: "",
            kind: .agent,
            policy: ADENamingPolicy(allowAutoGenerate: false)
        )
        #expect(throws: ADEBusAdmissionError.missingName) {
            try ADEBusAdmissionGate.admit(
                participant: unnamedAgent,
                operatorHandle: "sample",
                operatorName: "Sample Operator",
                repository: "notes"
            )
        }
    }
}
