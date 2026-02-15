// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "ReadTerminalMCP",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "ReadTerminalMCP",
            path: "Sources"
        ),
    ]
)
