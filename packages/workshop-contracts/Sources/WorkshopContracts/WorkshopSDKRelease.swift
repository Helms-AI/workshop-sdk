// Generated from release.json and the public API snapshot.
public enum WorkshopSDKRelease {
    public static let version: String = stamp.sdkVersion
    public static let abiEpoch: Int = stamp.sdkAbiEpoch
    public static let interfaceDigest: String = stamp.sdkInterfaceSHA256

    private static let stamp: WorkshopPluginBuildStamp = {
        WorkshopPluginBuildStamp(
            sdkVersion: "0.10.15",
            sdkAbiEpoch: 2,
            sdkInterfaceSHA256: "3635fcb0426ba4c93937d5f6ac4fdcc02128ccc66535a3bab951b3e74a491e0d"
        )
    }()
}
