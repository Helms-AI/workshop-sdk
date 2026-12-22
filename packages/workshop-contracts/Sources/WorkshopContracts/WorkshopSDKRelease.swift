// Generated from release.json and the public API snapshot.
public enum WorkshopSDKRelease {
    public static let version: String = stamp.sdkVersion
    public static let abiEpoch: Int = stamp.sdkAbiEpoch
    public static let interfaceDigest: String = stamp.sdkInterfaceSHA256

    private static let stamp: WorkshopPluginBuildStamp = {
        WorkshopPluginBuildStamp(
            sdkVersion: "0.10.9",
            sdkAbiEpoch: 2,
            sdkInterfaceSHA256: "83376042bc33122ce626078d26f987509115c3c13d8fdec0fb36667752fdfefb"
        )
    }()
}
