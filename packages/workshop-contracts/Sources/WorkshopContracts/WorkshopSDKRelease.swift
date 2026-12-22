// Generated from release.json and the public API snapshot.
public enum WorkshopSDKRelease {
    public static let version: String = stamp.sdkVersion
    public static let abiEpoch: Int = stamp.sdkAbiEpoch
    public static let interfaceDigest: String = stamp.sdkInterfaceSHA256

    private static let stamp: WorkshopPluginBuildStamp = {
        WorkshopPluginBuildStamp(
            sdkVersion: "0.10.16",
            sdkAbiEpoch: 2,
            sdkInterfaceSHA256: "79eb5297f49243a5ce299163e6d62789828f1f722c577cebf62559c67fe09f71"
        )
    }()
}
