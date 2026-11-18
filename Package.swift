// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Hexfrontier",
    platforms: [.iOS(.v17), .macOS(.v13)],
    products: [
        .library(name: "HexfrontierCore", targets: ["HexfrontierCore"]),
        .executable(name: "hexfrontier-sim", targets: ["HexfrontierSimulation"])
    ],
    targets: [
        .target(name: "HexfrontierCore"),
        .executableTarget(name: "HexfrontierSimulation", dependencies: ["HexfrontierCore"]),
        .testTarget(name: "HexfrontierCoreTests", dependencies: ["HexfrontierCore"])
    ]
)
