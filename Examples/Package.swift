// swift-tools-version: 6.0
import PackageDescription

let sdk = "workshop-sdk"
let package = Package(
    name: "IndependentExamples",
    platforms: [.macOS(.v14)],
    dependencies: [.package(name: sdk, path: "..")],
    targets: [
        .executableTarget(name: "PanelExample", dependencies: [
            .product(name: "WorkshopContracts", package: sdk),
            .product(name: "WorkshopKit", package: sdk),
            .product(name: "WorkshopPanels", package: sdk),
            .product(name: "WorkshopTheme", package: sdk),
            .product(name: "WorkshopUI", package: sdk),
            .product(name: "UIBase", package: sdk)
        ]),
        .executableTarget(name: "ProviderExample", dependencies: [
            .product(name: "SPIKernel", package: sdk),
            .product(name: "WorkshopContracts", package: sdk),
            .product(name: "WorkshopKit", package: sdk)
        ]),
        .executableTarget(name: "CommandExample", dependencies: [
            .product(name: "WorkshopContracts", package: sdk),
            .product(name: "WorkshopKit", package: sdk)
        ])
    ],
    swiftLanguageModes: [.v6]
)
