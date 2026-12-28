import Foundation

/// Canonical wire contract & schema constants for shareable Generative UI packs (`@helms-ai/generative-ui-pack@1`).
public enum GenerativeUIPackContractID: Sendable {
    public static let packContractID = "@helms-ai/generative-ui-pack@1"
    public static let catalogContractID = "@helms-ai/generative-ui-catalog@1"
    public static let workerContractID = "@helms-ai/generative-ui-worker@1"

    public static let packManifestSchema = "workshop-generative-ui-pack@1"
    public static let templateSchema = "workshop-openui-template@1"
    public static let workerProtocolSchema = "workshop-genui-worker@1"

    public static let packManifestResourcePath = "Resources/generative-ui-pack.json"
    public static let templateDirectoryPrefix = "Resources/templates/"
    public static let templateFileSuffix = ".openui.json"
}

/// Host-derived trust tier controlling namespace ownership (`helms.*`) and third-party confirmation policy.
public enum GenerativeUIPackTrustTier: String, Sendable, Equatable, Hashable, Codable, CaseIterable {
    case system
    case internalPlugin
    case externalPublic

    /// True only for app-bundled first-party plugins signed with Workshop.
    public var isFirstParty: Bool {
        self == .system || self == .internalPlugin
    }

    /// External packs always enforce explicit user confirmation on `@helms-ai/ui-command@1` triggers.
    public var enforcesConfirmForThirdParty: Bool {
        !isFirstParty
    }
}

/// Authoring execution tier declared inside `Resources/generative-ui-pack.json`.
public enum GenerativeUIPackTier: String, Sendable, Equatable, Hashable, Codable, CaseIterable {
    case dataOnly
    case executable
}

/// Single Tier A declarative macro template entry inside `GenerativeUIPackManifest`.
public struct GenerativeUITemplateEntry: Identifiable, Sendable, Equatable, Codable {
    public var id: String { kind }
    public let kind: String
    public let displayName: String
    public let category: String
    public let summary: String?
    public let templatePath: String
    public let previewProps: [String: PolyglotJSONValue]?
    public let previewSlotChildren: [String: [PolyglotPanelNode]]?

    public init(
        kind: String,
        displayName: String,
        category: String,
        summary: String? = nil,
        templatePath: String,
        previewProps: [String: PolyglotJSONValue]? = nil,
        previewSlotChildren: [String: [PolyglotPanelNode]]? = nil
    ) {
        self.kind = kind
        self.displayName = displayName
        self.category = category
        self.summary = summary
        self.templatePath = templatePath
        self.previewProps = previewProps
        self.previewSlotChildren = previewSlotChildren
    }
}

/// Optional Tier B confined out-of-process NDJSON worker declaration (`workshop-genui-worker@1`).
public struct GenerativeUIWorkerDescriptor: Sendable, Equatable, Codable {
    public let protocolSchema: String
    public let executablePath: String
    public let componentKinds: [String]
    public let maxMemoryMiB: Int?
    public let maxCPUPercent: Int?
    public let idleTimeoutSeconds: Int?

    public init(
        protocolSchema: String = GenerativeUIPackContractID.workerProtocolSchema,
        executablePath: String,
        componentKinds: [String],
        maxMemoryMiB: Int? = nil,
        maxCPUPercent: Int? = nil,
        idleTimeoutSeconds: Int? = nil
    ) {
        self.protocolSchema = protocolSchema
        self.executablePath = executablePath
        self.componentKinds = componentKinds
        self.maxMemoryMiB = maxMemoryMiB
        self.maxCPUPercent = maxCPUPercent
        self.idleTimeoutSeconds = idleTimeoutSeconds
    }

    private enum CodingKeys: String, CodingKey {
        case protocolSchema = "protocol"
        case executablePath
        case componentKinds
        case maxMemoryMiB
        case maxCPUPercent
        case idleTimeoutSeconds
    }
}

/// Opt-in host auto-projection matcher contributed by a Generative UI pack.
public struct GenerativeUIAutoProjectionRule: Identifiable, Sendable, Equatable, Codable {
    public let id: String
    public let matchSource: String
    public let templateKind: String
    public let priority: Int

    public init(
        id: String,
        matchSource: String,
        templateKind: String,
        priority: Int = 100
    ) {
        self.id = id
        self.matchSource = matchSource
        self.templateKind = templateKind
        self.priority = priority
    }

    private enum CodingKeys: String, CodingKey {
        case id, matchSource, templateKind, priority
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(String.self, forKey: .id)
        self.matchSource = try container.decode(String.self, forKey: .matchSource)
        self.templateKind = try container.decode(String.self, forKey: .templateKind)
        self.priority = try container.decodeIfPresent(Int.self, forKey: .priority) ?? 100
    }
}

/// Typed validation errors returned when a `GenerativeUIPackManifest` violates namespace,
/// collision, tier, or filesystem confinement invariants.
public enum GenerativeUIPackValidationError: Error, Equatable, Sendable, LocalizedError {
    case unsupportedSchema(String)
    case invalidPackID(String)
    case invalidVersion(String)
    case invalidComponentPrefix(String)
    case reservedHelmsNamespace(String)
    case templateKindNamespaceMismatch(kind: String, expectedPrefix: String)
    case collidesWithBuiltInComponentKind(String)
    case duplicateComponentKind(String)
    case unsafeTemplatePath(kind: String, path: String)
    case dataOnlyPackDeclaresWorker
    case invalidWorkerProtocol(String)
    case unsafeWorkerExecutablePath(String)
    case invalidAutoProjectionTarget(ruleID: String, templateKind: String)
    case emptyComponentCatalog
    case limitExceeded(field: String, count: Int, limit: Int)

    public var errorDescription: String? {
        switch self {
        case .unsupportedSchema(let schema):
            return "Unsupported Generative UI pack schema '\(schema)'; expected '\(GenerativeUIPackContractID.packManifestSchema)'."
        case .invalidPackID(let id):
            return "Invalid Generative UI packID '\(id)'."
        case .invalidVersion(let version):
            return "Invalid Generative UI pack version '\(version)'."
        case .invalidComponentPrefix(let prefix):
            return "Invalid componentPrefix '\(prefix)'; expected '<vendor>.<pack>' matching ^[a-z][a-z0-9-]*\\.[a-z][a-z0-9-]*$."
        case .reservedHelmsNamespace(let prefix):
            return "Component prefix '\(prefix)' uses the reserved 'helms.' namespace, which is restricted to system and internal plugins."
        case .templateKindNamespaceMismatch(let kind, let expectedPrefix):
            return "Component kind '\(kind)' must start with '\(expectedPrefix)'."
        case .collidesWithBuiltInComponentKind(let kind):
            return "Component kind '\(kind)' collides with a built-in WorkshopPanelsV4 component kind."
        case .duplicateComponentKind(let kind):
            return "Duplicate component kind '\(kind)' declared in pack manifest."
        case .unsafeTemplatePath(let kind, let path):
            return "Template '\(kind)' declares unsafe templatePath '\(path)'; must stay within 'Resources/templates/' and end in '.openui.json'."
        case .dataOnlyPackDeclaresWorker:
            return "Tier A dataOnly packs cannot declare an executable worker."
        case .invalidWorkerProtocol(let proto):
            return "Unsupported worker protocol '\(proto)'; expected '\(GenerativeUIPackContractID.workerProtocolSchema)'."
        case .unsafeWorkerExecutablePath(let path):
            return "Worker declares unsafe executablePath '\(path)'."
        case .invalidAutoProjectionTarget(let ruleID, let templateKind):
            return "Auto-projection rule '\(ruleID)' references undeclared component kind '\(templateKind)'."
        case .emptyComponentCatalog:
            return "Generative UI pack must declare at least one template or worker component kind."
        case .limitExceeded(let field, let count, let limit):
            return "Manifest field '\(field)' count \(count) exceeds hard limit \(limit)."
        }
    }
}

/// Strictly typed `workshop-generative-ui-pack@1` sidecar manifest (`Resources/generative-ui-pack.json`).
public struct GenerativeUIPackManifest: Sendable, Equatable, Codable {
    public static let maxTemplates = 64
    public static let maxWorkerComponentKinds = 64
    public static let maxAutoProjections = 32
    public static let maxSkills = 16

    public let schema: String
    public let packID: String
    public let version: String
    public let componentPrefix: String
    public let tier: GenerativeUIPackTier
    public let templates: [GenerativeUITemplateEntry]
    public let worker: GenerativeUIWorkerDescriptor?
    public let autoProjections: [GenerativeUIAutoProjectionRule]?
    public let skills: [String]?

    public init(
        schema: String = GenerativeUIPackContractID.packManifestSchema,
        packID: String,
        version: String,
        componentPrefix: String,
        tier: GenerativeUIPackTier = .dataOnly,
        templates: [GenerativeUITemplateEntry],
        worker: GenerativeUIWorkerDescriptor? = nil,
        autoProjections: [GenerativeUIAutoProjectionRule]? = nil,
        skills: [String]? = nil
    ) {
        self.schema = schema
        self.packID = packID
        self.version = version
        self.componentPrefix = componentPrefix
        self.tier = tier
        self.templates = templates
        self.worker = worker
        self.autoProjections = autoProjections
        self.skills = skills
    }

    /// Enforces `^[a-z][a-z0-9-]*\.[a-z][a-z0-9-]*$` in O(n) without regex backtracking.
    public static func isValidComponentPrefix(_ prefix: String) -> Bool {
        guard prefix.utf8.count <= 96 else { return false }
        let segments = prefix.split(separator: ".", omittingEmptySubsequences: false)
        guard segments.count == 2 else { return false }
        for segment in segments {
            guard !segment.isEmpty, segment.count <= 48 else { return false }
            var iterator = segment.unicodeScalars.makeIterator()
            guard let first = iterator.next(), first >= "a" && first <= "z" else {
                return false
            }
            while let scalar = iterator.next() {
                let isLower = scalar >= "a" && scalar <= "z"
                let isDigit = scalar >= "0" && scalar <= "9"
                let isHyphen = scalar == "-"
                if !(isLower || isDigit || isHyphen) {
                    return false
                }
            }
        }
        return true
    }

    /// Enforces a safe relative path strictly inside `Resources/templates/` ending in `.openui.json`.
    public static func isValidTemplatePath(_ path: String) -> Bool {
        guard !path.isEmpty, path.utf8.count <= 240 else { return false }
        guard !path.hasPrefix("/"), !path.hasPrefix("\\") else { return false }
        guard !path.contains("\\"), !path.contains("\0") else { return false }
        guard path.hasPrefix(GenerativeUIPackContractID.templateDirectoryPrefix),
              path.hasSuffix(GenerativeUIPackContractID.templateFileSuffix) else {
            return false
        }
        let segments = path.split(separator: "/", omittingEmptySubsequences: false)
        for segment in segments {
            if segment.isEmpty || segment == "." || segment == ".." {
                return false
            }
        }
        // Reject empty stem such as "Resources/templates/.openui.json".
        guard let fileName = segments.last else { return false }
        let stemCount = fileName.count - GenerativeUIPackContractID.templateFileSuffix.count
        guard stemCount >= 1 else { return false }
        for scalar in path.unicodeScalars {
            let ok = (scalar >= "a" && scalar <= "z")
                || (scalar >= "A" && scalar <= "Z")
                || (scalar >= "0" && scalar <= "9")
                || scalar == "." || scalar == "_" || scalar == "-" || scalar == "/"
            if !ok { return false }
        }
        return true
    }

    private static func isSafeRelativeWorkerPath(_ path: String) -> Bool {
        guard !path.isEmpty, path.utf8.count <= 240 else { return false }
        guard !path.hasPrefix("/"), !path.hasPrefix("\\") else { return false }
        guard !path.contains("\\"), !path.contains("\0") else { return false }
        let segments = path.split(separator: "/", omittingEmptySubsequences: false)
        guard !segments.isEmpty else { return false }
        for segment in segments {
            if segment.isEmpty || segment == "." || segment == ".." {
                return false
            }
        }
        return true
    }

    private static func isValidIdentifierToken(_ value: String, maxLength: Int) -> Bool {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed == value, trimmed.utf8.count <= maxLength else {
            return false
        }
        for scalar in trimmed.unicodeScalars {
            let ok = (scalar >= "a" && scalar <= "z")
                || (scalar >= "A" && scalar <= "Z")
                || (scalar >= "0" && scalar <= "9")
                || scalar == "." || scalar == "_" || scalar == "-" || scalar == "+"
            if !ok { return false }
        }
        return true
    }

    private static var builtInComponentKindsLowered: Set<String> {
        Set(PolyglotPanelComponentKind.allCases.map { $0.rawValue.lowercased() })
    }

    /// Validates all schema, namespace, built-in collision, path, and tier constraints.
    public func validationErrors(trustTier: GenerativeUIPackTrustTier = .externalPublic) -> [GenerativeUIPackValidationError] {
        var errors: [GenerativeUIPackValidationError] = []

        if schema != GenerativeUIPackContractID.packManifestSchema {
            errors.append(.unsupportedSchema(schema))
        }
        if !Self.isValidIdentifierToken(packID, maxLength: 128) {
            errors.append(.invalidPackID(packID))
        }
        if !Self.isValidIdentifierToken(version, maxLength: 64) {
            errors.append(.invalidVersion(version))
        }

        let prefixValid = Self.isValidComponentPrefix(componentPrefix)
        if !prefixValid {
            errors.append(.invalidComponentPrefix(componentPrefix))
        } else if componentPrefix.hasPrefix("helms.") && !trustTier.isFirstParty {
            errors.append(.reservedHelmsNamespace(componentPrefix))
        }

        if templates.count > Self.maxTemplates {
            errors.append(.limitExceeded(field: "templates", count: templates.count, limit: Self.maxTemplates))
        }
        if let autoProjections, autoProjections.count > Self.maxAutoProjections {
            errors.append(.limitExceeded(field: "autoProjections", count: autoProjections.count, limit: Self.maxAutoProjections))
        }
        if let skills, skills.count > Self.maxSkills {
            errors.append(.limitExceeded(field: "skills", count: skills.count, limit: Self.maxSkills))
        }

        let builtInLowered = Self.builtInComponentKindsLowered
        let requiredPrefix = componentPrefix + "."
        var declaredKinds = Set<String>()

        for entry in templates {
            if builtInLowered.contains(entry.kind.lowercased()) {
                errors.append(.collidesWithBuiltInComponentKind(entry.kind))
            } else if prefixValid {
                let suffix = entry.kind.hasPrefix(requiredPrefix) ? String(entry.kind.dropFirst(requiredPrefix.count)) : ""
                if !entry.kind.hasPrefix(requiredPrefix) || !Self.isValidIdentifierToken(suffix, maxLength: 80) {
                    errors.append(.templateKindNamespaceMismatch(kind: entry.kind, expectedPrefix: requiredPrefix))
                }
            }
            if !declaredKinds.insert(entry.kind).inserted {
                errors.append(.duplicateComponentKind(entry.kind))
            }
            if !Self.isValidTemplatePath(entry.templatePath) {
                errors.append(.unsafeTemplatePath(kind: entry.kind, path: entry.templatePath))
            }
        }

        switch tier {
        case .dataOnly:
            if worker != nil {
                errors.append(.dataOnlyPackDeclaresWorker)
            }
        case .executable:
            if let worker {
                if worker.protocolSchema != GenerativeUIPackContractID.workerProtocolSchema {
                    errors.append(.invalidWorkerProtocol(worker.protocolSchema))
                }
                if !Self.isSafeRelativeWorkerPath(worker.executablePath) {
                    errors.append(.unsafeWorkerExecutablePath(worker.executablePath))
                }
                if worker.componentKinds.count > Self.maxWorkerComponentKinds {
                    errors.append(.limitExceeded(field: "worker.componentKinds", count: worker.componentKinds.count, limit: Self.maxWorkerComponentKinds))
                }
                for kind in worker.componentKinds {
                    if builtInLowered.contains(kind.lowercased()) {
                        errors.append(.collidesWithBuiltInComponentKind(kind))
                    } else if prefixValid {
                        let suffix = kind.hasPrefix(requiredPrefix) ? String(kind.dropFirst(requiredPrefix.count)) : ""
                        if !kind.hasPrefix(requiredPrefix) || !Self.isValidIdentifierToken(suffix, maxLength: 80) {
                            errors.append(.templateKindNamespaceMismatch(kind: kind, expectedPrefix: requiredPrefix))
                        }
                    }
                    if !declaredKinds.insert(kind).inserted {
                        errors.append(.duplicateComponentKind(kind))
                    }
                }
            }
        }

        if declaredKinds.isEmpty {
            errors.append(.emptyComponentCatalog)
        }

        if let autoProjections {
            for rule in autoProjections where !declaredKinds.contains(rule.templateKind) {
                errors.append(.invalidAutoProjectionTarget(ruleID: rule.id, templateKind: rule.templateKind))
            }
        }

        return errors
    }

    /// Throws the first `GenerativeUIPackValidationError` if validation fails.
    public func validate(trustTier: GenerativeUIPackTrustTier = .externalPublic) throws {
        if let first = validationErrors(trustTier: trustTier).first {
            throw first
        }
    }
}
