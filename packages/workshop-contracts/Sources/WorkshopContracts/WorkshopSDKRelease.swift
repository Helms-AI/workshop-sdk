// Generated from release.json and the public API snapshot.
public enum WorkshopSDKRelease {
    public static let version: String = stamp.sdkVersion
    public static let abiEpoch: Int = stamp.sdkAbiEpoch
    public static let interfaceDigest: String = stamp.sdkInterfaceSHA256

    private static let stamp: WorkshopPluginBuildStamp = {
        WorkshopPluginBuildStamp(
            sdkVersion: "0.10.21",
            sdkAbiEpoch: 2,
            sdkInterfaceSHA256: "db4be4c7a46fef91f84c93908cf15cd2226e4524663049417053fdddced7dd89"
        )
    }()
}
