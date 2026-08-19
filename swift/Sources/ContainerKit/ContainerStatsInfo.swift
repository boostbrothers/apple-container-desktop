import Foundation

/// `container stats <id> --no-stream --format json` 원본 항목 (1.0.0).
struct StatsEntry: Decodable {
    var memoryUsageBytes: Int64?
    var memoryLimitBytes: Int64?
    var networkRxBytes: Int64?
    var networkTxBytes: Int64?
    var blockReadBytes: Int64?
    var blockWriteBytes: Int64?
    var cpuUsageUsec: Int64?
    var numProcesses: Int64?
}

/// 인스펙터 Stats 탭 표시용 (types.rs ContainerStats 대응).
public struct ContainerStats: Hashable, Sendable {
    public let cpuPercent: String
    public let memoryUsage: String
    public let memoryLimit: String
    public let memoryPercent: String
    public let netIO: String
    public let blockIO: String
    public let pids: String

    /// stats 출력 텍스트 → 모델 (container.rs container_stats 포팅).
    /// 정지 컨테이너는 `[]`를 반환하므로 emptyResult를 던진다.
    public static func parse(_ output: String) throws -> ContainerStats {
        let entries: [StatsEntry] = try ContainerCLI.decodeJSONArray(output)
        guard let item = entries.first else {
            throw ContainerCLIError.emptyResult("stats")
        }

        let memUsage = item.memoryUsageBytes ?? 0
        // Rust unwrap_or(1)과 동일 — limit 부재 시 0 나눗셈 방지.
        let memLimit = item.memoryLimitBytes ?? 1
        let memPercent = memLimit > 0 ? Double(memUsage) / Double(memLimit) * 100 : 0

        // ponytail: usec → 근사 % 표기는 Rust 동작 그대로 유지 (스냅샷 1회 값).
        let cpuPercent = String(format: "%.2f%%", Double(item.cpuUsageUsec ?? 0) / 1_000_000)

        return ContainerStats(
            cpuPercent: cpuPercent,
            memoryUsage: formatBytesBinary(memUsage),
            memoryLimit: formatBytesBinary(memLimit),
            memoryPercent: String(format: "%.1f%%", memPercent),
            netIO: "\(formatBytesBinary(item.networkRxBytes ?? 0)) / \(formatBytesBinary(item.networkTxBytes ?? 0))",
            blockIO: "\(formatBytesBinary(item.blockReadBytes ?? 0)) / \(formatBytesBinary(item.blockWriteBytes ?? 0))",
            pids: String(item.numProcesses ?? 0)
        )
    }
}

extension Container {
    public static func stats(_ id: String) throws -> ContainerStats {
        try ContainerStats.parse(
            ContainerCLI.run(["stats", id, "--no-stream", "--format", "json"]))
    }
}
