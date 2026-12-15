// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "SchulpultContract",
    platforms: [.macOS(.v13), .iOS(.v17), .watchOS(.v10)],
    products: [.library(name: "SchulpultContract", targets: ["SchulpultContract"])],
    targets: [
        .target(name: "SchulpultContract", path: "Shared"),
        .testTarget(name: "SchulpultContractTests", dependencies: ["SchulpultContract"], path: "Tests"),
    ]
)
