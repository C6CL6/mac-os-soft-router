// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "MacMiniVPNGatewayApp",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "LicenseCore", targets: ["LicenseCore"]),
        .executable(name: "MockPaymentServer", targets: ["MockPaymentServer"]),
        .executable(name: "MacMiniVPNGatewayApp", targets: ["MacMiniVPNGatewayApp"])
    ],
    targets: [
        .target(
            name: "LicenseCore",
            path: "Sources/LicenseCore"
        ),
        .target(
            name: "LicenseIssuerCore",
            dependencies: ["LicenseCore"],
            path: "Sources/LicenseIssuerCore"
        ),
        .target(
            name: "TestPaymentCore",
            dependencies: ["LicenseCore", "LicenseIssuerCore"],
            path: "Sources/TestPaymentCore"
        ),
        .executableTarget(
            name: "LicenseIssuer",
            dependencies: ["LicenseCore", "LicenseIssuerCore"],
            path: "Sources/LicenseIssuer"
        ),
        .executableTarget(
            name: "TestPaymentKeyTool",
            dependencies: ["TestPaymentCore"],
            path: "Sources/TestPaymentKeyTool"
        ),
        .executableTarget(
            name: "MockPaymentServer",
            dependencies: ["LicenseCore", "LicenseIssuerCore", "TestPaymentCore"],
            path: "Sources/MockPaymentServer"
        ),
        .executableTarget(
            name: "MacMiniVPNGatewayApp",
            dependencies: ["LicenseCore"],
            path: "Sources/MacMiniVPNGatewayApp"
        ),
        .testTarget(
            name: "LicenseCoreTests",
            dependencies: ["LicenseCore"],
            path: "Tests/LicenseCoreTests"
        ),
        .testTarget(
            name: "LicenseIssuerTests",
            dependencies: ["LicenseCore", "LicenseIssuerCore"],
            path: "Tests/LicenseIssuerTests"
        ),
        .testTarget(
            name: "TestPaymentCoreTests",
            dependencies: ["LicenseCore", "LicenseIssuerCore", "TestPaymentCore"],
            path: "Tests/TestPaymentCoreTests"
        ),
        .testTarget(
            name: "MockPaymentServerTests",
            dependencies: ["LicenseCore", "TestPaymentCore", "MockPaymentServer"],
            path: "Tests/MockPaymentServerTests"
        ),
        .testTarget(
            name: "MacMiniVPNGatewayAppTests",
            dependencies: ["MacMiniVPNGatewayApp", "LicenseCore"],
            path: "Tests/MacMiniVPNGatewayAppTests"
        )
    ]
)
