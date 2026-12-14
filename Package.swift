// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "AgyQuotaBar",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "AgyQuotaCore", targets: ["AgyQuotaCore"]),
        .executable(name: "AgyQuotaBar", targets: ["AgyQuotaBar"]),
        .executable(name: "AgyQuotaSelfTest", targets: ["AgyQuotaSelfTest"])
    ],
    targets: [
        .target(
            name: "AgyQuotaCore",
            path: "Sources/AgyQuotaCore"
        ),
        .executableTarget(
            name: "AgyQuotaBar",
            dependencies: ["AgyQuotaCore"],
            path: "Sources/AgyQuotaBar"
        ),
        .executableTarget(
            name: "AgyQuotaSelfTest",
            dependencies: ["AgyQuotaCore"],
            path: "Sources/AgyQuotaSelfTest"
        )
    ]
)
