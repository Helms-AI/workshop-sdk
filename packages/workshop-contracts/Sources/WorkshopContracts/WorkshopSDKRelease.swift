// Generated from release.json and the public API snapshot.
public enum WorkshopSDKRelease {
    public static let version: String = stamp.sdkVersion
    public static let abiEpoch: Int = stamp.sdkAbiEpoch
    public static let interfaceDigest: String = stamp.sdkInterfaceSHA256

    private static let stamp: WorkshopPluginBuildStamp = {
        WorkshopPluginBuildStamp(
            sdkVersion: "0.10.25",
            sdkAbiEpoch: 2,
            sdkInterfaceSHA256: "92fb8c6e86c30208a6d3234f665fd75d5dc1a0f0d61bfcf5d9fd7ce4bcbbb6fd"
        )
    }()
}
