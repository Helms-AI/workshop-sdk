// Generated from release.json and the public API snapshot.
public enum WorkshopSDKRelease {
    public static let version: String = stamp.sdkVersion
    public static let abiEpoch: Int = stamp.sdkAbiEpoch
    public static let interfaceDigest: String = stamp.sdkInterfaceSHA256

    private static let stamp: WorkshopPluginBuildStamp = {
        WorkshopPluginBuildStamp(
            sdkVersion: "0.10.23",
            sdkAbiEpoch: 2,
            sdkInterfaceSHA256: "b7585bb65eae5692291009f8a5a2b04e79af452b5db8b493b9762e4d446df4c3"
        )
    }()
}
