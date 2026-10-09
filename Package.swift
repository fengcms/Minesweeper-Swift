// swift-tools-version: 6.0
import PackageDescription

let package = Package(name: "Minesweeper", platforms: [.macOS(.v14)], products: [
    .library(name: "MinesweeperCore", targets: ["MinesweeperCore"]),
    .executable(name: "Minesweeper", targets: ["MinesweeperApp"])
], targets: [
    .target(name: "MinesweeperCore"),
    .executableTarget(name: "MinesweeperApp", dependencies: ["MinesweeperCore"], resources: [.copy("Resources/Audio")]),
    .executableTarget(name: "MinesweeperChecks", dependencies: ["MinesweeperCore"], path: "Tests/MinesweeperChecks")
])
