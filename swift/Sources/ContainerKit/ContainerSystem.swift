import Foundation

public struct SystemStatus: Hashable, Sendable {
    public let running: Bool
    public let version: String

    public init(running: Bool, version: String) {
        self.running = running
        self.version = version
    }
}

/// `container system` 서브커맨드 (commands/system.rs 포팅).
public enum ContainerSystem {
    /// `system status`는 서비스 미실행 시 non-zero로 종료한다.
    /// 성공 + "running" 포함 검사 두 단계를 그대로 유지할 것 —
    /// substring 검사 단독으로는 "not running"을 실행 중으로 오판한다.
    public static func status() -> SystemStatus {
        guard let stdout = try? ContainerCLI.run(["system", "status"]) else {
            return SystemStatus(running: false, version: "")
        }
        return SystemStatus(
            running: stdout.lowercased().contains("running"),
            version: version()
        )
    }

    /// `system version` 테이블에서 `container` 행의 VERSION 셀.
    public static func version() -> String {
        guard let output = try? ContainerCLI.run(["system", "version"]) else { return "" }
        return parseVersionTable(output)
    }

    /// 1.0.0 출력:
    /// ```
    /// COMPONENT            VERSION  BUILD    COMMIT
    /// container            1.0.0    release  unspecified
    /// ```
    /// 구버전 CLI의 단일 라인 출력은 trim 폴백으로 처리.
    public static func parseVersionTable(_ output: String) -> String {
        for line in output.split(separator: "\n") {
            let cols = line.split(separator: " ", omittingEmptySubsequences: true)
            if cols.count >= 2, cols[0] == "container" {
                return String(cols[1])
            }
        }
        return output.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func start() throws {
        try ContainerCLI.run(["system", "start"])
    }

    public static func stop() throws {
        try ContainerCLI.run(["system", "stop"])
    }

    /// stop 실패는 무시하고(이미 정지 상태) start 실패만 전파 (system.rs와 동일).
    public static func restart() throws {
        _ = try? ContainerCLI.run(["system", "stop"])
        try ContainerCLI.run(["system", "start"])
    }
}
