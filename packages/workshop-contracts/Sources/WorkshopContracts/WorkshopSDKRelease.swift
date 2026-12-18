// Generated from release.json and the public API snapshot.
public enum WorkshopSDKRelease {
    public static let version: String = stamp.sdkVersion
    public static let abiEpoch: Int = stamp.sdkAbiEpoch
    public static let interfaceDigest: String = stamp.sdkInterfaceSHA256

    private static let stamp: WorkshopPluginBuildStamp = {
        WorkshopPluginBuildStamp(
            sdkVersion: "0.10.0",
            sdkAbiEpoch: 2,
            sdkInterfaceSHA256: "4d070361b001f64e68f2d1a13b8e9f976a5b8fd73822e61e1977d9f69d31d1b0"
        )
    }()
}
