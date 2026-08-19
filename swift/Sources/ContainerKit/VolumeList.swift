import Foundation

/// `container volume list --format json` 원본 항목 — Apple Container 1.0.0 전용.
/// pre-1.0의 최상위 flatten 레이아웃과 `createdAt` 구명칭은 이관하지 않았다.
public struct VolumeListEntry: Decodable {
    public var id: String?
    public var configuration: Config?

    public struct Config: Decodable {
        public var name: String?
        public var driver: String?
        public var format: String?
        public var source: String?
        public var sizeInBytes: Int64?
        /// 1.0.0부터 ISO-8601 `creationDate`.
        public var creationDate: String?
        public var labels: [String: String]?
    }
}

/// UI 표시용 볼륨 모델 (types.rs Volume 대응).
public struct Volume: Identifiable, Hashable, Sendable {
    public let name: String
    public let driver: String
    public let format: String
    public let source: String
    public let size: String
    public let createdAt: String
    public let labels: [String: String]

    public var id: String { name }

    public init(entry: VolumeListEntry) {
        let config = entry.configuration
        name = config?.name ?? ""
        driver = config?.driver ?? ""
        format = config?.format ?? ""
        source = config?.source ?? ""
        size = formatBytes(config?.sizeInBytes ?? 0)
        createdAt = config?.creationDate ?? ""
        labels = config?.labels ?? [:]
    }

    public static func list() throws -> [Volume] {
        let entries: [VolumeListEntry] =
            try ContainerCLI.runJSONArray(["volume", "list", "--format", "json"])
        return entries.map(Volume.init(entry:))
    }

    /// driver가 비어있거나 "local"이면 --driver 플래그를 생략 (volume.rs와 동일).
    @discardableResult
    public static func create(name: String, driver: String? = nil) throws -> String {
        var args = ["volume", "create"]
        if let driver, !driver.isEmpty, driver != "local" {
            args += ["--driver", driver]
        }
        args.append(name)
        return try ContainerCLI.run(args)
    }

    public static func delete(_ name: String) throws {
        try ContainerCLI.run(["volume", "delete", name])
    }

    @discardableResult
    public static func prune() throws -> String {
        try ContainerCLI.run(["volume", "prune"])
    }
}
