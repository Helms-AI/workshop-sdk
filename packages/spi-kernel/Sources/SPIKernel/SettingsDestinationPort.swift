import Foundation

// MARK: - Normative Models (@helms-ai/settings-destination@1)

/// Metadata for a single settings scope destination.
public struct SettingsScopeDescriptor: Identifiable, Codable, Equatable, Hashable, Sendable {
    public var id: String { "\(scope.rawValue):\(target ?? "default")" }
    public let scope: SettingsSpiScope
    public let label: String
    public let target: String?
    public let writable: Bool
    public let enforced: Bool
    public let revision: Int

    public init(
        scope: SettingsSpiScope,
        label: String,
        target: String? = nil,
        writable: Bool = true,
        enforced: Bool = false,
        revision: Int = 0
    ) {
        self.scope = scope
        self.label = label
        self.target = target
        self.writable = writable
        self.enforced = enforced
        self.revision = revision
    }
}

/// Effective value of a setting together with provenance and revision metadata.
public struct SettingsDestinationValue: Codable, Equatable, Sendable {
    public let settingID: String
    public let value: SpiJsonValue
    public let source: SettingsSpiScope?
    public let revision: Int
    public let enforced: Bool

    public init(
        settingID: String,
        value: SpiJsonValue,
        source: SettingsSpiScope?,
        revision: Int,
        enforced: Bool = false
    ) {
        self.settingID = settingID
        self.value = value
        self.source = source
        self.revision = revision
        self.enforced = enforced
    }
}

/// Point-in-time snapshot of all stored overrides inside one scope.
public struct SettingsSnapshot: Codable, Equatable, Sendable {
    public let scope: SettingsSpiScope
    public let target: String?
    public let revision: Int
    public let entries: [String: SpiJsonValue]

    public init(
        scope: SettingsSpiScope,
        target: String? = nil,
        revision: Int,
        entries: [String: SpiJsonValue]
    ) {
        self.scope = scope
        self.target = target
        self.revision = revision
        self.entries = entries
    }
}

/// Provider-neutral write or reset envelope. A `nil` value removes the override in that scope.
public struct SettingsWriteRequest: Codable, Equatable, Sendable {
    public let requestID: String
    public let idempotencyID: String
    public let settingID: String
    public let scope: SettingsSpiScope
    public let target: String?
    public let value: SpiJsonValue?
    public let expectedRevision: Int

    public init(
        requestID: String,
        idempotencyID: String,
        settingID: String,
        scope: SettingsSpiScope,
        target: String? = nil,
        value: SpiJsonValue?,
        expectedRevision: Int
    ) {
        self.requestID = requestID
        self.idempotencyID = idempotencyID
        self.settingID = settingID
        self.scope = scope
        self.target = target
        self.value = value
        self.expectedRevision = expectedRevision
    }
}

/// Single key difference produced when previewing a settings patch.
public struct SettingsDiffEntry: Codable, Equatable, Sendable {
    public let settingID: String
    public let previousValue: SpiJsonValue?
    public let proposedValue: SpiJsonValue?

    public init(
        settingID: String,
        previousValue: SpiJsonValue?,
        proposedValue: SpiJsonValue?
    ) {
        self.settingID = settingID
        self.previousValue = previousValue
        self.proposedValue = proposedValue
    }
}

/// Dry-run preview of applying a settings write against a scope.
public struct SettingsPatchPreview: Codable, Equatable, Sendable {
    public let scope: SettingsSpiScope
    public let currentRevision: Int
    public let conflict: Bool
    public let valid: Bool
    public let diffs: [SettingsDiffEntry]
    public let diagnostics: [String]

    public init(
        scope: SettingsSpiScope,
        currentRevision: Int,
        conflict: Bool,
        valid: Bool,
        diffs: [SettingsDiffEntry],
        diagnostics: [String] = []
    ) {
        self.scope = scope
        self.currentRevision = currentRevision
        self.conflict = conflict
        self.valid = valid
        self.diffs = diffs
        self.diagnostics = diagnostics
    }
}

/// Outcome of applying a settings write with optimistic concurrency checking.
public struct SettingsApplyResult: Codable, Equatable, Sendable {
    public let applied: Bool
    public let conflict: Bool
    public let scope: SettingsSpiScope
    public let revision: Int
    public let resolved: SettingsDestinationValue?
    public let message: String

    public init(
        applied: Bool,
        conflict: Bool,
        scope: SettingsSpiScope,
        revision: Int,
        resolved: SettingsDestinationValue? = nil,
        message: String
    ) {
        self.applied = applied
        self.conflict = conflict
        self.scope = scope
        self.revision = revision
        self.resolved = resolved
        self.message = message
    }
}

// MARK: - Fail-Closed Singleton Port (@helms-ai/settings-destination@1)

/// Fail-closed singleton port over `@helms-ai/settings-destination@1`.
public struct SettingsDestinationPort: Sendable {
    public static let contract = "@helms-ai/settings-destination@1"
    public static let defaultRange = "^1.0.0"

    private struct ScopesWire: Decodable {
        let scopes: [SettingsScopeDescriptor]
    }

    private let container: SpiContainer
    private let injectedProviders: [SpiProviderDescriptor]?
    private let explicitProvider: String?
    private let range: String

    public init(
        container: SpiContainer,
        injectedProviders: [SpiProviderDescriptor]? = nil,
        explicitProvider: String? = nil,
        range: String = SettingsDestinationPort.defaultRange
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

    public func listScopes(target: String? = nil) throws -> [SettingsScopeDescriptor] {
        let plan = activePlan(requiredFeatures: ["listScopes"])
        var params: [String: SpiJsonValue] = [:]
        if let target {
            params["target"] = .string(target)
        }
        guard let wire: ScopesWire = try SpiContractPlanHelper.invokeSingleton(
            plan: plan,
            container: container,
            op: "listScopes",
            params: params
        ) else {
            throw SpiProviderError(code: "UNBOUND", message: "No @helms-ai/settings-destination@1 provider is bound.")
        }
        return wire.scopes
    }

    public func readSnapshot(scope: SettingsSpiScope, target: String? = nil) throws -> SettingsSnapshot {
        let plan = activePlan(requiredFeatures: ["readSnapshot"])
        var params: [String: SpiJsonValue] = ["scope": .string(scope.rawValue)]
        if let target {
            params["target"] = .string(target)
        }
        guard let snapshot: SettingsSnapshot = try SpiContractPlanHelper.invokeSingleton(
            plan: plan,
            container: container,
            op: "readSnapshot",
            params: params
        ) else {
            throw SpiProviderError(code: "UNBOUND", message: "No @helms-ai/settings-destination@1 provider supports readSnapshot.")
        }
        return snapshot
    }

    public func resolveEffective(
        settingID: String,
        projectID: String? = nil,
        target: String? = nil
    ) throws -> SettingsDestinationValue {
        let plan = activePlan(requiredFeatures: ["resolveEffective"])
        var params: [String: SpiJsonValue] = ["settingID": .string(settingID)]
        if let projectID {
            params["projectID"] = .string(projectID)
        }
        if let target {
            params["target"] = .string(target)
        }
        guard let resolved: SettingsDestinationValue = try SpiContractPlanHelper.invokeSingleton(
            plan: plan,
            container: container,
            op: "resolveEffective",
            params: params
        ) else {
            throw SpiProviderError(code: "UNBOUND", message: "No @helms-ai/settings-destination@1 provider supports resolveEffective.")
        }
        return resolved
    }

    public func previewPatch(_ request: SettingsWriteRequest) throws -> SettingsPatchPreview {
        let plan = activePlan(requiredFeatures: ["previewPatch"])
        let params = try SpiContractPlanHelper.encodeParams(request)
        guard let preview: SettingsPatchPreview = try SpiContractPlanHelper.invokeSingleton(
            plan: plan,
            container: container,
            op: "previewPatch",
            params: params
        ) else {
            throw SpiProviderError(code: "UNBOUND", message: "No @helms-ai/settings-destination@1 provider supports previewPatch.")
        }
        return preview
    }

    public func applyWrite(_ request: SettingsWriteRequest) throws -> SettingsApplyResult {
        let plan = activePlan(requiredFeatures: ["applyWrite"])
        let params = try SpiContractPlanHelper.encodeParams(request)
        guard let result: SettingsApplyResult = try SpiContractPlanHelper.invokeSingleton(
            plan: plan,
            container: container,
            op: "applyWrite",
            params: params
        ) else {
            throw SpiProviderError(code: "UNBOUND", message: "No @helms-ai/settings-destination@1 provider supports applyWrite.")
        }
        return result
    }
}
