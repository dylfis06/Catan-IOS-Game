// swift-tools-version: 5.9
import PackageDescription
let package = Package(name: "HexfrontierServer", platforms: [.macOS(.v13)], products: [.executable(name: "HexfrontierServer", targets: ["App"])], dependencies: [
    .package(name: "Hexfrontier", path: ".."),
    .package(url: "https://github.com/vapor/vapor.git", from: "4.110.0"),
    .package(url: "https://github.com/vapor/fluent.git", from: "4.12.0"),
    .package(url: "https://github.com/vapor/fluent-postgres-driver.git", from: "2.9.0"),
    .package(url: "https://github.com/vapor/sql-kit.git", from: "3.32.0")
], targets: [
    .executableTarget(name: "App", dependencies: [.product(name: "Vapor", package: "vapor"), .product(name: "Fluent", package: "fluent"), .product(name: "FluentPostgresDriver", package: "fluent-postgres-driver"), .product(name: "SQLKit", package: "sql-kit"), .product(name: "HexfrontierMultiplayer", package: "Hexfrontier"), .product(name: "HexfrontierCore", package: "Hexfrontier")]),
    .testTarget(name: "AppTests", dependencies: ["App", .product(name: "XCTVapor", package: "vapor")])
])
