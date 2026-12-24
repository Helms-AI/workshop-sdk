// Generated from release.json and the public API snapshot.
public enum WorkshopSDKRelease {
    public static let version: String = stamp.sdkVersion
    public static let abiEpoch: Int = stamp.sdkAbiEpoch
    public static let interfaceDigest: String = stamp.sdkInterfaceSHA256

    private static let stamp: WorkshopPluginBuildStamp = {
        WorkshopPluginBuildStamp(
            sdkVersion: "0.10.23",
            sdkAbiEpoch: 2,
            sdkInterfaceSHA256: "c844221f443407fc12892e99b79213887eaf324dcbc7ffb620495deb10422650"
        )
    }()
}
