import Foundation

// MARK: - Normative Models (@helms-ai/settings-schema@1)

/// Six canonical storage scopes for Workshop settings.
public enum SettingsSpiScope: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case personal
    case mac
    case project
    case remote
    case team
    case github
}

/// Settings navigation sections.
public enum SettingsSpiSection: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case accounts
    case pool
    case installers
    case projects
    case assistant
    case voice
    case companion
    case typography
    case notifications
    case general
    case developer
    case automation
    case routing
    case collaboration
    case repositories
}

/// Application timing indicating when a changed setting takes effect.
public enum SettingsApplicationTiming: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case immediate
    case nextSession
    case restartRequired
}

/// Permission tier required to modify a setting.
public enum SettingsWritePermission: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case userEditable
    case workspaceAdmin
    case hostPolicyOnly
}

/// Control kind rendered by a host settings row.
public enum SettingsControlKind: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case toggle
    case text
    case number
    case choice
    case multiChoice
    case path
    case action
}

/// Named selectable option for choice or multi-choice controls.
public struct SettingsControlOption: Codable, Equatable, Sendable {
    public let value: SpiJsonValue
    public let label: String

    public init(value: SpiJsonValue, label: String) {
        self.value = value
        self.label = label
    }
}

/// Schema describing the UI control and numeric constraints for a setting field.
public struct SettingsFieldControl: Codable, Equatable, Sendable {
    public let kind: SettingsControlKind
    public let options: [SettingsControlOption]
    public let minimum: Double?
    public let maximum: Double?

    public init(
        kind: SettingsControlKind,
        options: [SettingsControlOption] = [],
        minimum: Double? = nil,
        maximum: Double? = nil
    ) {
        self.kind = kind
        self.options = options
        self.minimum = minimum
        self.maximum = maximum
    }
}

/// Versioned, namespaced schema entry for one setting.
public struct SettingsSchemaField: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public let section: SettingsSpiSection
    public let title: String
    public let summary: String
    public let control: SettingsFieldControl
    public let defaultValue: SpiJsonValue
    public let scopes: [SettingsSpiScope]
    public let applicationTiming: SettingsApplicationTiming
    public let writePermission: SettingsWritePermission

    public init(
        id: String,
        section: SettingsSpiSection,
        title: String,
        summary: String,
        control: SettingsFieldControl,
        defaultValue: SpiJsonValue,
        scopes: [SettingsSpiScope],
        applicationTiming: SettingsApplicationTiming = .immediate,
        writePermission: SettingsWritePermission = .userEditable
    ) {
        self.id = id
        self.section = section
        self.title = title
        self.summary = summary
        self.control = control
        self.defaultValue = defaultValue
        self.scopes = scopes
        self.applicationTiming = applicationTiming
        self.writePermission = writePermission
    }
}

/// Versioned schema bundle contributed by a plugin or built-in subsystem.
public struct SettingsSchemaDocument: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public let namespace: String
    public let version: String
    public let fields: [SettingsSchemaField]

    public init(
        id: String,
        namespace: String,
        version: String,
        fields: [SettingsSchemaField]
    ) {
        self.id = id
        self.namespace = namespace
        self.version = version
        self.fields = fields
    }
}

/// Result of validating a candidate setting value against its schema field.
public struct SettingsValidationResult: Codable, Equatable, Hashable, Sendable {
    public let fieldID: String
    public let valid: Bool
    public let issues: [String]

    public init(fieldID: String, valid: Bool, issues: [String] = []) {
        self.fieldID = fieldID
        self.valid = valid
        self.issues = issues
    }
}

// MARK: - Fail-Open Singleton Port (@helms-ai/settings-schema@1)

/// Fail-open singleton port over `@helms-ai/settings-schema@1`.
public struct SettingsSchemaPort: Sendable {
    public static let contract = "@helms-ai/settings-schema@1"
    public static let defaultRange = "^1.0.0"

    private struct SchemasWire: Decodable {
        let schemas: [SettingsSchemaDocument]
    }

    private struct ValidateRequestWire: Encodable {
        let fieldID: String
        let value: SpiJsonValue
    }

    private let container: SpiContainer
    private let injectedProviders: [SpiProviderDescriptor]?
    private let explicitProvider: String?
    private let range: String

    public init(
        container: SpiContainer,
        injectedProviders: [SpiProviderDescriptor]? = nil,
        explicitProvider: String? = nil,
        range: String = SettingsSchemaPort.defaultRange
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

    public func listSchemas(section: SettingsSpiSection? = nil) -> [SettingsSchemaDocument] {
        let plan = activePlan(requiredFeatures: ["listSchemas"])
        var params: [String: SpiJsonValue] = [:]
        if let section {
            params["section"] = .string(section.rawValue)
        }
        if let wire: SchemasWire = try? SpiContractPlanHelper.invokeSingleton(
            plan: plan,
            container: container,
            op: "listSchemas",
            params: params
        ) {
            return wire.schemas
        }
        return Self.filterBuiltInSchemas(section: section)
    }

    public func describeField(id: String) -> SettingsSchemaField? {
        let plan = activePlan(requiredFeatures: ["describeField"])
        if let field: SettingsSchemaField = try? SpiContractPlanHelper.invokeSingleton(
            plan: plan,
            container: container,
            op: "describeField",
            params: ["id": .string(id)]
        ) {
            return field
        }
        return Self.builtInSchemas.flatMap(\.fields).first { $0.id == id }
    }

    public func validateValue(fieldID: String, value: SpiJsonValue) -> SettingsValidationResult {
        let plan = activePlan(requiredFeatures: ["validateValue"])
        if let params = try? SpiContractPlanHelper.encodeParams(ValidateRequestWire(fieldID: fieldID, value: value)),
           let result: SettingsValidationResult = try? SpiContractPlanHelper.invokeSingleton(
               plan: plan,
               container: container,
               op: "validateValue",
               params: params
           ) {
            return result
        }
        return Self.validateLocally(fieldID: fieldID, value: value, schemas: Self.builtInSchemas)
    }

    public static func filterBuiltInSchemas(section: SettingsSpiSection?) -> [SettingsSchemaDocument] {
        guard let section else {
            return builtInSchemas
        }
        return builtInSchemas.compactMap { document in
            let matching = document.fields.filter { $0.section == section }
            guard !matching.isEmpty else {
                return nil
            }
            return SettingsSchemaDocument(
                id: document.id,
                namespace: document.namespace,
                version: document.version,
                fields: matching
            )
        }
    }

    public static func validateLocally(
        fieldID: String,
        value: SpiJsonValue,
        schemas: [SettingsSchemaDocument]
    ) -> SettingsValidationResult {
        guard let field = schemas.flatMap(\.fields).first(where: { $0.id == fieldID }) else {
            return SettingsValidationResult(fieldID: fieldID, valid: false, issues: ["Unknown setting field \(fieldID)"])
        }
        var issues: [String] = []
        switch field.control.kind {
        case .toggle:
            if case .bool = value {
                break
            }
            issues.append("Expected boolean value")
        case .text, .path:
            if case .string = value {
                break
            }
            issues.append("Expected string value")
        case .number:
            let numeric: Double?
            switch value {
            case .int(let intVal):
                numeric = Double(intVal)
            case .double(let doubleVal) where doubleVal.isFinite:
                numeric = doubleVal
            default:
                numeric = nil
            }
            if let numeric {
                if let minVal = field.control.minimum, numeric < minVal {
                    issues.append("Value must be >= \(minVal)")
                }
                if let maxVal = field.control.maximum, numeric > maxVal {
                    issues.append("Value must be <= \(maxVal)")
                }
            } else {
                issues.append("Expected finite numeric value")
            }
        case .choice:
            if !field.control.options.isEmpty && !field.control.options.contains(where: { $0.value == value }) {
                issues.append("Value is not one of the allowed options")
            }
        case .multiChoice:
            guard case .array(let items) = value else {
                issues.append("Expected array of allowed values")
                break
            }
            if !field.control.options.isEmpty {
                let allowed = field.control.options.map(\.value)
                if items.contains(where: { !allowed.contains($0) }) {
                    issues.append("Array contains disallowed option")
                }
            }
        case .action:
            break
        }
        return SettingsValidationResult(fieldID: fieldID, valid: issues.isEmpty, issues: issues)
    }

    public static let builtInSchemas: [SettingsSchemaDocument] = []
}
