import Foundation

// MARK: - Normative Models (@helms-ai/harness-lifecycle@1)

public enum HarnessInstallOrigin: Codable, Equatable, Sendable {
    case npmGlobal(package: String)
    case homebrewFormula(name: String)
    case homebrewCask(name: String)
    case nativeInstaller(command: String)
    case ghExtension(repo: String)
    case appBundle(path: String)
    case downloadURL(String)
    case manual
    case absent

    private enum Kind: String, Codable {
        case npmGlobal = "npm-global"
        case homebrewFormula = "homebrew-formula"
        case homebrewCask = "homebrew-cask"
        case nativeInstaller = "native-installer"
        case ghExtension = "gh-extension"
        case appBundle = "app-bundle"
        case downloadURL = "download-url"
        case manual
        case absent
    }

    private enum CodingKeys: String, CodingKey {
        case kind, value
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let kind = try container.decode(Kind.self, forKey: .kind)
        switch kind {
        case .npmGlobal:
            self = .npmGlobal(package: try container.decode(String.self, forKey: .value))
        case .homebrewFormula:
            self = .homebrewFormula(name: try container.decode(String.self, forKey: .value))
        case .homebrewCask:
            self = .homebrewCask(name: try container.decode(String.self, forKey: .value))
        case .nativeInstaller:
            self = .nativeInstaller(command: try container.decode(String.self, forKey: .value))
        case .ghExtension:
            self = .ghExtension(repo: try container.decode(String.self, forKey: .value))
        case .appBundle:
            self = .appBundle(path: try container.decode(String.self, forKey: .value))
        case .downloadURL:
            self = .downloadURL(try container.decode(String.self, forKey: .value))
        case .manual:
            self = .manual
        case .absent:
            self = .absent
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .npmGlobal(let package):
            try container.encode(Kind.npmGlobal, forKey: .kind)
            try container.encode(package, forKey: .value)
        case .homebrewFormula(let name):
            try container.encode(Kind.homebrewFormula, forKey: .kind)
            try container.encode(name, forKey: .value)
        case .homebrewCask(let name):
            try container.encode(Kind.homebrewCask, forKey: .kind)
            try container.encode(name, forKey: .value)
        case .nativeInstaller(let command):
            try container.encode(Kind.nativeInstaller, forKey: .kind)
            try container.encode(command, forKey: .value)
        case .ghExtension(let repo):
            try container.encode(Kind.ghExtension, forKey: .kind)
            try container.encode(repo, forKey: .value)
        case .appBundle(let path):
            try container.encode(Kind.appBundle, forKey: .kind)
            try container.encode(path, forKey: .value)
        case .downloadURL(let url):
            try container.encode(Kind.downloadURL, forKey: .kind)
            try container.encode(url, forKey: .value)
        case .manual:
            try container.encode(Kind.manual, forKey: .kind)
        case .absent:
            try container.encode(Kind.absent, forKey: .kind)
        }
    }
}

public struct HarnessLifecycleCapabilities: Codable, Equatable, Sendable {
    public let canInstall: Bool
    public let canUpdate: Bool
    public let canRemove: Bool
    public let installSummary: String?
    public let updateSummary: String?
    public let removeSummary: String?

    public init(
        canInstall: Bool = false,
        canUpdate: Bool = false,
        canRemove: Bool = false,
        installSummary: String? = nil,
        updateSummary: String? = nil,
        removeSummary: String? = nil
    ) {
        self.canInstall = canInstall
        self.canUpdate = canUpdate
        self.canRemove = canRemove
        self.installSummary = installSummary
        self.updateSummary = updateSummary
        self.removeSummary = removeSummary
    }

    public static let unsupported = HarnessLifecycleCapabilities()
}

public struct HarnessLifecycleSnapshot: Codable, Equatable, Sendable {
    public let harnessId: String
    public let displayName: String
    public let mark: String
    public let installed: Bool
    public let origin: HarnessInstallOrigin
    public let installedVersion: String?
    public let latestVersion: String?
    public let updateAvailable: Bool
    public let capabilities: HarnessLifecycleCapabilities
    public let checkedAt: Date

    public init(
        harnessId: String,
        displayName: String,
        mark: String,
        installed: Bool,
        origin: HarnessInstallOrigin = .absent,
        installedVersion: String? = nil,
        latestVersion: String? = nil,
        updateAvailable: Bool = false,
        capabilities: HarnessLifecycleCapabilities = .unsupported,
        checkedAt: Date = Date()
    ) {
        self.harnessId = harnessId
        self.displayName = displayName
        self.mark = mark
        self.installed = installed
        self.origin = origin
        self.installedVersion = installedVersion
        self.latestVersion = latestVersion
        self.updateAvailable = updateAvailable
        self.capabilities = capabilities
        self.checkedAt = checkedAt
    }

    private enum CodingKeys: String, CodingKey {
        case harnessId, displayName, mark, installed, origin, installedVersion
        case latestVersion, updateAvailable, capabilities, checkedAt
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.harnessId = try container.decode(String.self, forKey: .harnessId)
        self.displayName = try container.decode(String.self, forKey: .displayName)
        self.mark = try container.decode(String.self, forKey: .mark)
        self.installed = try container.decode(Bool.self, forKey: .installed)
        self.origin = try container.decodeIfPresent(HarnessInstallOrigin.self, forKey: .origin) ?? .absent
        self.installedVersion = try container.decodeIfPresent(String.self, forKey: .installedVersion)
        self.latestVersion = try container.decodeIfPresent(String.self, forKey: .latestVersion)
        self.updateAvailable = try container.decodeIfPresent(Bool.self, forKey: .updateAvailable) ?? false
        self.capabilities = try container.decodeIfPresent(HarnessLifecycleCapabilities.self, forKey: .capabilities) ?? .unsupported
        if let raw = try container.decodeIfPresent(String.self, forKey: .checkedAt),
           let parsed = HarnessISODateCodec.decode(raw) {
            self.checkedAt = parsed
        } else {
            self.checkedAt = Date()
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(harnessId, forKey: .harnessId)
        try container.encode(displayName, forKey: .displayName)
        try container.encode(mark, forKey: .mark)
        try container.encode(installed, forKey: .installed)
        try container.encode(origin, forKey: .origin)
        try container.encodeIfPresent(installedVersion, forKey: .installedVersion)
        try container.encodeIfPresent(latestVersion, forKey: .latestVersion)
        try container.encode(updateAvailable, forKey: .updateAvailable)
        try container.encode(capabilities, forKey: .capabilities)
        try container.encode(HarnessISODateCodec.encode(checkedAt), forKey: .checkedAt)
    }

    public static func unsupported(harnessId: String, displayName: String? = nil, mark: String? = nil) -> HarnessLifecycleSnapshot {
        HarnessLifecycleSnapshot(
            harnessId: harnessId,
            displayName: displayName ?? harnessId.capitalized,
            mark: mark ?? harnessId,
            installed: false,
            origin: .absent,
            capabilities: .unsupported
        )
    }
}

public struct HarnessLifecycleOperationResult: Codable, Equatable, Sendable {
    public let ok: Bool
    public let verified: Bool
    public let snapshot: HarnessLifecycleSnapshot
    public let outputLog: String
    public let failureReason: String?

    public init(
        ok: Bool,
        verified: Bool,
        snapshot: HarnessLifecycleSnapshot,
        outputLog: String = "",
        failureReason: String? = nil
    ) {
        self.ok = ok
        self.verified = verified
        self.snapshot = snapshot
        self.outputLog = outputLog
        self.failureReason = failureReason
    }
}

// MARK: - Fallback Strategy

public protocol HarnessLifecycleFallback: Sendable {
    func inspect(harnessId: String) async -> HarnessLifecycleSnapshot
    func install(harnessId: String) async -> HarnessLifecycleOperationResult
    func update(harnessId: String) async -> HarnessLifecycleOperationResult
    func remove(harnessId: String) async -> HarnessLifecycleOperationResult
}

public struct UnsupportedHarnessLifecycleFallback: HarnessLifecycleFallback {
    public init() {}

    public func inspect(harnessId: String) async -> HarnessLifecycleSnapshot {
        .unsupported(harnessId: harnessId)
    }

    public func install(harnessId: String) async -> HarnessLifecycleOperationResult {
        HarnessLifecycleOperationResult(
            ok: false,
            verified: false,
            snapshot: .unsupported(harnessId: harnessId),
            failureReason: "Automatic installation is not available for \(harnessId)."
        )
    }

    public func update(harnessId: String) async -> HarnessLifecycleOperationResult {
        HarnessLifecycleOperationResult(
            ok: false,
            verified: false,
            snapshot: .unsupported(harnessId: harnessId),
            failureReason: "Automatic update is not available for \(harnessId)."
        )
    }

    public func remove(harnessId: String) async -> HarnessLifecycleOperationResult {
        HarnessLifecycleOperationResult(
            ok: false,
            verified: false,
            snapshot: .unsupported(harnessId: harnessId),
            failureReason: "Automatic removal is not available for \(harnessId)."
        )
    }
}

// MARK: - Collection Port (@helms-ai/harness-lifecycle@1)

/// Host-authorized, strictly typed collection port for `@helms-ai/harness-lifecycle@1`.
public struct HarnessLifecyclePort: Sendable {
    public static let contract = "@helms-ai/harness-lifecycle@1"
    public static let defaultRange = "^1.0.0"

    private let container: SpiContainer
    private let injectedProviders: [SpiProviderDescriptor]?
    private let explicitProvider: String?
    private let range: String
    private let fallback: any HarnessLifecycleFallback

    public init(
        container: SpiContainer,
        injectedProviders: [SpiProviderDescriptor]? = nil,
        explicitProvider: String? = nil,
        range: String = HarnessLifecyclePort.defaultRange,
        fallback: any HarnessLifecycleFallback = UnsupportedHarnessLifecycleFallback()
    ) {
        self.container = container
        self.injectedProviders = injectedProviders
        self.explicitProvider = explicitProvider
        self.range = range
        self.fallback = fallback
    }

    public func activePlan(requiredFeatures: [String] = []) -> SpiSelectionPlan {
        SpiContractPlanHelper.resolve(
            contract: Self.contract, cardinality: "collection", range: range,
            requiredFeatures: requiredFeatures, container: container,
            injectedProviders: injectedProviders, explicitProvider: explicitProvider
        )
    }

    private func invokeFirstHandling(
        op: String,
        params: [String: SpiJsonValue],
        requiredFeatures: [String] = []
    ) throws -> SpiWireResponse? {
        let providers = activePlan(requiredFeatures: requiredFeatures).selected
        for provider in providers {
            let response = try container.transport.invoke(descriptor: provider, op: op, params: params)
            if let error = response.error {
                if error.code == "DENIED" { throw error }
                if error.code == "UNSUPPORTED_OP" || error.code == "UNKNOWN_HARNESS" || error.code == "NOT_FOUND" {
                    continue
                }
            }
            if response.ok || response.error != nil {
                return response
            }
        }
        return nil
    }

    public func inspect(harnessId: String) throws -> HarnessLifecycleSnapshot {
        guard let response = try invokeFirstHandling(
            op: "inspect",
            params: ["harnessId": .string(harnessId)],
            requiredFeatures: ["inspect"]
        ) else {
            return .unsupported(harnessId: harnessId)
        }
        if response.ok, let result = response.result, let decoded = try? result.decode(HarnessLifecycleSnapshot.self) {
            return decoded
        }
        if let error = response.error, error.code == "DENIED" { throw error }
        return .unsupported(harnessId: harnessId)
    }

    public func inspectAsync(harnessId: String) async throws -> HarnessLifecycleSnapshot {
        if let response = try invokeFirstHandling(
            op: "inspect",
            params: ["harnessId": .string(harnessId)],
            requiredFeatures: ["inspect"]
        ) {
            if response.ok, let result = response.result, let decoded = try? result.decode(HarnessLifecycleSnapshot.self) {
                return decoded
            }
            if let error = response.error, error.code == "DENIED" { throw error }
        }
        return await fallback.inspect(harnessId: harnessId)
    }

    public func install(harnessId: String) throws -> HarnessLifecycleOperationResult {
        try mutate(op: "install", harnessId: harnessId)
    }

    public func installAsync(harnessId: String) async throws -> HarnessLifecycleOperationResult {
        if let result = try mutateIfHandled(op: "install", harnessId: harnessId) {
            return result
        }
        return await fallback.install(harnessId: harnessId)
    }

    public func update(harnessId: String) throws -> HarnessLifecycleOperationResult {
        try mutate(op: "update", harnessId: harnessId)
    }

    public func updateAsync(harnessId: String) async throws -> HarnessLifecycleOperationResult {
        if let result = try mutateIfHandled(op: "update", harnessId: harnessId) {
            return result
        }
        return await fallback.update(harnessId: harnessId)
    }

    public func remove(harnessId: String) throws -> HarnessLifecycleOperationResult {
        try mutate(op: "remove", harnessId: harnessId)
    }

    public func removeAsync(harnessId: String) async throws -> HarnessLifecycleOperationResult {
        if let result = try mutateIfHandled(op: "remove", harnessId: harnessId) {
            return result
        }
        return await fallback.remove(harnessId: harnessId)
    }

    private func mutate(op: String, harnessId: String) throws -> HarnessLifecycleOperationResult {
        if let result = try mutateIfHandled(op: op, harnessId: harnessId) {
            return result
        }
        return HarnessLifecycleOperationResult(
            ok: false,
            verified: false,
            snapshot: .unsupported(harnessId: harnessId),
            failureReason: "No lifecycle provider supports \(op) for \(harnessId)."
        )
    }

    private func mutateIfHandled(op: String, harnessId: String) throws -> HarnessLifecycleOperationResult? {
        guard let response = try invokeFirstHandling(
            op: op,
            params: ["harnessId": .string(harnessId)],
            requiredFeatures: [op]
        ) else {
            return nil
        }
        if response.ok, let result = response.result, let decoded = try? result.decode(HarnessLifecycleOperationResult.self) {
            return decoded
        }
        if let error = response.error {
            if error.code == "DENIED" { throw error }
            return HarnessLifecycleOperationResult(
                ok: false,
                verified: false,
                snapshot: .unsupported(harnessId: harnessId),
                failureReason: error.message
            )
        }
        return HarnessLifecycleOperationResult(
            ok: false,
            verified: false,
            snapshot: .unsupported(harnessId: harnessId),
            failureReason: "Malformed lifecycle response for \(op)."
        )
    }
}
