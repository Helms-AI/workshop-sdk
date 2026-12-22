// Generated from release.json and the public API snapshot.
public enum WorkshopSDKRelease {
    public static let version: String = stamp.sdkVersion
    public static let abiEpoch: Int = stamp.sdkAbiEpoch
    public static let interfaceDigest: String = stamp.sdkInterfaceSHA256

    private static let stamp: WorkshopPluginBuildStamp = {
        WorkshopPluginBuildStamp(
            sdkVersion: "0.10.10",
            sdkAbiEpoch: 2,
            sdkInterfaceSHA256: "6ef8e97c8439018c134d719c4c0adef1591c7b7478a678c515188c6224044e7d"
        )
    }()
}
