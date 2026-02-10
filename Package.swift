// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "NSWTrainsMenuBar",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "NSWTrainsMenuBar", targets: ["NSWTrainsMenuBar"]),
        .library(name: "NSWTrainsCore", targets: ["NSWTrainsCore"])
    ],
    targets: [
        .target(name: "NSWTrainsCore"),
        .executableTarget(
            name: "NSWTrainsMenuBar",
            dependencies: ["NSWTrainsCore"]
        ),
        .testTarget(
            name: "NSWTrainsCoreTests",
            dependencies: ["NSWTrainsCore"]
        )
    ]
)
