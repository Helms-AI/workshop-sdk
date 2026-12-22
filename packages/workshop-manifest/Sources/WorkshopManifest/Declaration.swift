import Foundation

enum DeclarationRules {
    /// Literal package members only. Extraction must separately verify symlinks and real paths.
    static func isSafePath(_ value: String) -> Bool {
        guard (1...1024).contains(value.utf8.count) else { return false }
        return value.split(separator: "/", omittingEmptySubsequences: false).allSatisfy { part in
            // Windows device names remain reserved even under a directory or with an extension.
            guard (1...255).contains(part.utf8.count), part.first != ".", part.last != "." else { return false }
            let stem = part.prefix(while: { $0 != "." }).lowercased()
            guard stem.wholeMatch(of: /con|prn|aux|nul|com[1-9]|lpt[1-9]/) == nil else { return false }
            return part.utf8.allSatisfy { byte in
                (65...90).contains(byte) || (97...122).contains(byte) || (48...57).contains(byte)
                    || byte == 45 || byte == 46 || byte == 95
            }
        }
    }
}

/// Validation failures surfaced before a declaration may be signed or installed.
public enum DeclarationError: Error, Equatable, Sendable {
    case unsupportedSchema, invalidIdentity, invalidRelease, invalidCompatibility, invalidSDK
    case ambiguousOwnership, invalidStage, invalidSlot, invalidAction, invalidCommand, invalidShortcut
    case invalidResource, invalidStorage, invalidPermission, invalidDataUse, invalidPath, migrationConflict
}

/// A requested data partition, always bounded by the installation.
public enum AccessScope: String, Codable, Sendable {
    case installation, project, worktree, account, session
}

/// Exact SDK provenance. The host compares the digest with a trusted interface catalog.
public struct SDKRelease: Codable, Equatable, Sendable {
    public let version: String
    public let abiEpoch: Int
    public let interfaceSHA256: String

    public init(version: String, abiEpoch: Int, interfaceSHA256: String) {
        self.version = version
        self.abiEpoch = abiEpoch
        self.interfaceSHA256 = interfaceSHA256
    }
}

/// A top-level workbench contribution. A shortcut hint remains subject to host conflict checks.
public struct Stage: Codable, Equatable, Sendable {
    public let id: String
    public let pluginID: String
    public let title: String
    public let iconSystemName: String
    public let breadcrumbLabel: String
    public let shortcutKey: String?

    public init(
        id: String,
        pluginID: String,
        title: String,
        iconSystemName: String,
        breadcrumbLabel: String,
        shortcutKey: String? = nil
    ) {
        self.id = id
        self.pluginID = pluginID
        self.title = title
        self.iconSystemName = iconSystemName
        self.breadcrumbLabel = breadcrumbLabel
        self.shortcutKey = shortcutKey
    }
}

/// A nested contribution whose parent is a stage or another slot in this plugin.
public struct Slot: Codable, Equatable, Sendable {
    public let id: String
    public let parentID: String

    public init(id: String, parentID: String) {
        self.id = id
        self.parentID = parentID
    }
}

/// A named command the host may route after authorization.
public struct Action: Codable, Equatable, Sendable {
    public let id: String
    public let title: String

    public init(id: String, title: String) {
        self.id = id
        self.title = title
    }
}

/// A menu item referring to a declared action.
public struct Menu: Codable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let actionID: String

    public init(id: String, title: String, actionID: String) {
        self.id = id
        self.title = title
        self.actionID = actionID
    }
}

/// The kind of value the host should present and validate.
public struct Setting: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case toggle, text, integer
    }

    public let id: String
    public let title: String
    public let kind: Kind

    public init(id: String, title: String, kind: Kind) {
        self.id = id
        self.title = title
        self.kind = kind
    }
}

/// A project chat command mapped to a declared action.
public struct SlashCommand: Codable, Equatable, Sendable {
    public let command: String
    public let pluginID: String
    public let summary: String
    public let actionID: String

    public init(command: String, pluginID: String, summary: String, actionID: String) {
        self.command = command
        self.pluginID = pluginID
        self.summary = summary
        self.actionID = actionID
    }
}

/// A chord bound to a declared action, subject to host conflict checks.
public struct Shortcut: Codable, Equatable, Sendable {
    public let id: String
    public let keys: String
    public let actionID: String

    public init(id: String, keys: String, actionID: String) {
        self.id = id
        self.keys = keys
        self.actionID = actionID
    }
}

/// A data-only theme file relative to the plugin root.
public struct Theme: Codable, Equatable, Sendable {
    public let id: String
    public let path: String

    public init(id: String, path: String) {
        self.id = id
        self.path = path
    }
}

/// Explicit ownership and references for a single plugin’s workbench contributions.
public struct Contributions: Codable, Equatable, Sendable {
    public let stages: [Stage]
    public let slots: [Slot]
    public let actions: [Action]
    public let menus: [Menu]
    public let settings: [Setting]
    public let slashCommands: [SlashCommand]
    public let shortcuts: [Shortcut]
    public let themes: [Theme]

    public init(
        stages: [Stage] = [],
        slots: [Slot] = [],
        actions: [Action] = [],
        menus: [Menu] = [],
        settings: [Setting] = [],
        slashCommands: [SlashCommand] = [],
        shortcuts: [Shortcut] = [],
        themes: [Theme] = []
    ) {
        self.stages = stages
        self.slots = slots
        self.actions = actions
        self.menus = menus
        self.settings = settings
        self.slashCommands = slashCommands
        self.shortcuts = shortcuts
        self.themes = themes
    }
}

/// Versioned schema for a host-partitioned store, relative to the plugin root.
public struct StorageSchema: Codable, Equatable, Sendable {
    public let id: String
    public let version: Int
    public let scope: AccessScope
    public let schemaPath: String

    public init(id: String, version: Int, scope: AccessScope, schemaPath: String) {
        self.id = id
        self.version = version
        self.scope = scope
        self.schemaPath = schemaPath
    }
}

/// Requested limits. The host may enforce stricter limits.
public struct ResourceBudget: Codable, Equatable, Sendable {
    public let memoryMiB: Int
    public let maxProcesses: Int
    public let timeoutSeconds: Int

    public init(memoryMiB: Int, maxProcesses: Int, timeoutSeconds: Int) {
        self.memoryMiB = memoryMiB
        self.maxProcesses = maxProcesses
        self.timeoutSeconds = timeoutSeconds
    }
}

/// Requested access, never an effective grant.
public struct PermissionRequest: Codable, Equatable, Sendable {
    public let id: String
    public let operation: String
    public let scope: AccessScope
    public let reason: String

    public init(id: String, operation: String, scope: AccessScope, reason: String) {
        self.id = id
        self.operation = operation
        self.scope = scope
        self.reason = reason
    }
}

/// A purpose and retention policy tied to an explicit permission request.
public struct DataUse: Codable, Equatable, Sendable {
    public enum Category: String, Codable, Sendable {
        case projectContent, account, diagnostics, userInput, configuration
    }

    public enum Retention: String, Codable, Sendable {
        case transient, session, untilRemoval
    }

    public let category: Category
    public let purpose: String
    public let retention: Retention
    public let permissionID: String

    public init(category: Category, purpose: String, retention: Retention, permissionID: String) {
        self.category = category
        self.purpose = purpose
        self.retention = retention
        self.permissionID = permissionID
    }
}

/// Data handling requests for host-managed lifecycle transitions.
public struct Lifecycle: Codable, Equatable, Sendable {
    public enum Disable: String, Codable, Sendable {
        case retain, clearCache
    }

    public enum Uninstall: String, Codable, Sendable {
        case retain, confirmPurge
    }

    public enum Update: String, Codable, Sendable {
        case migrate, preserve
    }

    public enum Rollback: String, Codable, Sendable {
        case restoreSnapshot, preserve
    }

    public let onDisable: Disable
    public let onUninstall: Uninstall
    public let onUpdate: Update
    public let rollback: Rollback

    public init(onDisable: Disable, onUninstall: Uninstall, onUpdate: Update, rollback: Rollback) {
        self.onDisable = onDisable
        self.onUninstall = onUninstall
        self.onUpdate = onUpdate
        self.rollback = rollback
    }
}

/// Untrusted Workshop v2 declaration. Use PluginDeclaration.read(_:) for the strict wire boundary.
public struct PluginDeclaration: Codable, Equatable, Sendable {
    public static let schemaID = "workshop-plugin@2"
    /// The only accepted location of the licence notices, at the archive root.
    public static let thirdPartyNoticesPath = "THIRD_PARTY_NOTICES"
    /// The only accepted location of the Assistant's setup guide, at the archive root.
    public static let assistantGuidePath = "ASSISTANT_GUIDE.md"
    /// The most bytes an Assistant guide may hold.
    public static let assistantGuideLimit = 16 * 1024

    public let schema: String
    public let id: String
    public let publisherID: String
    public let organizationID: String
    public let name: String
    public let summary: String
    public let version: String
    public let channel: String
    public let license: String
    /// Names the archive member that holds third-party licence notices. Releases without it keep their exact bytes.
    public let thirdPartyNotices: String?
    /// Names the archive member with advice for the host's Assistant. It never grants a permission or approves an
    /// action. Releases without it keep their exact bytes.
    public let assistantGuide: String?
    public let repositoryURL: String
    public let sourceRevision: String
    public let workshopRange: String
    public let sdk: SDKRelease
    public let platforms: [String]
    public let architectures: [String]
    public let discovery: Discovery
    public let contributions: Contributions
    public let storage: [StorageSchema]
    public let resources: ResourceBudget
    public let permissions: [PermissionRequest]
    public let dataUse: [DataUse]
    public let lifecycle: Lifecycle

    public init(
        schema: String = Self.schemaID,
        id: String,
        publisherID: String,
        organizationID: String,
        name: String,
        summary: String,
        version: String,
        channel: String,
        license: String,
        repositoryURL: String,
        sourceRevision: String,
        workshopRange: String,
        sdk: SDKRelease,
        platforms: [String],
        architectures: [String],
        discovery: Discovery,
        contributions: Contributions,
        storage: [StorageSchema],
        resources: ResourceBudget,
        permissions: [PermissionRequest],
        dataUse: [DataUse],
        lifecycle: Lifecycle
    ) {
        self.init(
            schema: schema,
            id: id,
            publisherID: publisherID,
            organizationID: organizationID,
            name: name,
            summary: summary,
            version: version,
            channel: channel,
            license: license,
            repositoryURL: repositoryURL,
            sourceRevision: sourceRevision,
            workshopRange: workshopRange,
            sdk: sdk,
            platforms: platforms,
            architectures: architectures,
            discovery: discovery,
            contributions: contributions,
            storage: storage,
            resources: resources,
            permissions: permissions,
            dataUse: dataUse,
            lifecycle: lifecycle,
            thirdPartyNotices: nil
        )
    }

    public init(
        schema: String = Self.schemaID,
        id: String,
        publisherID: String,
        organizationID: String,
        name: String,
        summary: String,
        version: String,
        channel: String,
        license: String,
        repositoryURL: String,
        sourceRevision: String,
        workshopRange: String,
        sdk: SDKRelease,
        platforms: [String],
        architectures: [String],
        discovery: Discovery,
        contributions: Contributions,
        storage: [StorageSchema],
        resources: ResourceBudget,
        permissions: [PermissionRequest],
        dataUse: [DataUse],
        lifecycle: Lifecycle,
        thirdPartyNotices: String?
    ) {
        self.init(
            schema: schema,
            id: id,
            publisherID: publisherID,
            organizationID: organizationID,
            name: name,
            summary: summary,
            version: version,
            channel: channel,
            license: license,
            repositoryURL: repositoryURL,
            sourceRevision: sourceRevision,
            workshopRange: workshopRange,
            sdk: sdk,
            platforms: platforms,
            architectures: architectures,
            discovery: discovery,
            contributions: contributions,
            storage: storage,
            resources: resources,
            permissions: permissions,
            dataUse: dataUse,
            lifecycle: lifecycle,
            thirdPartyNotices: thirdPartyNotices,
            assistantGuide: nil
        )
    }

    public init(
        schema: String = Self.schemaID,
        id: String,
        publisherID: String,
        organizationID: String,
        name: String,
        summary: String,
        version: String,
        channel: String,
        license: String,
        repositoryURL: String,
        sourceRevision: String,
        workshopRange: String,
        sdk: SDKRelease,
        platforms: [String],
        architectures: [String],
        discovery: Discovery,
        contributions: Contributions,
        storage: [StorageSchema],
        resources: ResourceBudget,
        permissions: [PermissionRequest],
        dataUse: [DataUse],
        lifecycle: Lifecycle,
        thirdPartyNotices: String?,
        assistantGuide: String?
    ) {
        self.schema = schema
        self.id = id
        self.publisherID = publisherID
        self.organizationID = organizationID
        self.name = name
        self.summary = summary
        self.version = version
        self.channel = channel
        self.license = license
        self.thirdPartyNotices = thirdPartyNotices
        self.assistantGuide = assistantGuide
        self.repositoryURL = repositoryURL
        self.sourceRevision = sourceRevision
        self.workshopRange = workshopRange
        self.sdk = sdk
        self.platforms = platforms
        self.architectures = architectures
        self.discovery = discovery
        self.contributions = contributions
        self.storage = storage
        self.resources = resources
        self.permissions = permissions
        self.dataUse = dataUse
        self.lifecycle = lifecycle
    }
}

extension DeclarationRules {
    static func isIdentifier(_ value: String) -> Bool {
        value.utf8.count <= 255
            && value.wholeMatch(of: /[A-Za-z0-9][A-Za-z0-9_-]*(?:\.[A-Za-z0-9][A-Za-z0-9_-]*)*/) != nil
    }

    static func hasText(_ value: String) -> Bool {
        !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && value.rangeOfCharacter(from: .controlCharacters) == nil
    }

    static func isRepository(_ value: String) -> Bool {
        guard let url = URLComponents(string: value, encodingInvalidCharacters: false),
            url.scheme == "https", let host = url.host, !host.isEmpty, url.user == nil, url.password == nil,
            url.query == nil, url.fragment == nil, url.percentEncodedPath.hasPrefix("/")
        else { return false }
        return isSafePath(String(url.percentEncodedPath.dropFirst()))
    }

    static func supports(_ values: [String], allowed: Set<String>) -> Bool {
        !values.isEmpty && values.count == Set(values).count && Set(values).isSubset(of: allowed)
    }
}

extension PluginDeclaration {
    /// Validate the complete declaration before projection. A declaration cannot assert host trust.
    public func validate() throws {
        guard schema == Self.schemaID else { throw DeclarationError.unsupportedSchema }
        guard id.contains("."), [id, publisherID, organizationID].allSatisfy(DeclarationRules.isIdentifier),
            [name, summary, license].allSatisfy(DeclarationRules.hasText)
        else { throw DeclarationError.invalidIdentity }
        guard ReleaseVersion.isExact(version), DeclarationRules.isIdentifier(channel),
            DeclarationRules.isRepository(repositoryURL),
            sourceRevision.wholeMatch(of: /[0-9a-f]{40}(?:[0-9a-f]{24})?/) != nil,
            sourceRevision.contains(where: { $0 != "0" })
        else { throw DeclarationError.invalidRelease }
        guard ReleaseVersion.isRange(workshopRange),
            DeclarationRules.supports(platforms, allowed: ["macOS", "linux", "windows"]),
            DeclarationRules.supports(architectures, allowed: ["arm64", "x86_64"])
        else { throw DeclarationError.invalidCompatibility }
        guard ReleaseVersion.isExact(sdk.version), sdk.abiEpoch > 0,
            sdk.interfaceSHA256.wholeMatch(of: /[0-9a-f]{64}/) != nil
        else { throw DeclarationError.invalidSDK }
        try discovery.validate()
        try validateOwnership()
        try contributions.validate(owner: id)
        try validateResources()
    }

    private func validateOwnership() throws(DeclarationError) {
        let ui = contributions
        let groups = [
            ui.stages.map(\.id), ui.slots.map(\.id), ui.actions.map(\.id), ui.menus.map(\.id),
            ui.settings.map(\.id), ui.shortcuts.map(\.id), ui.themes.map(\.id),
            storage.map(\.id), permissions.map(\.id),
        ]
        var ids = Set(discovery.offers.map(\.id))
        for member in groups.joined() {
            guard member.hasPrefix(id + "."), DeclarationRules.isIdentifier(member),
                ids.insert(member).inserted
            else { throw .ambiguousOwnership }
        }
    }

    /// Reads an Assistant guide as plain UTF-8 text. It refuses blank text, more than `assistantGuideLimit` bytes, and
    /// control, invisible or bidirectional characters other than line breaks and tabs.
    public static func readAssistantGuide(_ data: Data) throws(DeclarationError) -> String {
        guard data.count <= assistantGuideLimit, let text = String(data: data, encoding: .utf8),
            !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            !text.unicodeScalars.contains(where: {
                $0.properties.isBidiControl
                    || (CharacterSet.controlCharacters.contains($0) && $0 != "\n" && $0 != "\t")
            })
        else { throw .invalidResource }
        return text
    }

    private func validateResources() throws(DeclarationError) {
        guard resources.memoryMiB > 0, resources.maxProcesses >= 0, resources.timeoutSeconds > 0
        else { throw .invalidResource }
        guard storage.allSatisfy({ $0.version > 0 }) else { throw .invalidStorage }
        // Multiple contracts can share a provider. Data files must never alias executables.
        let executables = Set(discovery.offers.compactMap(\.entrypoint))
        var paths = Set(executables.map { $0.lowercased() })
        guard paths.count == executables.count else { throw .invalidPath }
        if let notices = thirdPartyNotices {
            guard notices == Self.thirdPartyNoticesPath, paths.insert(notices.lowercased()).inserted
            else { throw .invalidPath }
        }
        if let guide = assistantGuide {
            guard guide == Self.assistantGuidePath, paths.insert(guide.lowercased()).inserted
            else { throw .invalidPath }
        }
        for path in storage.map(\.schemaPath) + contributions.themes.map(\.path) {
            guard DeclarationRules.isSafePath(path), paths.insert(path.lowercased()).inserted
            else { throw .invalidPath }
        }
        for path in paths {
            for index in path.indices where path[index] == "/" {
                guard !paths.contains(String(path[..<index])) else { throw .invalidPath }
            }
        }
        guard
            permissions.allSatisfy({
                DeclarationRules.isIdentifier($0.operation) && DeclarationRules.hasText($0.reason)
            })
        else { throw .invalidPermission }
        let requests = Set(permissions.map(\.id))
        guard
            dataUse.allSatisfy({
                requests.contains($0.permissionID) && DeclarationRules.hasText($0.purpose)
            })
        else { throw .invalidDataUse }
    }
}

extension Contributions {
    fileprivate func validate(owner: String) throws(DeclarationError) {
        var hints: Set<String> = []
        for stage in stages {
            guard stage.pluginID == owner,
                [stage.title, stage.iconSystemName, stage.breadcrumbLabel].allSatisfy(DeclarationRules.hasText)
            else { throw .invalidStage }
            if let key = stage.shortcutKey {
                guard key.wholeMatch(of: /[a-z0-9]/) != nil, hints.insert(key).inserted
                else { throw .invalidShortcut }
            }
        }
        try validateSlotTree()
        let commands = Set(actions.map(\.id))
        guard actions.allSatisfy({ DeclarationRules.hasText($0.title) }),
            menus.allSatisfy({ commands.contains($0.actionID) && DeclarationRules.hasText($0.title) }),
            settings.allSatisfy({ DeclarationRules.hasText($0.title) })
        else { throw .invalidAction }
        var names: Set<String> = []
        for slash in slashCommands {
            guard slash.pluginID == owner, commands.contains(slash.actionID),
                slash.command.wholeMatch(of: #/\/[a-z][a-z0-9_-]*/#) != nil,
                names.insert(slash.command).inserted, DeclarationRules.hasText(slash.summary)
            else { throw .invalidCommand }
        }
        var chords: Set<String> = []
        for shortcut in shortcuts {
            guard commands.contains(shortcut.actionID), let chord = shortcut.canonicalChord,
                chords.insert(chord).inserted
            else { throw .invalidShortcut }
        }
    }

    /// Walk each unresolved branch once. Slots can precede parents in the wire array.
    private func validateSlotTree() throws(DeclarationError) {
        var rooted = Set(stages.map(\.id))
        var parents: [String: String] = [:]
        for slot in slots { parents[slot.id] = slot.parentID }
        for slot in slots where !rooted.contains(slot.id) {
            var branch: Set<String> = []
            var current = slot.id
            while !rooted.contains(current) {
                guard branch.insert(current).inserted, let parent = parents[current]
                else { throw .invalidSlot }
                current = parent
            }
            rooted.formUnion(branch)
        }
    }
}

extension Shortcut {
    fileprivate var canonicalChord: String? {
        let components = keys.split(separator: "+", omittingEmptySubsequences: false)
        let modifiers = components.dropLast()
        guard let key = components.last, key.wholeMatch(of: /[a-z0-9]/) != nil,
            DeclarationRules.supports(
                modifiers.map(String.init), allowed: ["command", "option", "shift", "control"])
        else { return nil }
        return modifiers.sorted().joined(separator: "+") + "+" + key
    }
}

/// The complete v1 wire shape, independent of host or plugin implementation packages.
private struct LegacyDeclaration: Codable, Equatable {
    struct Stamp: Codable, Equatable {
        let sdkVersion: String
        let sdkAbiEpoch: Int
        let sdkInterfaceSHA256: String
        let minWorkshopVersion: String
    }

    struct Provided: Codable, Equatable {
        let contract: String
        let version: String
        let entrypoint: String?
    }

    struct Consumed: Codable, Equatable {
        let contract: String
        let versionRange: String
        let isRequired: Bool
        let degradedHint: String
    }

    struct Slash: Codable, Equatable {
        let command: String
        let pluginID: String
        let summary: String
    }

    let schema: String
    let id: String
    let name: String
    let version: String
    let summary: String
    let license: String
    let repositoryURL: String
    let buildStamp: Stamp
    let providedContracts: [Provided]
    let consumedContracts: [Consumed]
    let stages: [Stage]
    let slashCommands: [Slash]
}

extension PluginDeclaration {
    /// Migration requires independently supplied v2 metadata. Compare every v1 field,
    /// including provenance, UI ownership, provider paths and failure hints, before returning it.
    public static func migrate(from data: Data, supplement: Self) throws -> Self {
        let old = try ManifestJSON.decode(LegacyDeclaration.self, from: data)
        try supplement.validate()
        let minimum = old.buildStamp.minWorkshopVersion
        guard ReleaseVersion.isExact(minimum), supplement.workshopRange == ">=" + minimum,
            old == supplement.legacyProjection(minimum: minimum)
        else { throw DeclarationError.migrationConflict }
        return supplement
    }

    private func legacyProjection(minimum: String) -> LegacyDeclaration {
        LegacyDeclaration(
            schema: "workshop-plugin@1", id: id, name: name, version: version, summary: summary,
            license: license, repositoryURL: repositoryURL,
            buildStamp: .init(
                sdkVersion: sdk.version, sdkAbiEpoch: sdk.abiEpoch, sdkInterfaceSHA256: sdk.interfaceSHA256,
                minWorkshopVersion: minimum
            ),
            providedContracts: discovery.offers.map {
                .init(contract: $0.contract, version: $0.contractVersion, entrypoint: $0.entrypoint)
            },
            consumedContracts: discovery.consumers.map {
                .init(
                    contract: $0.contract, versionRange: $0.contractRange, isRequired: $0.required,
                    degradedHint: $0.degradedHint ?? ""
                )
            },
            stages: contributions.stages,
            slashCommands: contributions.slashCommands.map {
                .init(command: $0.command, pluginID: $0.pluginID, summary: $0.summary)
            }
        )
    }
}
