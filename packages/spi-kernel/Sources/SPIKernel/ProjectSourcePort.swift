import Foundation

// MARK: - Normative Models (@helms-ai/project-source@1)

public enum ProjectWizardKind: String, Codable, CaseIterable, Sendable {
    case new, existing
}

/// An answer, or a default: text from a field or a choice, or a switch.
public enum ProjectWizardValue: Codable, Equatable, Hashable, Sendable {
    case text(String)
    case toggle(Bool)

    public init(from decoder: any Decoder) throws {
        let value = try decoder.singleValueContainer()
        if let toggle = try? value.decode(Bool.self) {
            self = .toggle(toggle)
        } else {
            self = .text(try value.decode(String.self))
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var value = encoder.singleValueContainer()
        switch self {
        case .text(let text): try value.encode(text)
        case .toggle(let toggle): try value.encode(toggle)
        }
    }
}

/// Shows a field only while another field, from the same step or an earlier one, has this value.
public struct ProjectWizardCondition: Codable, Equatable, Hashable, Sendable {
    public let fieldID: String
    public let equals: ProjectWizardValue

    public init(fieldID: String, equals: ProjectWizardValue) {
        self.fieldID = fieldID
        self.equals = equals
    }
}

public struct ProjectWizardOption: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var id: String { value }
    public let value: String
    public let label: String
    public let detail: String?
    /// Why a person can't pick this option now.
    public let disabledReason: String?

    public init(value: String, label: String, detail: String? = nil, disabledReason: String? = nil) {
        self.value = value
        self.label = label
        self.detail = detail
        self.disabledReason = disabledReason
    }
}

public enum ProjectWizardControl: Equatable, Hashable, Sendable {
    case text(placeholder: String? = nil, defaultValue: String? = nil, maxLength: Int? = nil)
    case folder(mustExist: Bool, defaultValue: String? = nil)
    case choice(options: [ProjectWizardOption], defaultValue: String? = nil)
    case toggle(defaultValue: Bool)
    case scmAccount
    case scmOrganization(accountField: String)
    case scmRepository(accountField: String)
    case projectTemplate
}

/// One labelled input that the host draws. A source describes it and never supplies a view.
public struct ProjectWizardField: Codable, Equatable, Hashable, Identifiable, Sendable {
    public let id: String
    public let label: String
    public let isRequired: Bool
    public let help: String?
    public let visibleWhen: ProjectWizardCondition?
    public let control: ProjectWizardControl

    public init(
        id: String, label: String, isRequired: Bool, help: String? = nil, visibleWhen: ProjectWizardCondition? = nil,
        control: ProjectWizardControl
    ) {
        self.id = id
        self.label = label
        self.isRequired = isRequired
        self.help = help
        self.visibleWhen = visibleWhen
        self.control = control
    }

    private enum Kind: String, Codable {
        case text, folder, choice, toggle
        case scmAccount = "scm-account"
        case scmOrganization = "scm-organization"
        case scmRepository = "scm-repository"
        case projectTemplate = "project-template"
    }

    private enum CodingKeys: String, CodingKey {
        case id, label, help, visibleWhen, control, placeholder, defaultValue, maxLength, mustExist, options, accountField
        case isRequired = "required"
    }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(String.self, forKey: .id)
        label = try values.decode(String.self, forKey: .label)
        isRequired = try values.decode(Bool.self, forKey: .isRequired)
        help = try values.decodeIfPresent(String.self, forKey: .help)
        visibleWhen = try values.decodeIfPresent(ProjectWizardCondition.self, forKey: .visibleWhen)
        switch try values.decode(Kind.self, forKey: .control) {
        case .text:
            control = .text(
                placeholder: try values.decodeIfPresent(String.self, forKey: .placeholder),
                defaultValue: try values.decodeIfPresent(String.self, forKey: .defaultValue),
                maxLength: try values.decodeIfPresent(Int.self, forKey: .maxLength)
            )
        case .folder:
            control = .folder(
                mustExist: try values.decode(Bool.self, forKey: .mustExist),
                defaultValue: try values.decodeIfPresent(String.self, forKey: .defaultValue)
            )
        case .choice:
            control = .choice(
                options: try values.decode([ProjectWizardOption].self, forKey: .options),
                defaultValue: try values.decodeIfPresent(String.self, forKey: .defaultValue)
            )
        case .toggle: control = .toggle(defaultValue: try values.decode(Bool.self, forKey: .defaultValue))
        case .scmAccount: control = .scmAccount
        case .scmOrganization:
            control = .scmOrganization(accountField: try values.decode(String.self, forKey: .accountField))
        case .scmRepository:
            control = .scmRepository(accountField: try values.decode(String.self, forKey: .accountField))
        case .projectTemplate: control = .projectTemplate
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(id, forKey: .id)
        try values.encode(label, forKey: .label)
        try values.encode(isRequired, forKey: .isRequired)
        try values.encodeIfPresent(help, forKey: .help)
        try values.encodeIfPresent(visibleWhen, forKey: .visibleWhen)
        switch control {
        case .text(let placeholder, let defaultValue, let maxLength):
            try values.encode(Kind.text, forKey: .control)
            try values.encodeIfPresent(placeholder, forKey: .placeholder)
            try values.encodeIfPresent(defaultValue, forKey: .defaultValue)
            try values.encodeIfPresent(maxLength, forKey: .maxLength)
        case .folder(let mustExist, let defaultValue):
            try values.encode(Kind.folder, forKey: .control)
            try values.encode(mustExist, forKey: .mustExist)
            try values.encodeIfPresent(defaultValue, forKey: .defaultValue)
        case .choice(let options, let defaultValue):
            try values.encode(Kind.choice, forKey: .control)
            try values.encode(options, forKey: .options)
            try values.encodeIfPresent(defaultValue, forKey: .defaultValue)
        case .toggle(let defaultValue):
            try values.encode(Kind.toggle, forKey: .control)
            try values.encode(defaultValue, forKey: .defaultValue)
        case .scmAccount: try values.encode(Kind.scmAccount, forKey: .control)
        case .scmOrganization(let accountField):
            try values.encode(Kind.scmOrganization, forKey: .control)
            try values.encode(accountField, forKey: .accountField)
        case .scmRepository(let accountField):
            try values.encode(Kind.scmRepository, forKey: .control)
            try values.encode(accountField, forKey: .accountField)
        case .projectTemplate: try values.encode(Kind.projectTemplate, forKey: .control)
        }
    }
}

public struct ProjectWizardStep: Codable, Equatable, Hashable, Identifiable, Sendable {
    public let id: String
    public let title: String
    public let summary: String?
    public let fields: [ProjectWizardField]

    public init(id: String, title: String, summary: String? = nil, fields: [ProjectWizardField]) {
        self.id = id
        self.title = title
        self.summary = summary
        self.fields = fields
    }
}

public struct ProjectSourceDescription: Codable, Equatable, Hashable, Sendable {
    public let sourceID: String
    public let displayName: String
    public let kinds: [ProjectWizardKind]
    public let requiresAccount: Bool

    public init(sourceID: String, displayName: String, kinds: [ProjectWizardKind], requiresAccount: Bool) {
        self.sourceID = sourceID
        self.displayName = displayName
        self.kinds = kinds
        self.requiresAccount = requiresAccount
    }
}

/// A source and the provider that answers for it.
public struct ProjectSourceListing: Equatable, Hashable, Identifiable, Sendable {
    public var id: String { providerID }
    public let providerID: String
    public let source: ProjectSourceDescription

    public init(providerID: String, source: ProjectSourceDescription) {
        self.providerID = providerID
        self.source = source
    }
}

public struct ProjectWizardAnswer: Codable, Equatable, Hashable, Sendable {
    public let fieldID: String
    public let value: ProjectWizardValue

    public init(fieldID: String, value: ProjectWizardValue) {
        self.fieldID = fieldID
        self.value = value
    }
}

/// Repeat a request ID only to retry the same answers. The source then returns the first result.
public struct ProjectSourceRequest: Codable, Equatable, Hashable, Sendable {
    public let requestID: String
    public let answers: [ProjectWizardAnswer]

    public init(requestID: String, answers: [ProjectWizardAnswer]) {
        self.requestID = requestID
        self.answers = answers
    }
}

/// A prepared folder. It is not a project until the host registers it.
public struct ProjectDraft: Codable, Equatable, Hashable, Sendable {
    public let name: String
    public let localPath: String
    public let defaultBranch: String
    public let remoteURL: String?
    public let owner: String?

    public init(name: String, localPath: String, defaultBranch: String, remoteURL: String? = nil, owner: String? = nil) {
        self.name = name
        self.localPath = localPath
        self.defaultBranch = defaultBranch
        self.remoteURL = remoteURL
        self.owner = owner
    }
}

public struct ProjectSourceResult: Codable, Equatable, Hashable, Sendable {
    public let project: ProjectDraft
    public let warnings: [String]

    public init(project: ProjectDraft, warnings: [String] = []) {
        self.project = project
        self.warnings = warnings
    }
}

// MARK: - Collection Port (@helms-ai/project-source@1)

/// Port over `@helms-ai/project-source@1`. Every source is listed, but steps and requests go only to the one picked.
///
/// With no source installed it offers the built-in local folder. The host adopts that folder itself.
public struct ProjectSourcePort: Sendable {
    public static let contract = "@helms-ai/project-source@1"
    public static let defaultRange = "^1.0.0"

    public static let builtIn = ProjectSourceListing(
        providerID: "builtin",
        source: ProjectSourceDescription(
            sourceID: "local-folder", displayName: "Local folder", kinds: [.existing], requiresAccount: false
        )
    )
    public static let builtInSteps = [
        ProjectWizardStep(id: "folder", title: "Choose a folder", fields: [
            ProjectWizardField(id: "folder", label: "Project folder", isRequired: true, control: .folder(mustExist: true))
        ])
    ]

    private struct StepsWire: Decodable { let steps: [ProjectWizardStep] }

    private let client: ProjectProviderClient

    public init(
        container: SpiContainer, injectedProviders: [SpiProviderDescriptor]? = nil, explicitProvider: String? = nil,
        range: String = ProjectSourcePort.defaultRange
    ) {
        client = ProjectProviderClient(
            contract: Self.contract, container: container, injectedProviders: injectedProviders,
            explicitProvider: explicitProvider, range: range
        )
    }

    public func activePlan(requiredFeatures: [String] = []) -> SpiSelectionPlan {
        client.plan(requiredFeatures: requiredFeatures)
    }

    /// Leaves out a source that fails, so one broken plugin never hides the others.
    public func sources() -> [ProjectSourceListing] {
        let listings = activePlan().selected.compactMap { provider -> ProjectSourceListing? in
            guard let source: ProjectSourceDescription = try? client.invoke("capabilities", on: provider.id) else { return nil }
            return ProjectSourceListing(providerID: provider.id, source: source)
        }
        return listings.isEmpty ? [Self.builtIn] : listings
    }

    public func wizardSteps(_ kind: ProjectWizardKind, providerID: String) throws -> [ProjectWizardStep] {
        if providerID == Self.builtIn.providerID { return kind == .existing ? Self.builtInSteps : [] }
        let reply: StepsWire = try client.invoke("wizardSteps", on: providerID, ["kind": .string(kind.rawValue)])
        if let problem = ProjectWizardRules.problem(in: reply.steps) {
            throw client.invalidReply("The source \(providerID) sent steps that can't be shown: \(problem)")
        }
        return reply.steps
    }

    public func create(_ request: ProjectSourceRequest, providerID: String) throws -> ProjectSourceResult {
        try prepare("create", request, providerID)
    }

    public func adopt(_ request: ProjectSourceRequest, providerID: String) throws -> ProjectSourceResult {
        try prepare("adopt", request, providerID)
    }

    private func prepare(_ operation: String, _ request: ProjectSourceRequest, _ providerID: String) throws -> ProjectSourceResult {
        guard ProjectProviderClient.isRequestID(request.requestID), request.answers.count <= 64,
              Set(request.answers.map(\.fieldID)).count == request.answers.count else {
            throw ProjectProviderClient.invalidRequest("Use a request ID of 8 to 128 characters and answer each field once.")
        }
        let result: ProjectSourceResult = try client.invoke(
            operation, on: providerID, SpiContractPlanHelper.encodeParams(request)
        )
        let project = result.project
        guard !project.name.isBlank, project.name.count <= 120, !project.defaultBranch.isBlank,
              project.localPath.hasPrefix("/"), !project.localPath.split(separator: "/").contains("..") else {
            throw client.invalidReply("The source \(providerID) returned a project without a usable name, folder or branch.")
        }
        return result
    }
}

/// Finds steps that a person could never complete, so the host never draws half a form.
private enum ProjectWizardRules {
    static func problem(in steps: [ProjectWizardStep]) -> String? {
        guard steps.count <= 6, Set(steps.map(\.id)).count == steps.count else {
            return "there can be 6 steps at most, each with its own ID."
        }
        var known: [String: ProjectWizardControl] = [:]
        for step in steps {
            guard !step.id.isBlank, !step.title.isBlank, step.fields.count <= 8 else {
                return "a step needs an ID, a title and at most 8 fields."
            }
            for field in step.fields {
                guard field.id.wholeMatch(of: /[a-z][A-Za-z0-9]{0,59}/) != nil, !field.label.isBlank else {
                    return "a field needs an ID and a label."
                }
                guard known.updateValue(field.control, forKey: field.id) == nil else { return "two fields use the ID \(field.id)." }
            }
            for field in step.fields {
                if let problem = problem(in: field, known: known) { return problem }
            }
        }
        return nil
    }

    /// `known` holds the fields of this step and the earlier ones.
    private static func problem(in field: ProjectWizardField, known: [String: ProjectWizardControl]) -> String? {
        if let condition = field.visibleWhen, condition.fieldID == field.id || known[condition.fieldID] == nil {
            return "\(field.id) depends on a field that isn't there yet."
        }
        switch field.control {
        case .scmOrganization(let account), .scmRepository(let account):
            return known[account] == .scmAccount ? nil : "\(field.id) needs an account field."
        case .choice(let options, let defaultValue):
            let values = options.map(\.value)
            guard options.count <= 20, Set(values).count == values.count, defaultValue.map(values.contains) ?? true else {
                return "\(field.id) has options that don't match."
            }
            return nil
        case .text, .folder, .toggle, .scmAccount, .projectTemplate: return nil
        }
    }
}
