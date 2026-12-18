import Foundation

/// Read-only, revision-bound test results. A run key is a reference, never a process grant.
public struct TestEvidence: Codable, Equatable, Sendable {
    public static let contractID = "ade/test-evidence@0.1"

    public struct Result: Identifiable, Codable, Equatable, Sendable {
        public let id: String
        public let passed: Bool
        public let detail: String
        public init(id: String, passed: Bool, detail: String) {
            self.id = id
            self.passed = passed
            self.detail = detail
        }
    }
    public let contract, project, reference, run, name: String
    public let exitCode: Int
    public let cases: [Result]
    public var failures: Int { cases.filter { !$0.passed }.count }
    public init(project: String, reference: String, run: String, name: String, exitCode: Int, cases: [Result]) {
        contract = Self.contractID
        self.project = project
        self.reference = reference
        self.run = run
        self.name = name
        self.exitCode = exitCode
        self.cases = cases
    }
    private static func readable(_ label: String) -> Bool {
        !label.isEmpty && label.utf8.count <= 256 &&
        label == label.trimmingCharacters(in:.whitespacesAndNewlines) &&
        label.rangeOfCharacter(from:.controlCharacters.union(.newlines)) == nil
    }
    public var valid: Bool {
        contract == Self.contractID && AssistantCommands.identifier(project) &&
        [reference,run,name].allSatisfy(Self.readable) &&
        !cases.isEmpty && cases.count <= 32 && Set(cases.map(\.id)).count == cases.count &&
        cases.allSatisfy { Self.readable($0.id) && Self.readable($0.detail) } &&
        (0...255).contains(exitCode) && (exitCode == 0) == (failures == 0)
    }
}
