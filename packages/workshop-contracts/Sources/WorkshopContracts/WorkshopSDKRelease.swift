// Generated from release.json and the public API snapshot.
public enum WorkshopSDKRelease {
    public static let version: String = stamp.sdkVersion
    public static let abiEpoch: Int = stamp.sdkAbiEpoch
    public static let interfaceDigest: String = stamp.sdkInterfaceSHA256

    private static let stamp: WorkshopPluginBuildStamp = {
        WorkshopPluginBuildStamp(
            sdkVersion: "0.10.26",
            sdkAbiEpoch: 2,
            sdkInterfaceSHA256: "ea4534ce9c631904cc9d6d89b1fe2cc910706be750eac3b588a60bec0366a983"
        )
    }()
}
