// Generated from release.json and the public API snapshot.
public enum WorkshopSDKRelease {
    public static let version: String = stamp.sdkVersion
    public static let abiEpoch: Int = stamp.sdkAbiEpoch
    public static let interfaceDigest: String = stamp.sdkInterfaceSHA256

    private static let stamp: WorkshopPluginBuildStamp = {
        WorkshopPluginBuildStamp(
            sdkVersion: "0.10.23",
            sdkAbiEpoch: 2,
            sdkInterfaceSHA256: "bda0887f700228d1b98bfdb35dba26fda7b0153d60990e1096901bd3cd6451ea"
        )
    }()
}
