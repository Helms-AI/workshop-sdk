// Generated from release.json and the public API snapshot.
public enum WorkshopSDKRelease {
    public static let version: String = stamp.sdkVersion
    public static let abiEpoch: Int = stamp.sdkAbiEpoch
    public static let interfaceDigest: String = stamp.sdkInterfaceSHA256

    private static let stamp: WorkshopPluginBuildStamp = {
        WorkshopPluginBuildStamp(
            sdkVersion: "0.10.25",
            sdkAbiEpoch: 2,
            sdkInterfaceSHA256: "6c2bb07b1bfd493fcb5c25e003b1c4e5973ac0601b1ce66ec63d1096fcb62d66"
        )
    }()
}
