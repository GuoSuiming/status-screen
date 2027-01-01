// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "StatusScreen",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "StatusScreen", targets: ["StatusScreen"])
    ],
    targets: [
        .target(
            name: "CSMCBridge",
            path: "Sources/CSMCBridge",
            publicHeadersPath: "include",
            linkerSettings: [
                .linkedFramework("IOKit"),
                .linkedFramework("CoreFoundation")
            ]
        ),
        .executableTarget(
            name: "StatusScreen",
            dependencies: ["CSMCBridge"],
            path: "Sources/StatusScreen",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("IOKit"),
                .linkedFramework("Metal")
            ]
        ),
        .testTarget(
            name: "StatusScreenTests",
            dependencies: ["CSMCBridge"],
            path: "Tests/StatusScreenTests",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        )
    ]
)
