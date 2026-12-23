// Generated from release.json and the public API snapshot.
public enum WorkshopSDKRelease {
    public static let version: String = stamp.sdkVersion
    public static let abiEpoch: Int = stamp.sdkAbiEpoch
    public static let interfaceDigest: String = stamp.sdkInterfaceSHA256

    private static let stamp: WorkshopPluginBuildStamp = {
        WorkshopPluginBuildStamp(
            sdkVersion: "0.10.22",
            sdkAbiEpoch: 2,
            sdkInterfaceSHA256: "4e5cd783d7888b58499e0d3ff296634af4234410b4415aa51f0208678a874462"
        )
    }()
}
