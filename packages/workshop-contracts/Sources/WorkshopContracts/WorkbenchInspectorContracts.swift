import Foundation

/// Base functionality contract shared by Debug Mode, Developer Mode, and any custom workbench inspection plugin.
/// Modes compose capabilities from `InspectorCapabilityFeature` so features can be added or removed cleanly per mode.
public enum WorkbenchInspectorBaseContract {
    public static let contractID = "ade/workbench-inspector-base@1"

    /// Core inspection capabilities shared across both Debug Mode and Developer Mode.
    public static let sharedFeatures: Set<InspectorCapabilityFeature> = [
        .layersDrawer,
        .propertiesDrawer,
        .servicesDrawer,
        .wireTap,
        .serviceProbe,
        .serviceZoom,
        .hotSwap
    ]
}

/// Versioned contract for Developer Mode, extending `ade/workbench-inspector-base@1`.
public enum DeveloperModeContract {
    public static let contractID = "ade/developer-mode@0.1"
    public static let baseContractID = WorkbenchInspectorBaseContract.contractID

    /// Default capabilities enabled in Developer Mode (omits visual boundary overlays & fault injection by default).
    public static let defaultFeatures: Set<InspectorCapabilityFeature> =
        WorkbenchInspectorBaseContract.sharedFeatures.union([
            .slotAuthoring,
            .bindingSnippets
        ])

    public static let descriptor = ProviderDescriptor(
        id: "helms.developer-mode",
        contract: contractID,
        version: "0.1.0",
        features: ["render"] + defaultFeatures.map(\.rawValue).sorted(),
        backing: .live
    )
}

/// Composable feature profile enabling any mode plugin to add or remove capabilities cleanly.
public struct InspectorModeProfile: Codable, Equatable, Hashable, Sendable {
    public let modeContract: String
    public let baseContract: String
    public var features: Set<InspectorCapabilityFeature>

    public init(
        modeContract: String,
        baseContract: String = WorkbenchInspectorBaseContract.contractID,
        features: Set<InspectorCapabilityFeature>
    ) {
        self.modeContract = modeContract
        self.baseContract = baseContract
        self.features = features
    }

    public func contains(_ feature: InspectorCapabilityFeature) -> Bool {
        features.contains(feature)
    }

    public func adding(_ feature: InspectorCapabilityFeature) -> InspectorModeProfile {
        var copy = self
        copy.features.insert(feature)
        return copy
    }

    public func removing(_ feature: InspectorCapabilityFeature) -> InspectorModeProfile {
        var copy = self
        copy.features.remove(feature)
        return copy
    }

    public static let debugMode = InspectorModeProfile(
        modeContract: DebugInspectorContract.contractID,
        features: InspectorCapabilityFeature.debugModeDefault
    )

    public static let developerMode = InspectorModeProfile(
        modeContract: DeveloperModeContract.contractID,
        features: DeveloperModeContract.defaultFeatures
    )
}
