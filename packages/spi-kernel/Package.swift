// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SPIKernel",
    platforms: [.macOS(.v14)],
    products: [
        .library(
            name: "SPIKernel",
            targets: ["SPIKernel"]
        )
    ],
    targets: [
        .target(
            name: "SPIKernel"
        ),
        .testTarget(
            name: "SPIKernelTests",
            dependencies: ["SPIKernel"]
        ),
    ],
    swiftLanguageModes: [.v6]
)
