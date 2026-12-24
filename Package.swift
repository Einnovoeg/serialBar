// swift-tools-version: 5.9
import PackageDescription

// serialBar is a single native macOS executable. It uses only Apple system
// frameworks (SwiftUI, AppKit, IOKit, ServiceManagement), so the package has no
// third-party dependencies and needs no package resolution step.
let package = Package(
    name: "serialBar",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "serialBar", targets: ["serialBar"])
    ],
    targets: [
        .executableTarget(
            name: "serialBar",
            path: "Sources/serialBar"
        )
    ]
)
