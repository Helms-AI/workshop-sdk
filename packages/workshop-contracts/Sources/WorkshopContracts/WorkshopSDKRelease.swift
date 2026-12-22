// Generated from release.json and the public API snapshot.
public enum WorkshopSDKRelease {
    public static let version: String = stamp.sdkVersion
    public static let abiEpoch: Int = stamp.sdkAbiEpoch
    public static let interfaceDigest: String = stamp.sdkInterfaceSHA256

    private static let stamp: WorkshopPluginBuildStamp = {
        WorkshopPluginBuildStamp(
            sdkVersion: "0.10.19",
            sdkAbiEpoch: 2,
            sdkInterfaceSHA256: "a5ffff2e52a76ad9b1f1c863c1ac1d87b1f00694a56a08e08a82e5335096e9b4"
        )
    }()
}
