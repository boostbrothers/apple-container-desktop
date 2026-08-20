// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "AppleContainerDesktop",
    platforms: [.macOS(.v15)],
    dependencies: [
        // docker-compose.yml은 사용자가 쓴 임의의 YAML(앵커·블록 스칼라·중첩)이라
        // 직접 파싱하지 않는다. Rust 쪽도 serde_yaml을 썼다.
        .package(url: "https://github.com/jpsim/Yams.git", from: "5.1.0"),
    ],
    targets: [
        .target(name: "ContainerKit", dependencies: ["Yams"]),
        .executableTarget(name: "AppleContainerDesktop", dependencies: ["ContainerKit"]),
        // CLT-only 환경(XCTest/Testing 모듈 부재)이라 `swift test` 대신
        // `swift run ContainerKitChecks`로 검증한다. full Xcode 설치 시 testTarget으로 승격.
        .executableTarget(name: "ContainerKitChecks", dependencies: ["ContainerKit"]),
    ]
)
