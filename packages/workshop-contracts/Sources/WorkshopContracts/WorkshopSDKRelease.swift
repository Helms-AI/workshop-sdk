// Generated from release.json and the public API snapshot.
public enum WorkshopSDKRelease {
    public static let version: String = stamp.sdkVersion
    public static let abiEpoch: Int = stamp.sdkAbiEpoch
    public static let interfaceDigest: String = stamp.sdkInterfaceSHA256

    private static let stamp: WorkshopPluginBuildStamp = {
        WorkshopPluginBuildStamp(
            sdkVersion: "0.10.13",
            sdkAbiEpoch: 2,
            sdkInterfaceSHA256: "f1155846da68accd1418e0706849358e0ee6202ef1c5895a91380d3feac9554a"
        )
    }()
}
