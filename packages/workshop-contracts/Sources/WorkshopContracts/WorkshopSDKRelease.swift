// Generated from release.json and the public API snapshot.
public enum WorkshopSDKRelease {
    public static let version: String = stamp.sdkVersion
    public static let abiEpoch: Int = stamp.sdkAbiEpoch
    public static let interfaceDigest: String = stamp.sdkInterfaceSHA256

    private static let stamp: WorkshopPluginBuildStamp = {
        WorkshopPluginBuildStamp(
            sdkVersion: "0.10.14",
            sdkAbiEpoch: 2,
            sdkInterfaceSHA256: "7e8b88bfdfd61a0910371d100bf8e0b0a46dc05412e91ed091cc90bcf490c3af"
        )
    }()
}
