import Foundation

/// `container inspect <id>` 원본 항목 — Apple Container 1.0.0 전용.
/// pre-1.0 호환(문자열 status, 최상위 networks, `protocol`, `cwd`, 문자열 user)은
/// 이관하지 않았다. 필드 구조는 실제 1.0.0 출력 픽스처(체크 러너) 기준.
public struct ContainerInspectEntry: Decodable {
    public var id: String?
    public var configuration: Config?
    public var status: Status?
    public var pid: UInt64?
    public var containerPID: UInt64?

    public struct Status: Decodable {
        public var state: String?
        public var startedDate: String?
        public var networks: [RuntimeNetwork]?
    }

    public struct RuntimeNetwork: Decodable {
        public var network: String?
        public var hostname: String?
        public var ipv4Address: String?
        public var ipv4Gateway: String?
        public var macAddress: String?
        public var hwAddress: String?
    }

    public struct Config: Decodable {
        public var id: String?
        public var image: ImageRef?
        public var creationDate: String?
        public var platform: Platform?
        public var initProcess: InitProcess?
        public var publishedPorts: [Port]?
        public var mounts: [Mount]?
        public var networks: [ConfigNetwork]?
        public var labels: [String: String]?
        public var restartPolicy: String?
        public var restart: String?
    }

    public struct ImageRef: Decodable { public var reference: String? }

    public struct Platform: Decodable {
        public var os: String?
        public var architecture: String?
    }

    public struct InitProcess: Decodable {
        public var environment: [String]?
        public var arguments: [String]?
        public var executable: String?
        public var workingDirectory: String?
        public var user: User?
    }

    /// 1.0.0은 user를 `{"raw":{"userString":"appuser"}}`로 감싼다.
    public struct User: Decodable {
        public var raw: Raw?
        public struct Raw: Decodable { public var userString: String? }
    }

    public struct Port: Decodable {
        public var containerPort: Int?
        public var hostPort: Int?
        public var proto: String?
    }

    public struct Mount: Decodable {
        /// mount type은 `{"virtiofs":{}}` / `{"tmpfs":{}}` 형태 — 키가 타입명.
        public var type: [String: Ignored]?
        public var source: String?
        public var destination: String?
        public struct Ignored: Decodable {
            public init(from decoder: Decoder) throws {}
        }
    }

    public struct ConfigNetwork: Decodable {
        public var network: String?
        public var options: Options?
        public struct Options: Decodable { public var hostname: String? }
    }
}

public struct PortBinding: Hashable, Sendable {
    public let containerPort: String
    public let hostPort: String
    public let proto: String

    public init(containerPort: String, hostPort: String, proto: String) {
        self.containerPort = containerPort
        self.hostPort = hostPort
        self.proto = proto
    }
}

/// Rust MountInfo의 `mode`(항상 빈 문자열)는 소비자가 생기면 추가.
public struct MountInfo: Hashable, Sendable {
    public let mountType: String
    public let source: String
    public let destination: String

    public init(mountType: String, source: String, destination: String) {
        self.mountType = mountType
        self.source = source
        self.destination = destination
    }
}

public struct NetworkInfo: Hashable, Sendable {
    public let name: String
    public let hostname: String
    public let ipAddress: String
    public let gateway: String
    public let macAddress: String

    public init(name: String, hostname: String, ipAddress: String, gateway: String, macAddress: String) {
        self.name = name
        self.hostname = hostname
        self.ipAddress = ipAddress
        self.gateway = gateway
        self.macAddress = macAddress
    }
}

public struct LabelEntry: Hashable, Sendable {
    public let key: String
    public let value: String

    public init(key: String, value: String) {
        self.key = key
        self.value = value
    }
}

/// 인스펙터 표시용 상세 모델 (types.rs ContainerDetail 대응).
public struct ContainerDetail: Hashable, Sendable {
    public let id: String
    public let name: String
    public let image: String
    public let state: String
    public let status: String
    public let created: String
    public let platform: String
    public let envVars: [String]
    public let ports: [PortBinding]
    public let mounts: [MountInfo]
    public let networks: [NetworkInfo]
    public let cmd: String
    public let entrypoint: String
    public let hostname: String
    public let workingDir: String
    public let user: String
    public let labels: [LabelEntry]
    public let restartPolicy: String
    public let pid: UInt64?
    public let rawJSON: String

    /// container.rs container_inspect의 수동 매핑 포팅.
    public init(entry: ContainerInspectEntry, rawJSON: String) {
        let config = entry.configuration
        let st = entry.status

        id = config?.id ?? entry.id ?? ""
        name = id
        image = config?.image?.reference ?? ""
        let state = st?.state ?? ""
        self.state = state

        switch (state, st?.startedDate) {
        case ("running", let started?):
            status = "Up since \(started)"
        case ("running", nil):
            status = "Up"
        default:
            status = state
        }

        created = config?.creationDate ?? ""

        let os = config?.platform?.os ?? ""
        let arch = config?.platform?.architecture ?? ""
        platform = os.isEmpty ? "" : "\(os)/\(arch)"

        envVars = config?.initProcess?.environment ?? []

        ports = (config?.publishedPorts ?? []).map { p in
            PortBinding(
                containerPort: p.containerPort.map(String.init) ?? "",
                hostPort: p.hostPort.map(String.init) ?? "",
                proto: p.proto ?? "tcp"
            )
        }

        mounts = (config?.mounts ?? []).map { m in
            MountInfo(
                mountType: m.type?.keys.first ?? "",
                source: m.source ?? "",
                destination: m.destination ?? "",
            )
        }

        let networks = (st?.networks ?? []).map { n in
            NetworkInfo(
                name: n.network ?? "",
                hostname: n.hostname ?? "",
                ipAddress: n.ipv4Address ?? "",
                gateway: n.ipv4Gateway ?? "",
                macAddress: n.macAddress ?? n.hwAddress ?? ""
            )
        }
        self.networks = networks

        cmd = (config?.initProcess?.arguments ?? []).joined(separator: " ")
        entrypoint = config?.initProcess?.executable ?? ""

        // 실행 중이면 런타임 hostname, 정지 상태면 구성된 hostname.
        let raw = networks.map(\.hostname).first { !$0.isEmpty }
            ?? config?.networks?.first?.options?.hostname
            ?? ""
        var trimmed = raw
        while trimmed.hasSuffix(".") { trimmed.removeLast() }
        hostname = trimmed

        workingDir = config?.initProcess?.workingDirectory ?? ""
        user = config?.initProcess?.user?.raw?.userString ?? ""

        // Rust는 BTreeMap 순회라 키 정렬 출력이었다 — 동일하게 정렬.
        labels = (config?.labels ?? [:])
            .sorted { $0.key < $1.key }
            .map { LabelEntry(key: $0.key, value: $0.value) }

        restartPolicy = config?.restartPolicy ?? config?.restart ?? ""
        pid = entry.pid ?? entry.containerPID
        self.rawJSON = rawJSON
    }

    /// inspect 출력 텍스트 → 상세 모델. 체크 러너에서 프로세스 실행 없이 검증 가능.
    public static func parse(inspectOutput: String) throws -> ContainerDetail {
        let entries: [ContainerInspectEntry] = try ContainerCLI.decodeJSONArray(inspectOutput)
        guard let entry = entries.first else {
            throw ContainerCLIError.emptyResult("inspect")
        }
        return ContainerDetail(entry: entry, rawJSON: prettyFirstItem(of: inspectOutput) ?? inspectOutput)
    }

    /// 원본 배열의 첫 항목만 pretty-print (Rust의 raw_json과 동일한 역할).
    static func prettyFirstItem(of text: String) -> String? {
        guard let data = text.data(using: .utf8),
              let array = try? JSONSerialization.jsonObject(with: data) as? [Any],
              let first = array.first,
              let pretty = try? JSONSerialization.data(
                withJSONObject: first, options: [.prettyPrinted, .sortedKeys])
        else { return nil }
        return String(decoding: pretty, as: UTF8.self)
    }
}

extension Container {
    public static func inspect(_ id: String) throws -> ContainerDetail {
        try ContainerDetail.parse(inspectOutput: ContainerCLI.run(["inspect", id]))
    }
}
