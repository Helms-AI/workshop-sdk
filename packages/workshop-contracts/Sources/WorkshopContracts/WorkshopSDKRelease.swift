// Generated from release.json and the public API snapshot.
public enum WorkshopSDKRelease {
    public static let version: String = stamp.sdkVersion
    public static let abiEpoch: Int = stamp.sdkAbiEpoch
    public static let interfaceDigest: String = stamp.sdkInterfaceSHA256

    private static let stamp: WorkshopPluginBuildStamp = {
        WorkshopPluginBuildStamp(
            sdkVersion: "0.10.14",
            sdkAbiEpoch: 2,
            sdkInterfaceSHA256: "79c8474928cb65843aa3511be38da3e1b8cc7a542a1ba837713f99ac78b2e885"
        )
    }()
}
