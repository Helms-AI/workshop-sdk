import Foundation

// Compatibility checks on legacy manifests do not confer trust.

/// One versioned Harness SPI 0.2 contract exported by a plugin package.
public struct ProvidedSpiContractSpec: Codable, Equatable, Hashable, Sendable {
    /// Published contract ID including channel, for example `@example/notes@1`.
    public let contract: String
    /// Full 3-part SemVer matching the contract's channel, for example `1.0.0`.
    public let version: String
    /// Optional provider executable or module path relative to the package root.
    public let entrypoint: String?

    public init(contract: String, version: String, entrypoint: String? = nil) {
        self.contract = contract
        self.version = version
        self.entrypoint = entrypoint
    }
}

/// Build identity claimed by a legacy manifest. Verify it independently.
public struct WorkshopPluginBuildStamp: Codable, Equatable, Hashable, Sendable {
    public static let currentSdkVersion = WorkshopSDKRelease.version
    public static let currentSdkAbiEpoch = WorkshopSDKRelease.abiEpoch

    public let sdkVersion: String
    public let sdkAbiEpoch: Int
    public let sdkInterfaceSHA256: String
    public let minWorkshopVersion: String

    public init(
        sdkVersion: String = Self.currentSdkVersion,
        sdkAbiEpoch: Int = Self.currentSdkAbiEpoch,
        sdkInterfaceSHA256: String = WorkshopSDKRelease.interfaceDigest,
        minWorkshopVersion: String = "0.1.0"
    ) {
        self.sdkVersion = sdkVersion
        self.sdkAbiEpoch = sdkAbiEpoch
        self.sdkInterfaceSHA256 = sdkInterfaceSHA256
        self.minWorkshopVersion = minWorkshopVersion
    }
}

/// Portable package manifest (`workshop-plugin.json`) parsed before install or upgrade.
/// A package never declares its own trust tier; the host derives `effectiveTier` from repository provenance.
public struct WorkshopPluginPackageManifest: Codable, Equatable, Hashable, Identifiable, Sendable {
    public static let schemaID = "workshop-plugin@1"

    public let schema: String
    public let id: String
    public let name: String
    public let version: String
    public let summary: String
    public let license: String
    public let repositoryURL: String
    public let buildStamp: WorkshopPluginBuildStamp
    public let providedContracts: [ProvidedSpiContractSpec]
    public let consumedContracts: [WorkshopPluginCapabilityRequirement]
    public let stages: [WorkshopPluginStageContribution]
    public let slashCommands: [WorkshopPluginSlashCommandContribution]

    public init(
        schema: String = Self.schemaID,
        id: String,
        name: String,
        version: String,
        summary: String,
        license: String = "MIT",
        repositoryURL: String,
        buildStamp: WorkshopPluginBuildStamp,
        providedContracts: [ProvidedSpiContractSpec] = [],
        consumedContracts: [WorkshopPluginCapabilityRequirement] = [],
        stages: [WorkshopPluginStageContribution] = [],
        slashCommands: [WorkshopPluginSlashCommandContribution] = []
    ) {
        self.schema = schema
        self.id = id
        self.name = name
        self.version = version
        self.summary = summary
        self.license = license
        self.repositoryURL = repositoryURL
        self.buildStamp = buildStamp
        self.providedContracts = providedContracts
        self.consumedContracts = consumedContracts
        self.stages = stages
        self.slashCommands = slashCommands
    }

    /// Projects this package manifest into a runtime manifest using the host-derived trust tier.
    public func toRuntimeManifest(effectiveTier: WorkshopPluginTier) -> WorkshopPluginManifest {
        WorkshopPluginManifest(
            id: id,
            name: name,
            version: version,
            tier: effectiveTier,
            repositoryURL: repositoryURL,
            providedContracts: providedContracts.map(\.contract),
            consumedContracts: consumedContracts,
            stages: stages,
            slashCommands: slashCommands,
            storageSchemaVersion: 1
        )
    }
}

/// Host version, accepted SDK ABI/interface digests, and built-in supported contract versions.
public struct HostContractCatalog: Codable, Equatable, Sendable {
    public let workshopVersion: String
    public let sdkAbiEpoch: Int
    public let acceptedSdkInterfaceDigests: Set<String>
    /// Map of `contractID -> highest supported version`, for example `"ade/stage-surface@1": "1.2.0"`.
    public let supportedContracts: [String: String]

    public init(
        workshopVersion: String = "0.1.0",
        sdkAbiEpoch: Int = WorkshopPluginBuildStamp.currentSdkAbiEpoch,
        acceptedSdkInterfaceDigests: Set<String> = [WorkshopSDKRelease.interfaceDigest],
        supportedContracts: [String: String] = Self.defaultSupportedContracts
    ) {
        self.workshopVersion = workshopVersion
        self.sdkAbiEpoch = sdkAbiEpoch
        self.acceptedSdkInterfaceDigests = acceptedSdkInterfaceDigests
        self.supportedContracts = supportedContracts
    }

    /// Only caller-supplied contracts can satisfy host requirements.
    public static var defaultSupportedContracts: [String: String] { [:] }
}

/// Outcome of running the legacy SemVer Upgrade Solver against a candidate package.
public enum PluginUpgradeResolution: Equatable, Sendable {
    /// All contract, sibling, ABI epoch, and SDK interface digest checks passed.
    case readyToHotMount
    /// Contracts are compatible, but the host must transparently rebuild against the current SDK ABI epoch.
    case requiresTransparentSdkRebuild(fromEpoch: Int, toEpoch: Int)
    /// Install or upgrade is refused with concrete user-facing diagnostics.
    case blocked(reasons: [String])
}

/// Pure, deterministic legacy SemVer solver for plugin installs and upgrades.
public enum WorkshopCompatibilitySolver {
    /// Validates the complete SemVer string used by legacy package declarations.
    public static func isValidVersion(_ version: String) -> Bool {
        SemVer.parse(version) != nil
    }

    /// Evaluates whether `candidate` can hot-mount, needs a transparent SDK rebuild, or must be blocked.
    public static func evaluate(
        candidate: WorkshopPluginPackageManifest,
        host: HostContractCatalog,
        activeSiblingManifests: [WorkshopPluginPackageManifest] = []
    ) -> PluginUpgradeResolution {
        var reasons: [String] = []

        // Vector 1: Package schema, 3-part SemVer, host minimum Workshop version, and provided contract validity.
        if candidate.schema != WorkshopPluginPackageManifest.schemaID {
            reasons.append(
                "Unsupported package schema '\(candidate.schema)'; expected '\(WorkshopPluginPackageManifest.schemaID)'."
            )
        }

        if SemVer.parse(candidate.version) == nil {
            reasons.append("Invalid plugin version '\(candidate.version)'; expected 3-part SemVer.")
        }

        if let minWorkshop = SemVer.parse(candidate.buildStamp.minWorkshopVersion),
           let hostVersion = SemVer.parse(host.workshopVersion) {
            if minWorkshop > hostVersion {
                reasons.append(
                    "Plugin requires Workshop >= \(candidate.buildStamp.minWorkshopVersion), but host is \(host.workshopVersion)."
                )
            }
        } else {
            if SemVer.parse(candidate.buildStamp.minWorkshopVersion) == nil {
                reasons.append(
                    "Invalid minWorkshopVersion '\(candidate.buildStamp.minWorkshopVersion)'; expected 3-part SemVer."
                )
            }
            if SemVer.parse(host.workshopVersion) == nil {
                reasons.append("Invalid host workshopVersion '\(host.workshopVersion)'; expected 3-part SemVer.")
            }
        }

        for spec in candidate.providedContracts {
            guard SemVer.parse(spec.version) != nil else {
                reasons.append(
                    "Provided contract '\(spec.contract)' declares invalid SemVer '\(spec.version)'."
                )
                continue
            }
            if !SemVer.versionMatchesContractChannel(contractID: spec.contract, version: spec.version) {
                reasons.append(
                    "Provided contract '\(spec.contract)' version '\(spec.version)' does not match its @channel."
                )
            }
        }

        let previousSelfManifests = activeSiblingManifests.filter { $0.id == candidate.id }
        let otherSiblings = activeSiblingManifests.filter { $0.id != candidate.id }

        // Vector 2: Candidate's required consumed contracts against host catalog, active siblings, and self.
        for requirement in candidate.consumedContracts where requirement.isRequired {
            let offeredVersions = availableVersions(
                for: requirement.contract,
                host: host,
                siblings: otherSiblings,
                candidate: candidate
            )
            let satisfied = offeredVersions.contains { version in
                SemVer.versionMatchesContractChannel(contractID: requirement.contract, version: version)
                    && SemVer.satisfies(version, range: requirement.versionRange)
            }
            if !satisfied {
                if offeredVersions.isEmpty {
                    reasons.append(
                        "Missing required contract '\(requirement.contract)' (\(requirement.versionRange))."
                    )
                } else {
                    let offeredList = offeredVersions.sorted().joined(separator: ", ")
                    reasons.append(
                        "Required contract '\(requirement.contract)' (\(requirement.versionRange)) is incompatible with available version(s): \(offeredList)."
                    )
                }
            }
        }

        // Vector 3: Cross-plugin upgrade safety for active siblings relying on candidate-owned contracts.
        let previouslyProvidedContracts = Set(
            previousSelfManifests.flatMap(\.providedContracts).map(\.contract)
        )
        let candidateOwnedBases = Set(
            (candidate.providedContracts + previousSelfManifests.flatMap(\.providedContracts))
                .map { SemVer.contractBase($0.contract) }
        )

        for sibling in otherSiblings {
            for requirement in sibling.consumedContracts where requirement.isRequired {
                let reqBase = SemVer.contractBase(requirement.contract)
                let dependsOnCandidate = previouslyProvidedContracts.contains(requirement.contract)
                    || candidateOwnedBases.contains(reqBase)
                guard dependsOnCandidate else { continue }

                let candidateMatches = candidate.providedContracts.contains { spec in
                    spec.contract == requirement.contract
                        && SemVer.versionMatchesContractChannel(contractID: spec.contract, version: spec.version)
                        && SemVer.satisfies(spec.version, range: requirement.versionRange)
                }
                if !candidateMatches {
                    reasons.append(
                        "Upgrade breaks active plugin '\(sibling.id)', which requires '\(requirement.contract)' (\(requirement.versionRange))."
                    )
                }
            }
        }

        if !reasons.isEmpty {
            return .blocked(reasons: reasons)
        }

        // Vector 4: SDK ABI epoch and accepted SDK interface SHA-256 verification.
        if candidate.buildStamp.sdkAbiEpoch != host.sdkAbiEpoch {
            return .requiresTransparentSdkRebuild(
                fromEpoch: candidate.buildStamp.sdkAbiEpoch,
                toEpoch: host.sdkAbiEpoch
            )
        }

        let digest = candidate.buildStamp.sdkInterfaceSHA256
        if digest.isEmpty || !host.acceptedSdkInterfaceDigests.contains(digest) {
            return .blocked(reasons: [
                "Unrecognized SDK interface digest '\(candidate.buildStamp.sdkInterfaceSHA256)' for SDK ABI epoch \(host.sdkAbiEpoch)."
            ])
        }

        return .readyToHotMount
    }

    private static func availableVersions(
        for contractID: String,
        host: HostContractCatalog,
        siblings: [WorkshopPluginPackageManifest],
        candidate: WorkshopPluginPackageManifest
    ) -> [String] {
        var versions: [String] = []
        if let hostVersion = host.supportedContracts[contractID] {
            versions.append(hostVersion)
        }
        for sibling in siblings {
            for spec in sibling.providedContracts where spec.contract == contractID {
                versions.append(spec.version)
            }
        }
        for spec in candidate.providedContracts where spec.contract == contractID {
            versions.append(spec.version)
        }
        return versions
    }
}

/// Per-project plugin enablement pool with global defaults and isolated per-project overrides.
public struct ProjectPluginPoolState: Codable, Equatable, Sendable {
    public var globalEnabledByDefault: [String: Bool]
    /// `projectID -> (pluginID -> isEnabled)`
    public var perProjectOverrides: [String: [String: Bool]]

    public init(
        globalEnabledByDefault: [String: Bool] = [:],
        perProjectOverrides: [String: [String: Bool]] = [:]
    ) {
        self.globalEnabledByDefault = globalEnabledByDefault
        self.perProjectOverrides = perProjectOverrides
    }

    /// Returns whether `pluginID` is enabled for `projectID`, preferring any explicit per-project override.
    public func isEnabled(pluginID: String, in projectID: String) -> Bool {
        if let projectOverride = perProjectOverrides[projectID]?[pluginID] {
            return projectOverride
        }
        return globalEnabledByDefault[pluginID] ?? false
    }

    /// Records a per-project override without affecting other projects or the global default.
    public mutating func setEnabled(_ enabled: Bool, pluginID: String, in projectID: String) {
        perProjectOverrides[projectID, default: [:]][pluginID] = enabled
    }

    /// Removes all global and per-project entries for `pluginID`, pruning empty project tables.
    public mutating func removePlugin(_ pluginID: String) {
        globalEnabledByDefault.removeValue(forKey: pluginID)
        for projectID in Array(perProjectOverrides.keys) {
            perProjectOverrides[projectID]?.removeValue(forKey: pluginID)
            if perProjectOverrides[projectID]?.isEmpty == true {
                perProjectOverrides.removeValue(forKey: projectID)
            }
        }
    }
}

// MARK: - Internal SemVer Engine

private struct SemVer: Comparable, Equatable, Sendable {
    let major: Int
    let minor: Int
    let patch: Int
    let prerelease: [String]

    private static func validIdentifier(_ part: Substring) -> Bool {
        !part.isEmpty && part.utf8.allSatisfy { byte in
            switch byte {
            case 45, 48...57, 65...90, 97...122: true
            default: false
            }
        }
    }

    static func parse(_ raw: String) -> SemVer? {
        guard !raw.isEmpty else { return nil }
        let buildSplit = raw.split(separator: "+", maxSplits: 1, omittingEmptySubsequences: false)
        if buildSplit.count == 2 {
            let components = buildSplit[1].split(separator: ".", omittingEmptySubsequences: false)
            guard components.allSatisfy(validIdentifier) else { return nil }
        }
        let mainAndPre = String(buildSplit[0])
        let preSplit = mainAndPre.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
        let coreParts = preSplit[0].split(separator: ".", omittingEmptySubsequences: false)
        guard coreParts.count == 3 else { return nil }

        var numbers: [Int] = []
        numbers.reserveCapacity(3)
        for part in coreParts {
            guard !part.isEmpty,
                  !(part.count > 1 && part.hasPrefix("0")),
                  part.allSatisfy(\.isASCII),
                  part.allSatisfy(\.isNumber),
                  let value = Int(part), value < Int.max
            else { return nil }
            numbers.append(value)
        }

        var prerelease: [String] = []
        if preSplit.count == 2 {
            let preText = String(preSplit[1])
            guard !preText.isEmpty else { return nil }
            for identifier in preText.split(separator: ".", omittingEmptySubsequences: false) {
                guard validIdentifier(identifier) else { return nil }
                if identifier.allSatisfy(\.isNumber), identifier.count > 1, identifier.hasPrefix("0") {
                    return nil
                }
                prerelease.append(String(identifier))
            }
        }

        return SemVer(major: numbers[0], minor: numbers[1], patch: numbers[2], prerelease: prerelease)
    }

    static func < (lhs: SemVer, rhs: SemVer) -> Bool {
        if lhs.major != rhs.major { return lhs.major < rhs.major }
        if lhs.minor != rhs.minor { return lhs.minor < rhs.minor }
        if lhs.patch != rhs.patch { return lhs.patch < rhs.patch }
        if lhs.prerelease.isEmpty && rhs.prerelease.isEmpty { return false }
        if lhs.prerelease.isEmpty { return false }
        if rhs.prerelease.isEmpty { return true }
        let count = max(lhs.prerelease.count, rhs.prerelease.count)
        for index in 0..<count {
            if index >= lhs.prerelease.count { return true }
            if index >= rhs.prerelease.count { return false }
            let left = lhs.prerelease[index]
            let right = rhs.prerelease[index]
            if left == right { continue }
            let leftNum = left.allSatisfy(\.isNumber)
            let rightNum = right.allSatisfy(\.isNumber)
            if leftNum && rightNum {
                return left.count == right.count ? left < right : left.count < right.count
            } else if leftNum {
                return true
            } else if rightNum {
                return false
            } else {
                return left < right
            }
        }
        return false
    }

    var epoch: String {
        major == 0 ? "0.\(minor)" : "\(major)"
    }

    /// Strips any trailing `@channel` suffix while preserving scoped prefixes such as `@helms-ai/...`.
    static func contractBase(_ contractID: String) -> String {
        guard let atIndex = contractID.lastIndex(of: "@"), atIndex > contractID.startIndex else {
            return contractID
        }
        return String(contractID[..<atIndex])
    }

    /// Extracts the channel epoch from `@N`, `@0.M`, or legacy `@M.0`.
    /// Returns `.none` if the contract has no `@channel` suffix, or `.invalid` if malformed.
    private enum ChannelResult {
        case none
        case valid(String)
        case invalid
    }

    private static func contractChannelEpoch(_ contractID: String) -> ChannelResult {
        guard let atIndex = contractID.lastIndex(of: "@"), atIndex > contractID.startIndex else {
            return .none
        }
        let channel = String(contractID[contractID.index(after: atIndex)...])
        guard !channel.isEmpty else { return .invalid }
        let parts = channel.split(separator: ".", omittingEmptySubsequences: false)
        if parts.count == 1 {
            guard !parts[0].hasPrefix("0"),
                  parts[0].allSatisfy(\.isASCII),
                  parts[0].allSatisfy(\.isNumber),
                  let major = Int(parts[0]),
                  major >= 1
            else { return .invalid }
            return .valid("\(major)")
        }
        if parts.count == 2 {
            let first = parts[0]
            let second = parts[1]
            guard !first.isEmpty, !second.isEmpty,
                  first.allSatisfy(\.isASCII), first.allSatisfy(\.isNumber),
                  second.allSatisfy(\.isASCII), second.allSatisfy(\.isNumber)
            else { return .invalid }
            if first == "0" {
                guard !(second.count > 1 && second.hasPrefix("0")) else { return .invalid }
                return .valid("0.\(second)")
            }
            if second == "0", !first.hasPrefix("0"), let major = Int(first), major >= 1 {
                return .valid("\(major)")
            }
        }
        return .invalid
    }

    static func versionMatchesContractChannel(contractID: String, version: String) -> Bool {
        guard let parsed = parse(version) else { return false }
        switch contractChannelEpoch(contractID) {
        case .none:
            return true
        case .invalid:
            return false
        case .valid(let expectedEpoch):
            return parsed.epoch == expectedEpoch
        }
    }

    private struct Comparator {
        let op: String
        let target: SemVer
    }

    static func satisfies(_ version: String, range: String) -> Bool {
        guard let parsed = parse(version) else { return false }
        let trimmed = range.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        if trimmed == "*" {
            return parsed.prerelease.isEmpty
        }

        let orClauses = trimmed.components(separatedBy: "||")
        for clause in orClauses {
            let tokens = clause.split(whereSeparator: \.isWhitespace).map(String.init)
            guard !tokens.isEmpty else { continue }
            var comparators: [Comparator] = []
            var clauseValid = true
            for token in tokens {
                guard let expanded = expandToken(token) else {
                    clauseValid = false
                    break
                }
                comparators.append(contentsOf: expanded)
            }
            guard clauseValid else { continue }
            if matchesAll(parsed, comparators: comparators) {
                return true
            }
        }
        return false
    }

    private static func expandToken(_ token: String) -> [Comparator]? {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if trimmed == "*" { return [] }

        let operators = [">=", "<=", ">", "<", "=", "^", "~"]
        var op = ""
        var body = trimmed
        for candidate in operators {
            if trimmed.hasPrefix(candidate) {
                op = candidate
                body = String(trimmed.dropFirst(candidate.count))
                break
            }
        }

        guard let target = parse(body) else { return nil }

        switch op {
        case "^":
            let upper: SemVer
            if target.major > 0 {
                upper = SemVer(major: target.major + 1, minor: 0, patch: 0, prerelease: [])
            } else if target.minor > 0 {
                upper = SemVer(major: 0, minor: target.minor + 1, patch: 0, prerelease: [])
            } else {
                upper = SemVer(major: 0, minor: 0, patch: target.patch + 1, prerelease: [])
            }
            return [Comparator(op: ">=", target: target), Comparator(op: "<", target: upper)]
        case "~":
            let upper = SemVer(major: target.major, minor: target.minor + 1, patch: 0, prerelease: [])
            return [Comparator(op: ">=", target: target), Comparator(op: "<", target: upper)]
        case "", "=":
            return [Comparator(op: "=", target: target)]
        case ">=", "<=", ">", "<":
            return [Comparator(op: op, target: target)]
        default:
            return nil
        }
    }

    private static func matchesAll(_ version: SemVer, comparators: [Comparator]) -> Bool {
        for comparator in comparators {
            let matched: Bool
            switch comparator.op {
            case "=":
                matched = version == comparator.target
            case ">":
                matched = version > comparator.target
            case ">=":
                matched = version >= comparator.target
            case "<":
                matched = version < comparator.target
            case "<=":
                matched = version <= comparator.target
            default:
                matched = false
            }
            if !matched { return false }
        }
        if !version.prerelease.isEmpty {
            let allowsPrerelease = comparators.contains { comp in
                !comp.target.prerelease.isEmpty
                    && comp.target.major == version.major
                    && comp.target.minor == version.minor
                    && comp.target.patch == version.patch
            }
            return allowsPrerelease
        }
        return true
    }
}
