// Generated from release.json and the public API snapshot.
public enum WorkshopSDKRelease {
    public static let version: String = stamp.sdkVersion
    public static let abiEpoch: Int = stamp.sdkAbiEpoch
    public static let interfaceDigest: String = stamp.sdkInterfaceSHA256

    private static let stamp: WorkshopPluginBuildStamp = {
        WorkshopPluginBuildStamp(
            sdkVersion: "0.10.30",
            sdkAbiEpoch: 2,
            sdkInterfaceSHA256: "5d9bf2b88669bc7eb8023b6978b30395436a048e01e8ea453ebe157c486579e0"
        )
    }()
}
