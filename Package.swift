// swift-tools-version: 5.10
import PackageDescription
let package = Package(name: "KongSheets", platforms: [.macOS("15.0")], targets: [
    .target(name:"Core"),
    .executableTarget(name:"KongSheets", dependencies:["Core"]),
    .testTarget(name:"CoreTests", dependencies:["Core"])
])
