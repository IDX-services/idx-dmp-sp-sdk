// swift-tools-version: 5.10

import Foundation
import PackageDescription

let hasTests = FileManager.default.fileExists(atPath: "\(Context.packageDirectory)/Example/Tests")

let sdk: Target = .target(
    name: "IdxDmpSdk",
    path: "IdxDmpSdk",
    sources: ["Classes"],
    resources: [.process("IdxDmpSdkStorage.xcdatamodeld")]
)

let tests: Target = .testTarget(
    name: "IdxDmpSdkTests",
    dependencies: ["IdxDmpSdk"],
    path: "Example/Tests",
    exclude: ["Info.plist"],
    resources: [.copy("Fixtures")]
)

let package = Package(
    name: "IdxDmpSdk",
    platforms: [.iOS(.v15)],
    products: [
        .library(name: "DataManagerProvider", targets: ["IdxDmpSdk"]),
        .library(name: "DMPWebViewConnector", targets: ["IdxDmpSdk"]),
    ],
    targets: hasTests ? [sdk, tests] : [sdk]
)
