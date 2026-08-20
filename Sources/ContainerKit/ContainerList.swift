import Foundation

/// `container list --format json` 원본 항목 — Apple Container 1.0.0 전용.
/// Tauri types.rs가 유지하던 pre-1.0 호환 경로(문자열 status, top-level networks,
/// `protocol` 필드명)는 이관하면서 제거했다. 최소 지원 버전: 1.0.0.
public struct ContainerListEntry: Decodable {
    public var id: String?
    public var status: Status?
    public var configuration: Config?

    public struct Status: Decodable {
        public var state: String?
        /// 1.0.0부터 ISO-8601 문자열.
        public var startedDate: String?
        public var networks: [RuntimeNetwork]?
    }

    public struct RuntimeNetwork: Decodable {
        public var network: String?
        public var hostname: String?
        public var ipv4Address: String?
    }

    public struct Config: Decodable {
        public var id: String?
        public var image: ImageRef?
        public var publishedPorts: [Port]?
        // ponytail: 라벨 값은 OCI 규격상 문자열 — 비문자열 값이 오면 항목 전체가
        // 파싱 실패한다. 실제로 겪으면 관용적 디코더로 교체.
        public var labels: [String: String]?
        public var creationDate: String?
        /// 구성된(런타임 아님) 네트워크. 정지 상태에서 유일한 hostname 출처.
        public var networks: [ConfigNetwork]?
    }

    public struct ImageRef: Decodable {
        public var reference: String?
    }

    public struct Port: Decodable {
        public var containerPort: Int?
        public var hostPort: Int?
        /// 1.0.0에서 `protocol` → `proto`로 개명됨.
        public var proto: String?
    }

    public struct ConfigNetwork: Decodable {
        public var options: Options?
        public struct Options: Decodable {
            public var hostname: String?
        }
    }
}

/// UI 표시용 컨테이너 모델 (types.rs Container 대응).
public struct Container: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let image: String
    public let state: String
    public let status: String
    public let ports: String
    public let createdAt: String
    public let project: String
    public let hostname: String

    public init(entry: ContainerListEntry) {
        let st = entry.status
        let config = entry.configuration

        let state = st?.state ?? ""
        self.state = state
        id = config?.id ?? entry.id ?? ""
        name = id
        image = config?.image?.reference ?? ""
        createdAt = config?.creationDate ?? ""
        project = config?.labels?["com.acd.project"] ?? ""

        switch (state, st?.startedDate) {
        case ("running", let started?):
            status = "Up since \(started)"
        case ("running", nil):
            status = "Up"
        default:
            status = state
        }

        ports = (config?.publishedPorts ?? [])
            .map { p in
                let proto = p.proto.flatMap { $0.isEmpty ? nil : $0 } ?? "tcp"
                return "0.0.0.0:\(p.hostPort ?? 0)->\(p.containerPort ?? 0)/\(proto)"
            }
            .joined(separator: ", ")

        // 실행 중이면 런타임 네트워크, 정지 상태면 구성된 네트워크의 hostname.
        let raw = st?.networks?.first?.hostname.flatMap { $0.isEmpty ? nil : $0 }
            ?? config?.networks?.first?.options?.hostname
            ?? ""
        var trimmed = raw
        while trimmed.hasSuffix(".") { trimmed.removeLast() }
        hostname = trimmed
    }

    /// `container list -a --format json` 실행 + 매핑.
    public static func list() throws -> [Container] {
        let entries: [ContainerListEntry] =
            try ContainerCLI.runJSONArray(["list", "-a", "--format", "json"])
        return entries.map(Container.init(entry:))
    }

    public static func start(_ id: String) throws {
        try ContainerCLI.run(["start", id])
    }

    public static func stop(_ id: String) throws {
        try ContainerCLI.run(["stop", id])
    }

    /// CLI에 restart가 없어 stop+start 조합 (container.rs와 동일, 둘 다 에러 전파).
    public static func restart(_ id: String) throws {
        try ContainerCLI.run(["stop", id])
        try ContainerCLI.run(["start", id])
    }

    public static func remove(_ id: String) throws {
        try ContainerCLI.run(["delete", "-f", id])
    }

    @discardableResult
    public static func prune() throws -> String {
        try ContainerCLI.run(["prune"])
    }

    /// 빠른 실행 폼의 인자 조립 (container.rs run_container 포팅, 순수 함수).
    /// ports는 콤마 구분 문자열, envVars는 "KEY=VALUE" 배열.
    public static func quickRunArguments(
        image: String, name: String? = nil, ports: String? = nil,
        envVars: [String] = [], cpus: String? = nil, memory: String? = nil
    ) -> [String] {
        var args = ["run", "-d"]
        if let name, !name.isEmpty { args += ["--name", name] }
        if let cpus, !cpus.isEmpty { args += ["--cpus", cpus] }
        if let memory, !memory.isEmpty { args += ["--memory", memory] }
        for mapping in (ports ?? "").split(separator: ",") {
            let mapping = mapping.trimmingCharacters(in: .whitespaces)
            if !mapping.isEmpty { args += ["-p", mapping] }
        }
        for envVar in envVars where !envVar.isEmpty {
            args += ["-e", envVar]
        }
        args.append(image)
        return args
    }

    @discardableResult
    public static func quickRun(
        image: String, name: String? = nil, ports: String? = nil,
        envVars: [String] = [], cpus: String? = nil, memory: String? = nil
    ) throws -> String {
        try ContainerCLI.run(quickRunArguments(
            image: image, name: name, ports: ports, envVars: envVars, cpus: cpus, memory: memory))
    }
}
