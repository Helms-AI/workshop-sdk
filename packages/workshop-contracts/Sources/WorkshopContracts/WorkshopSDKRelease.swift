// Generated from release.json and the public API snapshot.
public enum WorkshopSDKRelease {
    public static let version: String = stamp.sdkVersion
    public static let abiEpoch: Int = stamp.sdkAbiEpoch
    public static let interfaceDigest: String = stamp.sdkInterfaceSHA256

    private static let stamp: WorkshopPluginBuildStamp = {
        WorkshopPluginBuildStamp(
            sdkVersion: "0.10.17",
            sdkAbiEpoch: 2,
            sdkInterfaceSHA256: "86107b9fce2fe6d2152b15ebdd5cf54120a50490a40eb48b6656f2077c752f20"
        )
    }()
}
