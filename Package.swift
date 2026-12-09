// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "NetworkInspector",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "NetworkInspector", targets: ["NetworkInspector"]),
        .library(name: "InspectorCore", targets: ["InspectorCore"])
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-nio.git", from: "2.65.0"),
        .package(url: "https://github.com/apple/swift-nio-ssl.git", from: "2.27.0"),
        .package(url: "https://github.com/apple/swift-certificates.git", from: "1.5.0"),
        .package(url: "https://github.com/apple/swift-crypto.git", from: "3.4.0"),
        .package(url: "https://github.com/apple/swift-asn1.git", from: "1.1.0")
    ],
    targets: [
        .target(
            name: "InspectorCore",
            dependencies: [
                .product(name: "NIOCore", package: "swift-nio"),
                .product(name: "NIOPosix", package: "swift-nio"),
                .product(name: "NIOHTTP1", package: "swift-nio"),
                .product(name: "NIOTLS", package: "swift-nio"),
                .product(name: "NIOSSL", package: "swift-nio-ssl"),
                .product(name: "X509", package: "swift-certificates"),
                .product(name: "Crypto", package: "swift-crypto"),
                .product(name: "SwiftASN1", package: "swift-asn1")
            ],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .executableTarget(
            name: "NetworkInspector",
            dependencies: ["InspectorCore"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(
            name: "InspectorCoreTests",
            dependencies: ["InspectorCore", .product(name: "NIOHTTP1", package: "swift-nio")],
            swiftSettings: [.swiftLanguageMode(.v5)]
        )
    ]
)
