// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "KeyglanceOverlay",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "keyglance-overlay", targets: ["KeyglanceOverlay"]),
    ],
    targets: [
        .executableTarget(
            name: "KeyglanceOverlay",
            path: "Sources/KeyglanceOverlay",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("Carbon"),
                .linkedFramework("SwiftUI"),
            ]
        ),
    ]
)
