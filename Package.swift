// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Hexfrontier",
    platforms: [.iOS(.v17), .macOS(.v13)],
    products: [
        .library(name: "HexfrontierCore", targets: ["HexfrontierCore"]),
        .library(name: "HexfrontierMultiplayer", targets: ["HexfrontierMultiplayer"]),
        .executable(name: "hexfrontier-sim", targets: ["HexfrontierSimulation"])
    ],
    targets: [
        .target(name: "HexfrontierCore"),
        .target(name: "HexfrontierMultiplayer", dependencies: ["HexfrontierCore"]),
        .testTarget(name: "HexfrontierMultiplayerTests", dependencies: ["HexfrontierMultiplayer"]),
        .executableTarget(name: "HexfrontierSimulation", dependencies: ["HexfrontierCore"]),
        .testTarget(name: "HexfrontierCoreTests", dependencies: ["HexfrontierCore"])
    ]
)
