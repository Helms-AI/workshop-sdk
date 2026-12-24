// Generated from release.json and the public API snapshot.
public enum WorkshopSDKRelease {
    public static let version: String = stamp.sdkVersion
    public static let abiEpoch: Int = stamp.sdkAbiEpoch
    public static let interfaceDigest: String = stamp.sdkInterfaceSHA256

    private static let stamp: WorkshopPluginBuildStamp = {
        WorkshopPluginBuildStamp(
            sdkVersion: "0.10.23",
            sdkAbiEpoch: 2,
            sdkInterfaceSHA256: "86e4fc06247d354907bc2d735e09aa8e6a8d468e2e6a38a3dbd8942fd6c8705e"
        )
    }()
}
