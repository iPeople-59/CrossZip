// swift-tools-version: 5.10
import PackageDescription
import Foundation
let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().path
let deps = root + "/.build-local/deps"
let frameworks = root + "/.build-local/xad-products/Release"
let package = Package(
    name: "CrossZip", platforms: [.macOS(.v14)],
    products: [.executable(name: "CrossZip", targets: ["CrossZipApp"])],
    targets: [
        .target(name: "CZipBridge", cSettings: [.unsafeFlags(["-I", deps + "/include"])], linkerSettings: [.unsafeFlags(["-L", deps + "/lib"]), .linkedLibrary("zip"), .linkedLibrary("z")]),
        .target(name: "CRARParserGuard", cSettings: [.unsafeFlags(["-F", frameworks, "-I", root + "/Vendor/XADMaster", "-fno-objc-arc"])]),
        .target(name: "CRARBridge", dependencies: ["CRARParserGuard"], cSettings: [.unsafeFlags(["-F", frameworks, "-I", root + "/Vendor/XADMaster", "-fobjc-arc"])], linkerSettings: [.unsafeFlags(["-F", frameworks, "-Xlinker", "-rpath", "-Xlinker", frameworks]), .linkedFramework("XADMaster"), .linkedFramework("Foundation")]),
        .target(name: "CrossZipCore", dependencies: ["CZipBridge", "CRARBridge"], swiftSettings: [.unsafeFlags(["-Xcc", "-I" + deps + "/include"])]),
        .executableTarget(name: "CrossZipApp", dependencies: ["CrossZipCore"], swiftSettings: [.unsafeFlags(["-Xcc", "-I" + deps + "/include"])]),
        .testTarget(name: "CrossZipCoreTests", dependencies: ["CrossZipCore", "CZipBridge"], swiftSettings: [.unsafeFlags(["-Xcc", "-I" + deps + "/include"])])
    ], swiftLanguageVersions: [.v5]
)
