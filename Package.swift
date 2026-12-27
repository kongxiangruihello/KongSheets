// swift-tools-version: 5.10
import PackageDescription
let package = Package(name: "KongSheets", platforms: [.macOS("15.0")], dependencies:[.package(url:"https://github.com/weichsel/ZIPFoundation.git",exact:"0.9.19")], targets: [
    .target(name:"Core", dependencies:["ZIPFoundation"]),
    .executableTarget(name:"KongSheets", dependencies:["Core"]),
    .testTarget(name:"CoreTests", dependencies:["Core"])
])
