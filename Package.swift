// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "MacMiniVPNGatewayApp",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "MacMiniVPNGatewayApp", targets: ["MacMiniVPNGatewayApp"])
    ],
    targets: [
        .executableTarget(
            name: "MacMiniVPNGatewayApp",
            path: "Sources/MacMiniVPNGatewayApp"
        ),
        .testTarget(
            name: "MacMiniVPNGatewayAppTests",
            dependencies: ["MacMiniVPNGatewayApp"],
            path: "Tests/MacMiniVPNGatewayAppTests"
        )
    ]
)
