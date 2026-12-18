import Foundation

// These are data-only contracts: they describe a plugin, they never grant it anything.
// Only the protected host enforces grants and approvals.

/// Who ships and maintains a plugin. The tier decides defaults, never permissions.
public enum WorkshopPluginTier: String, Codable, CaseIterable, Sendable {
    /// Ships with Workshop and backs a protected host surface (projects, identity, agent bus).
    case system
    /// First-party and separately versioned.
    case internalPlugin = "internal"
    /// Installed by the user from a public repository.
    case externalPublic = "external"
}

/// Where a plugin is in its runtime lifecycle.
public enum WorkshopPluginLifecycleState: String, Codable, CaseIterable, Sendable {
    /// Registered and known to the host, but not contributing anything yet.
    case mounted
    /// Contributing stages and slash commands, and allowed to use its storage.
    case enabled
    /// Contributions withdrawn, work cancelled and approvals revoked. Config is kept.
    case disabled
    /// Disabled and its Workshop-owned config and cache partitions deleted.
    case purged
}

/// A versioned contract the plugin consumes, and how it degrades without it.
public struct WorkshopPluginCapabilityRequirement: Codable, Equatable, Hashable, Sendable {
    /// Published contract ID, for example `@helms-ai/notes-roadmap@1`.
    public let contract: String
    /// Semantic version range, for example `^1.0.0`.
    public let versionRange: String
    /// When true the plugin cannot enable without a provider for this contract.
    public let isRequired: Bool
    /// What the user sees when the provider is missing, outdated, offline or denied.
    public let degradedHint: String

    public init(contract: String, versionRange: String = "^1.0.0", isRequired: Bool = false, degradedHint: String = "") {
        self.contract = contract
        self.versionRange = versionRange
        self.isRequired = isRequired
        self.degradedHint = degradedHint
    }
}

/// A top-level stage the plugin adds to the single workbench window.
public struct WorkshopPluginStageContribution: Codable, Equatable, Hashable, Identifiable, Sendable {
    /// Stable stage ID, for example `example.notes.stage`.
    public let id: String
    /// Owning plugin ID, for example `example.notes`.
    public let pluginID: String
    /// Display title, for example `Notes`.
    public let title: String
    /// SF Symbol name, for example `safari`.
    public let iconSystemName: String
    public let breadcrumbLabel: String
    /// Optional single-key shortcut hint. The host resolves conflicts.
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

/// A slash command the plugin adds to the project chat composer.
public struct WorkshopPluginSlashCommandContribution: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var id: String { command }
    /// Command text including the slash, for example `/notes`.
    public let command: String
    public let pluginID: String
    public let summary: String

    public init(command: String, pluginID: String, summary: String) {
        self.command = command
        self.pluginID = pluginID
        self.summary = summary
    }
}

/// Everything the host needs to mount, enable, disable and purge one plugin.
public struct WorkshopPluginManifest: Codable, Equatable, Identifiable, Sendable {
    /// Reverse-DNS style plugin ID, for example `example.notes`.
    /// Allowed characters: letters, digits, `.`, `_` and `-`.
    public let id: String
    public let name: String
    public let version: String
    public let tier: WorkshopPluginTier
    /// Source repository, for example `https://example.org/plugins/notes`.
    public let repositoryURL: String?
    /// Contract IDs this plugin provides through Harness SPI.
    public let providedContracts: [String]
    public let consumedContracts: [WorkshopPluginCapabilityRequirement]
    public let stages: [WorkshopPluginStageContribution]
    public let slashCommands: [WorkshopPluginSlashCommandContribution]
    /// Version of the plugin's own config layout. The plugin migrates its own files.
    public let storageSchemaVersion: Int

    public init(
        id: String,
        name: String,
        version: String,
        tier: WorkshopPluginTier,
        repositoryURL: String? = nil,
        providedContracts: [String] = [],
        consumedContracts: [WorkshopPluginCapabilityRequirement] = [],
        stages: [WorkshopPluginStageContribution] = [],
        slashCommands: [WorkshopPluginSlashCommandContribution] = [],
        storageSchemaVersion: Int = 1
    ) {
        self.id = id
        self.name = name
        self.version = version
        self.tier = tier
        self.repositoryURL = repositoryURL
        self.providedContracts = providedContracts
        self.consumedContracts = consumedContracts
        self.stages = stages
        self.slashCommands = slashCommands
        self.storageSchemaVersion = storageSchemaVersion
    }
}

/// Plugin data that no installed plugin owns any more. Every list is sorted.
public struct OrphanPluginFootprintReport: Codable, Equatable, Sendable {
    /// Configuration folders with no installed owner.
    public let orphanedConfigPluginIDs: [String]
    /// Cache folders with no installed owner.
    public let orphanedCachePluginIDs: [String]
    /// `plugin.<id>.` state keys with no installed owner.
    public let orphanedStateKeys: [String]
    /// Harness SPI provider bindings whose plugin is no longer installed.
    public let orphanedSpiProviderIDs: [String]

    public var isEmpty: Bool {
        orphanedConfigPluginIDs.isEmpty && orphanedCachePluginIDs.isEmpty && orphanedStateKeys.isEmpty && orphanedSpiProviderIDs.isEmpty
    }

    public var totalCount: Int {
        orphanedConfigPluginIDs.count + orphanedCachePluginIDs.count + orphanedStateKeys.count + orphanedSpiProviderIDs.count
    }

    public init(
        orphanedConfigPluginIDs: [String] = [],
        orphanedCachePluginIDs: [String] = [],
        orphanedStateKeys: [String] = [],
        orphanedSpiProviderIDs: [String] = []
    ) {
        self.orphanedConfigPluginIDs = orphanedConfigPluginIDs
        self.orphanedCachePluginIDs = orphanedCachePluginIDs
        self.orphanedStateKeys = orphanedStateKeys
        self.orphanedSpiProviderIDs = orphanedSpiProviderIDs
    }
}
