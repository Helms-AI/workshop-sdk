// Generated from release.json and the public API snapshot.
public enum WorkshopSDKRelease {
    public static let version: String = stamp.sdkVersion
    public static let abiEpoch: Int = stamp.sdkAbiEpoch
    public static let interfaceDigest: String = stamp.sdkInterfaceSHA256

    private static let stamp: WorkshopPluginBuildStamp = {
        WorkshopPluginBuildStamp(
            sdkVersion: "0.10.21",
            sdkAbiEpoch: 2,
            sdkInterfaceSHA256: "b09bca4bba5138b060a968a4210d2c43aaac68c62e2a462ea04181070eb762f7"
        )
    }()
}
