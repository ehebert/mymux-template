// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "mymux",
    platforms: [
        .macOS(.v14)
    ],
    dependencies: [
        .package(url: "https://github.com/migueldeicaza/SwiftTerm", from: "1.11.0"),
        .package(url: "https://github.com/groue/GRDB.swift", from: "7.0.0"),
    ],
    targets: [
        .executableTarget(
            name: "mymux",
            dependencies: [
                .product(name: "SwiftTerm", package: "SwiftTerm"),
                .product(name: "GRDB", package: "GRDB.swift"),
            ],
            path: "Sources/mymux"
        ),
        .testTarget(
            name: "mymuxTests",
            dependencies: [
                "mymux",
                .product(name: "GRDB", package: "GRDB.swift"),
            ],
            path: "Tests/mymuxTests"
        ),
    ]
)
