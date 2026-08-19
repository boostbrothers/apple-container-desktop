// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "AppleContainerDesktop",
    platforms: [.macOS(.v15)],
    targets: [
        .target(name: "ContainerKit"),
        .executableTarget(name: "AppleContainerDesktop", dependencies: ["ContainerKit"]),
        // CLT-only 환경(XCTest/Testing 모듈 부재)이라 `swift test` 대신
        // `swift run ContainerKitChecks`로 검증한다. full Xcode 설치 시 testTarget으로 승격.
        .executableTarget(name: "ContainerKitChecks", dependencies: ["ContainerKit"]),
    ]
)
