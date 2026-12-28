// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "SnowSquirrel",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "coolhead", targets: ["coolhead"]),
        .executable(name: "SnowSquirrelApp", targets: ["SnowSquirrelApp"]),
        .library(name: "SnowSquirrelAppKit", targets: ["SnowSquirrelAppKit"]),
        .library(name: "SnowSquirrelCore", targets: ["SnowSquirrelCore"]),
    ],
    targets: [
        .target(name: "SnowSquirrelCore", linkerSettings: [.linkedFramework("IOKit")], plugins: ["Lists"]),
        .executableTarget(name: "coolhead", dependencies: ["SnowSquirrelCore"]),
        // the menu bar app's code, a library so that a build can start it with more added (BUILDING.md, Layout); its
        // folder keeps the app's name
        .target(name: "SnowSquirrelAppKit", dependencies: ["SnowSquirrelCore"], path: "Sources/SnowSquirrelApp",
                linkerSettings: [.linkedFramework("ServiceManagement"), .linkedFramework("UserNotifications")],
                plugins: ["Lists"]),
        // the app itself: a launcher that starts that library as the free build, with nothing added
        .executableTarget(name: "SnowSquirrelApp", dependencies: ["SnowSquirrelAppKit"], path: "Sources/SnowSquirrelAppLauncher"),
        // writes the selftest's and the app's lists from the file names, while building (Plugins/Lists/Lists.swift)
        .plugin(name: "Lists", capability: .buildTool()),
    ]
)
