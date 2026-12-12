// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "undercurrent",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "UndercurrentCore", targets: ["UndercurrentCore"]),
        .executable(name: "undercurrent", targets: ["Undercurrent"])
    ],
    targets: [
        .target(name: "UndercurrentCore"),
        .executableTarget(name: "Undercurrent", dependencies: ["UndercurrentCore"], linkerSettings: [
            .linkedFramework("AppKit"), .linkedFramework("CoreGraphics"), .linkedFramework("IOKit"),
            .linkedFramework("ColorSync"), .linkedFramework("Carbon")
        ]),
        .testTarget(name: "UndercurrentCoreTests", dependencies: ["UndercurrentCore"]),
        .testTarget(name: "UndercurrentAppKitTests", dependencies: ["Undercurrent", "UndercurrentCore"])
    ]
)
