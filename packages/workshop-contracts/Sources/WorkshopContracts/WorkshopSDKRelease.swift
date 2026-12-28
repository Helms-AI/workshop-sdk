// Generated from release.json and the public API snapshot.
public enum WorkshopSDKRelease {
    public static let version: String = stamp.sdkVersion
    public static let abiEpoch: Int = stamp.sdkAbiEpoch
    public static let interfaceDigest: String = stamp.sdkInterfaceSHA256

    private static let stamp: WorkshopPluginBuildStamp = {
        WorkshopPluginBuildStamp(
            sdkVersion: "0.10.31",
            sdkAbiEpoch: 2,
            sdkInterfaceSHA256: "6450688237bf7b5ed7d41896c3e6f6645bb36acb9669df1a9d16b4cb718f06c5"
        )
    }()
}
