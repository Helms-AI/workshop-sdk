// Generated from release.json and the public API snapshot.
public enum WorkshopSDKRelease {
    public static let version: String = stamp.sdkVersion
    public static let abiEpoch: Int = stamp.sdkAbiEpoch
    public static let interfaceDigest: String = stamp.sdkInterfaceSHA256

    private static let stamp: WorkshopPluginBuildStamp = {
        WorkshopPluginBuildStamp(
            sdkVersion: "0.10.14",
            sdkAbiEpoch: 2,
            sdkInterfaceSHA256: "a3c9ab9c92c2a59f403a5d45920bb8a6dc5e026edc4a669a9aff8449b76e8cbc"
        )
    }()
}
