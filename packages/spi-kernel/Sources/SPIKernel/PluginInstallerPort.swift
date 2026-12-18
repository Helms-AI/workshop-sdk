import Foundation

/// Delivery mechanism selected by the host after verifying repository trust and attestation.
public enum PluginDeliveryMode: String, Codable, CaseIterable, Sendable {
    case prebuiltRelease = "prebuilt-release"
    case hermeticSourceBuild = "hermetic-source-build"
}

/// Pre-install inspection report for a GitHub plugin repository.
public struct PluginInspectResult: Codable, Equatable, Sendable {
    public let repoSlug: String
    public let pinnedCommitSHA: String
    public let hostDerivedTier: String
    public let deliveryMode: PluginDeliveryMode
    public let attestationVerified: Bool
    public let sdkProvenanceVerified: Bool
    public let pluginID: String
    public let name: String
    public let version: String
    public let summary: String
    public let license: String
    public let providedContracts: [String]
    public let requestedCapabilities: [String]
    public let uiSeams: [String]
    public let compatible: Bool
    public let requiresSdkRebuild: Bool
    public let blockingReasons: [String]

    public init(
        repoSlug: String,
        pinnedCommitSHA: String,
        hostDerivedTier: String,
        deliveryMode: PluginDeliveryMode,
        attestationVerified: Bool,
        sdkProvenanceVerified: Bool,
        pluginID: String,
        name: String,
        version: String,
        summary: String,
        license: String = "UNKNOWN",
        providedContracts: [String] = [],
        requestedCapabilities: [String] = [],
        uiSeams: [String] = [],
        compatible: Bool = true,
        requiresSdkRebuild: Bool = false,
        blockingReasons: [String] = []
    ) {
        self.repoSlug = repoSlug
        self.pinnedCommitSHA = pinnedCommitSHA
        self.hostDerivedTier = hostDerivedTier
        self.deliveryMode = deliveryMode
        self.attestationVerified = attestationVerified
        self.sdkProvenanceVerified = sdkProvenanceVerified
        self.pluginID = pluginID
        self.name = name
        self.version = version
        self.summary = summary
        self.license = license
        self.providedContracts = providedContracts
        self.requestedCapabilities = requestedCapabilities
        self.uiSeams = uiSeams
        self.compatible = compatible
        self.requiresSdkRebuild = requiresSdkRebuild
        self.blockingReasons = blockingReasons
    }
}

/// Installed or cataloged Workshop plugin release record tracked by `@helms-ai/plugin-installer@1`.
public struct InstalledPluginReleaseRecord: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let name: String
    public let version: String
    public let previousVersion: String?
    public let repoSlug: String
    public let pinnedCommitSHA: String
    public let hostDerivedTier: String
    public let deliveryMode: PluginDeliveryMode
    public let artifactSHA256: String
    public let sdkAbiEpoch: Int
    public let providedContracts: [String]
    public let requestedCapabilities: [String]
    public let uiSeams: [String]
    public let enabledProjects: [String]
    public let globallyEnabled: Bool
    public let processRunID: String

    public init(
        id: String,
        name: String,
        version: String,
        previousVersion: String? = nil,
        repoSlug: String,
        pinnedCommitSHA: String,
        hostDerivedTier: String,
        deliveryMode: PluginDeliveryMode,
        artifactSHA256: String,
        sdkAbiEpoch: Int = 1,
        providedContracts: [String] = [],
        requestedCapabilities: [String] = [],
        uiSeams: [String] = [],
        enabledProjects: [String] = [],
        globallyEnabled: Bool = true,
        processRunID: String
    ) {
        self.id = id
        self.name = name
        self.version = version
        self.previousVersion = previousVersion
        self.repoSlug = repoSlug
        self.pinnedCommitSHA = pinnedCommitSHA
        self.hostDerivedTier = hostDerivedTier
        self.deliveryMode = deliveryMode
        self.artifactSHA256 = artifactSHA256
        self.sdkAbiEpoch = sdkAbiEpoch
        self.providedContracts = providedContracts
        self.requestedCapabilities = requestedCapabilities
        self.uiSeams = uiSeams
        self.enabledProjects = enabledProjects
        self.globallyEnabled = globallyEnabled
        self.processRunID = processRunID
    }
}

/// Ordered installation, upgrade, rollback, or uninstall receipt emitted for Processes visibility.
public struct PluginInstallReceipt: Codable, Equatable, Sendable {
    public let ok: Bool
    public let record: InstalledPluginReleaseRecord?
    public let processRunID: String
    public let processLogLines: [String]
    public let errorCode: String?
    public let summary: String

    public init(
        ok: Bool,
        record: InstalledPluginReleaseRecord? = nil,
        processRunID: String,
        processLogLines: [String] = [],
        errorCode: String? = nil,
        summary: String
    ) {
        self.ok = ok
        self.record = record
        self.processRunID = processRunID
        self.processLogLines = processLogLines
        self.errorCode = errorCode
        self.summary = summary
    }
}

/// Built-in fallback protocol for `@helms-ai/plugin-installer@1`.
public protocol PluginInstallerFallback: Sendable {
    func listCatalogAndInstalled() -> [InstalledPluginReleaseRecord]
    func inspectRepository(repoRef: String) -> PluginInspectResult
    func installOrUpgrade(repoRef: String, approvedCapabilities: [String], projectID: String?) -> PluginInstallReceipt
    func rollback(pluginID: String) -> PluginInstallReceipt
    func setProjectEnabled(pluginID: String, projectID: String, enabled: Bool) -> [InstalledPluginReleaseRecord]
    func uninstallTransparently(pluginID: String) -> PluginInstallReceipt
}

/// Deterministic offline fallback used when zero `@helms-ai/plugin-installer@1` providers are bound.
public struct EmptyPluginInstallerFallback: PluginInstallerFallback, Sendable {
    public init() {}

    public func listCatalogAndInstalled() -> [InstalledPluginReleaseRecord] {
        []
    }

    public func inspectRepository(repoRef: String) -> PluginInspectResult {
        let slug = repoRef
        let tier = "unknown"
        return PluginInspectResult(
            repoSlug: slug,
            pinnedCommitSHA: "",
            hostDerivedTier: tier,
            deliveryMode: .hermeticSourceBuild,
            attestationVerified: false,
            sdkProvenanceVerified: false,
            pluginID: "",
            name: slug,
            version: "0.0.0",
            summary: "No @helms-ai/plugin-installer@1 provider is bound.",
            license: "UNKNOWN",
            providedContracts: [],
            requestedCapabilities: [],
            uiSeams: [],
            compatible: false,
            requiresSdkRebuild: false,
            blockingReasons: ["No @helms-ai/plugin-installer@1 provider is bound."]
        )
    }

    public func installOrUpgrade(
        repoRef: String,
        approvedCapabilities: [String],
        projectID: String?
    ) -> PluginInstallReceipt {
        PluginInstallReceipt(
            ok: false,
            record: nil,
            processRunID: "installer-unavailable",
            processLogLines: ["No @helms-ai/plugin-installer@1 provider is bound for \(repoRef)."],
            errorCode: "UNAVAILABLE",
            summary: "Plugin installer provider unavailable."
        )
    }

    public func rollback(pluginID: String) -> PluginInstallReceipt {
        PluginInstallReceipt(
            ok: false,
            record: nil,
            processRunID: "installer-unavailable",
            processLogLines: ["Cannot roll back \(pluginID): no installer provider bound."],
            errorCode: "UNAVAILABLE",
            summary: "Plugin installer provider unavailable."
        )
    }

    public func setProjectEnabled(
        pluginID: String,
        projectID: String,
        enabled: Bool
    ) -> [InstalledPluginReleaseRecord] {
        []
    }

    public func uninstallTransparently(pluginID: String) -> PluginInstallReceipt {
        PluginInstallReceipt(
            ok: false,
            record: nil,
            processRunID: "installer-unavailable",
            processLogLines: ["Cannot uninstall \(pluginID): no installer provider bound."],
            errorCode: "UNAVAILABLE",
            summary: "Plugin installer provider unavailable."
        )
    }
}

/// Strictly typed singleton SPI port for `@helms-ai/plugin-installer@1`.
public struct PluginInstallerPort: Sendable {
    public static let contract = "@helms-ai/plugin-installer@1"
    public static let defaultRange = "^1.0.0"

    private struct PluginsWirePayload: Decodable {
        let plugins: [InstalledPluginReleaseRecord]?
        let records: [InstalledPluginReleaseRecord]?
    }

    private static let failClosedErrorCodes: Set<String> = [
        "DENIED",
        "SDK_PROVENANCE_FAILED",
        "NOT_BUILT_WITH_WORKSHOP_SDK",
        "TAMPERED_ARTIFACT_DIGEST",
        "UNTRUSTED_EXTERNAL_PREBUILT",
        "FORBIDDEN_BUILD_SCRIPT",
        "INCOMPATIBLE_UPGRADE",
        "SYSTEM_PLUGIN_PROTECTED",
        "NO_PREVIOUS_VERSION",
        "NOT_FOUND",
        "INVALID_PARAMS",
        "INVALID_REPO_SLUG"
    ]

    private let container: SpiContainer
    private let injectedProviders: [SpiProviderDescriptor]?
    private let explicitProvider: String?
    private let range: String
    private let fallback: any PluginInstallerFallback

    public init(
        container: SpiContainer = SpiContainer(),
        injectedProviders: [SpiProviderDescriptor]? = nil,
        explicitProvider: String? = nil,
        range: String = PluginInstallerPort.defaultRange,
        fallback: (any PluginInstallerFallback)? = nil
    ) {
        self.container = container
        self.injectedProviders = injectedProviders
        self.explicitProvider = explicitProvider
        self.range = range
        self.fallback = fallback ?? EmptyPluginInstallerFallback()
    }

    public func activePlan() -> SpiSelectionPlan {
        activePlan(requiredFeatures: [])
    }

    public func activePlan(requiredFeatures: [String]) -> SpiSelectionPlan {
        SpiContractPlanHelper.resolve(
            contract: Self.contract, cardinality: "singleton", range: range,
            requiredFeatures: requiredFeatures, container: container,
            injectedProviders: injectedProviders, explicitProvider: explicitProvider
        )
    }

    public func listCatalogAndInstalled() -> [InstalledPluginReleaseRecord] {
        guard let response = invoke(op: "list_installed", params: [:]),
              response.ok,
              let result = response.result,
              let records = decodeRecords(from: result) else {
            return fallback.listCatalogAndInstalled()
        }
        return records
    }

    public func inspectRepository(repoRef: String) -> PluginInspectResult {
        let params: [String: SpiJsonValue] = ["repoRef": .string(repoRef)]
        guard let response = invoke(op: "inspect_repo", params: params) else {
            return fallback.inspectRepository(repoRef: repoRef)
        }
        if response.ok,
           let result = response.result,
           let inspected = try? result.decode(PluginInspectResult.self) {
            return inspected
        }
        if let error = response.error, Self.failClosedErrorCodes.contains(error.code) {
            let slug = repoRef
            let tier = "unknown"
            return PluginInspectResult(
                repoSlug: slug,
                pinnedCommitSHA: "",
                hostDerivedTier: tier,
                deliveryMode: .hermeticSourceBuild,
                attestationVerified: false,
                sdkProvenanceVerified: false,
                pluginID: "",
                name: slug,
                version: "0.0.0",
                summary: error.message,
                license: "UNKNOWN",
                compatible: false,
                requiresSdkRebuild: false,
                blockingReasons: [error.message]
            )
        }
        return fallback.inspectRepository(repoRef: repoRef)
    }

    public func installOrUpgrade(
        repoRef: String,
        approvedCapabilities: [String] = [],
        projectID: String? = nil
    ) -> PluginInstallReceipt {
        var params: [String: SpiJsonValue] = [
            "repoRef": .string(repoRef),
            "approvedCapabilities": .array(approvedCapabilities.map { .string($0) })
        ]
        if let projectID {
            params["projectID"] = .string(projectID)
        }
        guard let response = invoke(op: "install_plugin", params: params) else {
            return fallback.installOrUpgrade(
                repoRef: repoRef,
                approvedCapabilities: approvedCapabilities,
                projectID: projectID
            )
        }
        if let receipt = decodeReceipt(from: response) {
            return receipt
        }
        if let error = response.error, Self.failClosedErrorCodes.contains(error.code) {
            return failedReceipt(error: error, processRunID: "spi-install-rejected")
        }
        return fallback.installOrUpgrade(
            repoRef: repoRef,
            approvedCapabilities: approvedCapabilities,
            projectID: projectID
        )
    }

    public func rollback(pluginID: String) -> PluginInstallReceipt {
        let params: [String: SpiJsonValue] = ["pluginID": .string(pluginID)]
        guard let response = invoke(op: "rollback_plugin", params: params) else {
            return fallback.rollback(pluginID: pluginID)
        }
        if let receipt = decodeReceipt(from: response) {
            return receipt
        }
        if let error = response.error, Self.failClosedErrorCodes.contains(error.code) {
            return failedReceipt(error: error, processRunID: "spi-rollback-rejected")
        }
        return fallback.rollback(pluginID: pluginID)
    }

    public func setProjectEnabled(
        pluginID: String,
        projectID: String,
        enabled: Bool
    ) -> [InstalledPluginReleaseRecord] {
        let params: [String: SpiJsonValue] = [
            "pluginID": .string(pluginID),
            "projectID": .string(projectID),
            "enabled": .bool(enabled)
        ]
        guard let response = invoke(op: "set_project_enabled", params: params) else {
            return fallback.setProjectEnabled(pluginID: pluginID, projectID: projectID, enabled: enabled)
        }
        if response.ok,
           let result = response.result,
           let records = decodeRecords(from: result) {
            return records
        }
        if let error = response.error, Self.failClosedErrorCodes.contains(error.code) {
            return listCatalogAndInstalled()
        }
        return fallback.setProjectEnabled(pluginID: pluginID, projectID: projectID, enabled: enabled)
    }

    public func uninstallTransparently(pluginID: String) -> PluginInstallReceipt {
        let params: [String: SpiJsonValue] = ["pluginID": .string(pluginID)]
        guard let response = invoke(op: "uninstall_plugin", params: params) else {
            return fallback.uninstallTransparently(pluginID: pluginID)
        }
        if let receipt = decodeReceipt(from: response) {
            return receipt
        }
        if let error = response.error, Self.failClosedErrorCodes.contains(error.code) {
            return failedReceipt(error: error, processRunID: "spi-uninstall-rejected")
        }
        return fallback.uninstallTransparently(pluginID: pluginID)
    }

    private func invoke(
        op: String,
        params: [String: SpiJsonValue],
        requiredFeatures: [String] = []
    ) -> SpiWireResponse? {
        guard let provider = activePlan(requiredFeatures: requiredFeatures).selected.first else {
            return nil
        }
        return try? container.transport.invoke(descriptor: provider, op: op, params: params)
    }

    private func decodeRecords(from result: SpiJsonValue) -> [InstalledPluginReleaseRecord]? {
        if let direct = try? result.decode([InstalledPluginReleaseRecord].self) {
            return direct
        }
        if let wrapped = try? result.decode(PluginsWirePayload.self) {
            return wrapped.plugins ?? wrapped.records
        }
        return nil
    }

    private func decodeReceipt(from response: SpiWireResponse) -> PluginInstallReceipt? {
        guard response.ok,
              let result = response.result,
              let receipt = try? result.decode(PluginInstallReceipt.self) else {
            return nil
        }
        return receipt
    }

    private func failedReceipt(error: SpiProviderError, processRunID: String) -> PluginInstallReceipt {
        PluginInstallReceipt(
            ok: false,
            record: nil,
            processRunID: processRunID,
            processLogLines: ["[\(error.code)] \(error.message)"],
            errorCode: error.code,
            summary: error.message
        )
    }
}
