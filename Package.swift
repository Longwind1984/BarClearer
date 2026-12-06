// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "BarClearer",
    platforms: [
        .macOS(.v26),
    ],
    products: [
        .executable(name: "BarClearer", targets: ["BarClearer"]),
    ],
    targets: [
        .executableTarget(
            name: "BarClearer",
            path: "Sources/BarClearer",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("Carbon"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("SwiftUI"),
            ]
        ),
        .testTarget(
            name: "BarClearerTests",
            dependencies: ["BarClearer"],
            path: "Tests/BarClearerTests"
        ),
    ]
)
