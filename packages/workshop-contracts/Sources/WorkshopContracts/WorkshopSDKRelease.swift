// Generated from release.json and the public API snapshot.
public enum WorkshopSDKRelease {
    public static let version: String = stamp.sdkVersion
    public static let abiEpoch: Int = stamp.sdkAbiEpoch
    public static let interfaceDigest: String = stamp.sdkInterfaceSHA256

    private static let stamp: WorkshopPluginBuildStamp = {
        WorkshopPluginBuildStamp(
            sdkVersion: "0.10.28",
            sdkAbiEpoch: 2,
            sdkInterfaceSHA256: "8d1c7dd22b5084476e0aa052adcb4a5751bc82e073da863fff6ef34d54c700dc"
        )
    }()
}
