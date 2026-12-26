// Generated from release.json and the public API snapshot.
public enum WorkshopSDKRelease {
    public static let version: String = stamp.sdkVersion
    public static let abiEpoch: Int = stamp.sdkAbiEpoch
    public static let interfaceDigest: String = stamp.sdkInterfaceSHA256

    private static let stamp: WorkshopPluginBuildStamp = {
        WorkshopPluginBuildStamp(
            sdkVersion: "0.10.28",
            sdkAbiEpoch: 2,
            sdkInterfaceSHA256: "c4523bcd80ba64e8c298842f1be345995dd3dd4e8a8ea415cb9a0b3b64d61f2e"
        )
    }()
}
