// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "XGFocusCore",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .library(name: "XGFocusCore", targets: ["XGFocusCore"]),
        .executable(name: "XGFocusCoreValidation", targets: ["XGFocusCoreValidation"])
    ],
    targets: [
        .target(name: "XGFocusCore"),
        .executableTarget(
            name: "XGFocusCoreValidation",
            dependencies: ["XGFocusCore"]
        ),
        .testTarget(
            name: "XGFocusCoreTests",
            dependencies: ["XGFocusCore"]
        )
    ]
)
