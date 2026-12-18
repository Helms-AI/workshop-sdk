// Generated from release.json and the public API snapshot.
public enum WorkshopSDKRelease {
    public static let version: String = stamp.sdkVersion
    public static let abiEpoch: Int = stamp.sdkAbiEpoch
    public static let interfaceDigest: String = stamp.sdkInterfaceSHA256

    private static let stamp: WorkshopPluginBuildStamp = {
        WorkshopPluginBuildStamp(
            sdkVersion: "0.10.2",
            sdkAbiEpoch: 2,
            sdkInterfaceSHA256: "e760d298eb5d4e3cf0ef605ed9e5114b5edb8b2ef4f9cd165fa3052803912d63"
        )
    }()
}
