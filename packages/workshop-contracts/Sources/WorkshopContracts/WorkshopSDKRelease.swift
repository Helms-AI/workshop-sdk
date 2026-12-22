// Generated from release.json and the public API snapshot.
public enum WorkshopSDKRelease {
    public static let version: String = stamp.sdkVersion
    public static let abiEpoch: Int = stamp.sdkAbiEpoch
    public static let interfaceDigest: String = stamp.sdkInterfaceSHA256

    private static let stamp: WorkshopPluginBuildStamp = {
        WorkshopPluginBuildStamp(
            sdkVersion: "0.10.11",
            sdkAbiEpoch: 2,
            sdkInterfaceSHA256: "ff6e5ea269045f9dd1ded2fe9f735bd9b1d756449caeeb9f1fde0f11f91ab4de"
        )
    }()
}
