import Foundation
import WorkshopContracts

/// Authoring diagnostics for legacy package manifests.
public enum WorkshopPluginBuildError: Error, Equatable, Sendable {
    case invalidSchema(String)
    case invalidPluginID(String)
    case invalidVersion(String)
    case missingSdkInterfaceDigest
    case incompatibleSDK
    case invalidContractNamespace(String)
    case mismatchedContributionOwner(expected: String, actual: String)
    case invalidSlashCommand(String)
}

/// Lints a workshop-plugin@1 declaration without producing an artifact or an attestation.
/// This checks only the identities and contributions. It grants no installation rights.
public enum WorkshopPluginBuilder {
    public static func validateManifest(_ manifest: WorkshopPluginPackageManifest) throws {
        guard manifest.schema == WorkshopPluginPackageManifest.schemaID else {
            throw WorkshopPluginBuildError.invalidSchema(manifest.schema)
        }

        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-")
        guard (1...128).contains(manifest.id.utf8.count), manifest.id.unicodeScalars.allSatisfy(allowed.contains),
              !manifest.id.hasPrefix("."), !manifest.id.hasSuffix("."), !manifest.id.contains("..") else {
            throw WorkshopPluginBuildError.invalidPluginID(manifest.id)
        }

        guard WorkshopCompatibilitySolver.isValidVersion(manifest.version) else {
            throw WorkshopPluginBuildError.invalidVersion(manifest.version)
        }

        let stamp = manifest.buildStamp
        guard !stamp.sdkInterfaceSHA256.isEmpty else { throw WorkshopPluginBuildError.missingSdkInterfaceDigest }
        guard stamp.sdkVersion == WorkshopSDKRelease.version,
              stamp.sdkAbiEpoch == WorkshopSDKRelease.abiEpoch,
              stamp.sdkInterfaceSHA256 == WorkshopSDKRelease.interfaceDigest else {
            throw WorkshopPluginBuildError.incompatibleSDK
        }

        for provided in manifest.providedContracts {
            let trimmed = provided.contract.trimmingCharacters(in: .whitespacesAndNewlines)
            guard trimmed == provided.contract, !trimmed.isEmpty,
                  trimmed.contains("@"),
                  !trimmed.contains(" "),
                  !trimmed.contains("..") else {
                throw WorkshopPluginBuildError.invalidContractNamespace(provided.contract)
            }
            guard WorkshopCompatibilitySolver.isValidVersion(provided.version) else {
                throw WorkshopPluginBuildError.invalidVersion(provided.version)
            }
        }

        for stage in manifest.stages {
            guard stage.pluginID == manifest.id else {
                throw WorkshopPluginBuildError.mismatchedContributionOwner(expected: manifest.id, actual: stage.pluginID)
            }
            guard !stage.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw WorkshopPluginBuildError.invalidContractNamespace(stage.id)
            }
        }

        for slash in manifest.slashCommands {
            guard slash.pluginID == manifest.id else {
                throw WorkshopPluginBuildError.mismatchedContributionOwner(expected: manifest.id, actual: slash.pluginID)
            }
            guard slash.command.hasPrefix("/"), slash.command.count > 1, !slash.command.contains(" ") else {
                throw WorkshopPluginBuildError.invalidSlashCommand(slash.command)
            }
        }
    }
}
