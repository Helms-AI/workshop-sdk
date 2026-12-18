// Generated from release.json and the public API snapshot.
public enum WorkshopSDKRelease {
    public static let version: String = stamp.sdkVersion
    public static let abiEpoch: Int = stamp.sdkAbiEpoch
    public static let interfaceDigest: String = stamp.sdkInterfaceSHA256

    private static let stamp: WorkshopPluginBuildStamp = {
        WorkshopPluginBuildStamp(
            sdkVersion: "0.10.3",
            sdkAbiEpoch: 2,
            sdkInterfaceSHA256: "6c6719768272d2ed80d7b92e134c619c272f4e6c949f138893168f6840cde85a"
        )
    }()
}
