// Generated from release.json and the public API snapshot.
public enum WorkshopSDKRelease {
    public static let version: String = stamp.sdkVersion
    public static let abiEpoch: Int = stamp.sdkAbiEpoch
    public static let interfaceDigest: String = stamp.sdkInterfaceSHA256

    private static let stamp: WorkshopPluginBuildStamp = {
        WorkshopPluginBuildStamp(
            sdkVersion: "0.10.3",
            sdkAbiEpoch: 2,
            sdkInterfaceSHA256: "b3564114a84ef4be69a1992e8911720fdb012299844470f1358903a98fd7831f"
        )
    }()
}
