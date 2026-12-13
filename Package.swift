// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "xg-focus",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "XGFocus", targets: ["XGFocus"])
    ],
    dependencies: [
        .package(path: "Packages/XGFocusCore")
    ],
    targets: [
        .executableTarget(
            name: "XGFocus",
            dependencies: ["XGFocusCore"],
            path: "XGFocusApp",
            exclude: [
                "XGFocus.entitlements",
                "Resources/Info.plist"
            ],
            resources: [
                .process("Resources")
            ]
        ),
        .testTarget(
            name: "XGFocusTests",
            dependencies: ["XGFocus", "XGFocusCore"]
        )
    ]
)
