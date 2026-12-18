// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "UIBase",
    platforms: [.macOS(.v14)],
    products: [
        .library(
            name: "UIBase",
            targets: ["UIBase"]
        )
    ],
    targets: [
        .target(
            name: "UIBase"
        ),
        .testTarget(
            name: "UIBaseTests",
            dependencies: ["UIBase"]
        ),
    ],
    swiftLanguageModes: [.v6]
)
