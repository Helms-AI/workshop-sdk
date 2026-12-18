import Foundation

/// A turn-local projection of review context. Never an authorization or a message transport.
public struct ReviewBrief: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, CaseIterable, Sendable { case criterion, focus }
    public struct Field: Identifiable, Codable, Equatable, Sendable {
        public let kind: Kind
        public let source, name, label, text: String
        public let revision: Int
        public let included: Bool
        public var id: Kind { kind }
        public var control: String { "brief-" + kind.rawValue }
        public var line: String { label + " · " + text }

        public init(kind: Kind, source: String, name: String, label: String, text: String, revision: Int, included: Bool) {
            self.kind = kind
            self.source = source
            self.name = name
            self.label = label
            self.text = text
            self.revision = revision
            self.included = included
        }
        public func selecting(_ selected: Bool) -> Self {
            .init(kind:kind,source:source,name:name,label:label,text:text,revision:revision,included:selected)
        }
    }
    public static let contractID = "ade/review-brief@0.1"
    public let contract, project, reference: String
    public let editable: Bool
    public let fields: [Field]

    public init(project: String, reference: String, editable: Bool, fields: [Field]) {
        contract = Self.contractID
        self.project = project
        self.reference = reference
        self.editable = editable
        self.fields = fields
    }
    private static func singleLine(_ value: String) -> Bool {
        !value.isEmpty && value.utf16.count <= 160 &&
        value.trimmingCharacters(in:.whitespacesAndNewlines) == value &&
        value.rangeOfCharacter(from:.controlCharacters.union(.newlines)) == nil
    }
    public var valid: Bool {
        contract == Self.contractID && AssistantCommands.identifier(project) && Self.singleLine(reference) &&
        !fields.isEmpty && fields.count <= Kind.allCases.count &&
        Set(fields.map(\.kind)).count == fields.count && Set(fields.map(\.source)).count == fields.count &&
        fields.allSatisfy { field in
            AssistantCommands.identifier(field.source) && field.revision >= 0 &&
            [field.name,field.label,field.text].allSatisfy(Self.singleLine)
        }
    }
    public func matches(project target: String, catalog: AssistantCommands.Catalog) -> Bool {
        valid && project == target && catalog.valid && fields.allSatisfy { field in
            catalog.entries.contains { $0.id == field.source && $0.name == field.name &&
                $0.status == .ready && $0.revision == field.revision }
        }
    }
    public func follows(_ previous: Self?, from source: String, action: String) -> Bool {
        guard valid else { return false }
        if let previous {
            guard previous.valid, project == previous.project, reference == previous.reference else { return false }
            if previous.editable {
                guard editable, previous.fields.contains(where:{ $0.control == action }) else { return false }
                return fields == previous.fields.map { $0.control == action ? $0.selecting(!$0.included) : $0 }
            }
        }
        let prior = previous?.fields ?? []
        return fields.count == prior.count + 1 && fields.starts(with:prior) && fields.last?.source == source &&
            fields.last?.included == true && !action.hasPrefix("brief-")
    }
}
