// swift-tools-version: 6.0
// Generated from release.json by tools/release.py.
import PackageDescription

let package = Package(
    name: "WorkshopSDK",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "WorkshopSDK", type: .dynamic, targets: ["UIBase", "WorkshopTheme", "SPIKernel", "WorkshopContracts", "WorkshopUI", "WorkshopPanels", "WorkshopPanelsV4", "WorkshopKit", "WorkshopManifest", "WorkshopBindings"]),
        .library(name: "UIBase", targets: ["UIBase"]),
        .library(name: "WorkshopTheme", targets: ["WorkshopTheme"]),
        .library(name: "SPIKernel", targets: ["SPIKernel"]),
        .library(name: "WorkshopContracts", targets: ["WorkshopContracts"]),
        .library(name: "WorkshopUI", targets: ["WorkshopUI"]),
        .library(name: "WorkshopPanels", targets: ["WorkshopPanels"]),
        .library(name: "WorkshopPanelsV4", targets: ["WorkshopPanelsV4"]),
        .library(name: "WorkshopKit", targets: ["WorkshopKit"]),
        .library(name: "WorkshopMCP", targets: ["WorkshopMCP"]),
        .library(name: "WorkshopManifest", targets: ["WorkshopManifest"]),
        .executable(name: "workshop-manifest", targets: ["ManifestCLI"]),
        .library(name: "WorkshopBindings", targets: ["WorkshopBindings"]),
    ],
    targets: [
        .target(name: "UIBase", dependencies: [], path: "packages/ui-base/Sources/UIBase"),
        .testTarget(name: "UIBaseTests", dependencies: ["UIBase"], path: "packages/ui-base/Tests/UIBaseTests"),
        .target(name: "WorkshopTheme", dependencies: [], path: "packages/workshop-theme/Sources/WorkshopTheme"),
        .testTarget(name: "WorkshopThemeTests", dependencies: ["WorkshopTheme"], path: "packages/workshop-theme/Tests/WorkshopThemeTests"),
        .target(name: "SPIKernel", dependencies: [], path: "packages/spi-kernel/Sources/SPIKernel"),
        .testTarget(name: "SPIKernelTests", dependencies: ["SPIKernel"], path: "packages/spi-kernel/Tests/SPIKernelTests"),
        .target(name: "WorkshopContracts", dependencies: ["WorkshopTheme"], path: "packages/workshop-contracts/Sources/WorkshopContracts"),
        .testTarget(name: "WorkshopContractsTests", dependencies: ["WorkshopContracts", "WorkshopTheme"], path: "packages/workshop-contracts/Tests/WorkshopContractsTests"),
        .target(name: "WorkshopUI", dependencies: ["UIBase", "WorkshopTheme"], path: "packages/workshop-ui/Sources/WorkshopUI"),
        .testTarget(name: "WorkshopUITests", dependencies: ["WorkshopUI", "UIBase", "WorkshopTheme"], path: "packages/workshop-ui/Tests/WorkshopUITests"),
        .target(name: "WorkshopPanels", dependencies: ["UIBase", "WorkshopTheme", "WorkshopUI", "WorkshopContracts"], path: "packages/workshop-panels/Sources/WorkshopPanels"),
        .testTarget(name: "WorkshopPanelsTests", dependencies: ["WorkshopPanels", "UIBase", "WorkshopTheme", "WorkshopUI", "WorkshopContracts"], path: "packages/workshop-panels/Tests/WorkshopPanelsTests"),
        .target(name: "WorkshopPanelsV4", dependencies: ["UIBase", "WorkshopTheme", "WorkshopUI", "WorkshopContracts", "WorkshopPanels"], path: "packages/workshop-panels-v4/Sources/WorkshopPanelsV4"),
        .testTarget(name: "WorkshopPanelsV4Tests", dependencies: ["WorkshopPanelsV4", "UIBase", "WorkshopTheme", "WorkshopUI", "WorkshopContracts", "WorkshopPanels"], path: "packages/workshop-panels-v4/Tests/WorkshopPanelsV4Tests"),
        .target(name: "WorkshopKit", dependencies: ["WorkshopContracts", "WorkshopTheme"], path: "packages/workshop-kit/Sources/WorkshopKit"),
        .testTarget(name: "WorkshopKitTests", dependencies: ["WorkshopKit", "WorkshopContracts", "WorkshopTheme"], path: "packages/workshop-kit/Tests/WorkshopKitTests"),
        .target(name: "WorkshopMCP", dependencies: [], path: "packages/workshop-kit/Sources/WorkshopMCP"),
        .testTarget(name: "WorkshopMCPTests", dependencies: ["WorkshopMCP"], path: "packages/workshop-kit/Tests/WorkshopMCPTests"),
        .target(name: "WorkshopManifest", dependencies: [], path: "packages/workshop-manifest/Sources/WorkshopManifest"),
        .testTarget(name: "WorkshopManifestTests", dependencies: ["WorkshopManifest"], path: "packages/workshop-manifest/Tests/WorkshopManifestTests", resources: [.copy("Fixtures")]),
        .executableTarget(name: "ManifestCLI", dependencies: ["WorkshopManifest"], path: "packages/workshop-manifest/Sources/ManifestCLI"),
        .target(name: "WorkshopBindings", dependencies: ["WorkshopManifest", "WorkshopContracts"], path: "packages/workshop-bindings/Sources/WorkshopBindings"),
        .testTarget(name: "WorkshopBindingsTests", dependencies: ["WorkshopBindings", "WorkshopManifest", "WorkshopContracts"], path: "packages/workshop-bindings/Tests/WorkshopBindingsTests", resources: [.copy("Fixtures")]),
    ],
    swiftLanguageModes: [.v6]
)
