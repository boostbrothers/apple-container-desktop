import Foundation

/// `container network list --format json` 원본 항목 — Apple Container 1.0.0 전용.
/// pre-1.0의 `config` alias / `pluginInfo` 중첩 / 최상위 `state`는 이관하지 않았다.
public struct NetworkListEntry: Decodable {
    public var id: String?
    public var configuration: Config?
    public var status: Status?

    public struct Config: Decodable {
        public var mode: String?
        /// 1.0.0은 plugin을 평문 문자열로 보고.
        public var plugin: String?
        public var labels: [String: String]?
    }

    public struct Status: Decodable {
        public var ipv4Subnet: String?
        public var ipv6Subnet: String?
    }
}

/// UI 표시용 네트워크 모델 (types.rs Network 대응).
/// Rust의 `internal`(항상 false 고정)은 소비자가 생기면 추가.
public struct Network: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let driver: String
    /// 1.0.0은 `state`를 제거 — CLI 테이블이 대신 보여주는 ipv4Subnet.
    public let scope: String
    public let ipv6: Bool
    public let labels: [String: String]

    public init(entry: NetworkListEntry) {
        id = entry.id ?? ""
        name = id
        let config = entry.configuration
        let plugin = config?.plugin ?? ""
        driver = plugin.isEmpty ? (config?.mode ?? "") : plugin
        scope = entry.status?.ipv4Subnet ?? ""
        ipv6 = !(entry.status?.ipv6Subnet ?? "").isEmpty
        labels = config?.labels ?? [:]
    }

    public static func list() throws -> [Network] {
        let entries: [NetworkListEntry] =
            try ContainerCLI.runJSONArray(["network", "list", "--format", "json"])
        return entries.map(Network.init(entry:))
    }

    /// Apple Container의 network create는 --driver 플래그를 받지 않는다 (항상 vmnet).
    @discardableResult
    public static func create(name: String) throws -> String {
        try ContainerCLI.run(["network", "create", name])
    }

    public static func delete(_ id: String) throws {
        try ContainerCLI.run(["network", "delete", id])
    }

    @discardableResult
    public static func prune() throws -> String {
        try ContainerCLI.run(["network", "prune"])
    }
}
