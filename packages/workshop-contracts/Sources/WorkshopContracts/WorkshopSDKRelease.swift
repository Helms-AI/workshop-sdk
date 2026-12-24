// Generated from release.json and the public API snapshot.
public enum WorkshopSDKRelease {
    public static let version: String = stamp.sdkVersion
    public static let abiEpoch: Int = stamp.sdkAbiEpoch
    public static let interfaceDigest: String = stamp.sdkInterfaceSHA256

    private static let stamp: WorkshopPluginBuildStamp = {
        WorkshopPluginBuildStamp(
            sdkVersion: "0.10.23",
            sdkAbiEpoch: 2,
            sdkInterfaceSHA256: "f3169e18bcf14eb171f44c74799fd4151d57a75868fd24f9cb76b2563971588c"
        )
    }()
}
