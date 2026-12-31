// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SwiftRime",
    platforms: [.iOS(.v18), .macOS(.v13)],
    products: [.library(name: "SwiftRime", targets: ["SwiftRime"])],
    targets: [
        .binaryTarget(name: "CRime", path: "Artifacts/CRime.xcframework"),
        .target(name: "SwiftRime", dependencies: ["CRime"], linkerSettings: [.linkedLibrary("c++")]),
        .testTarget(name: "SwiftRimeTests", dependencies: ["SwiftRime"],
                    resources: [.copy("Resources/Data"), .copy("../../Fixtures/default.custom.yaml")])
    ]
)
