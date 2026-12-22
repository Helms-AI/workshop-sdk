// Generated from release.json and the public API snapshot.
public enum WorkshopSDKRelease {
    public static let version: String = stamp.sdkVersion
    public static let abiEpoch: Int = stamp.sdkAbiEpoch
    public static let interfaceDigest: String = stamp.sdkInterfaceSHA256

    private static let stamp: WorkshopPluginBuildStamp = {
        WorkshopPluginBuildStamp(
            sdkVersion: "0.10.14",
            sdkAbiEpoch: 2,
            sdkInterfaceSHA256: "078699573505120cfe6700773fa51253dee5b267e580b9a5ac9a743c0e05238c"
        )
    }()
}
