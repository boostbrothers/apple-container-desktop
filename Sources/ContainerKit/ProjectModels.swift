import Foundation

/// projects.json 스키마 (types.rs 대응). JSON 키는 serde 그대로 snake_case이며,
/// 기존 Tauri 앱이 저장한 파일을 마이그레이션 없이 읽고 쓴다.

public struct EnvVarEntry: Codable, Hashable, Sendable {
    public var key: String
    public var value: String
    public var source: String // "manual" | "dotenv" | "command" | "api" | "infisical"
    public var secret: Bool
    public var profile: String

    enum CodingKeys: String, CodingKey { case key, value, source, secret, profile }

    public init(key: String, value: String, source: String, secret: Bool = false,
                profile: String = "default") {
        self.key = key
        self.value = value
        self.source = source
        self.secret = secret
        self.profile = profile
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        key = try c.decode(String.self, forKey: .key)
        value = try c.decode(String.self, forKey: .value)
        source = try c.decode(String.self, forKey: .source)
        secret = try c.decodeIfPresent(Bool.self, forKey: .secret) ?? false
        profile = try c.decodeIfPresent(String.self, forKey: .profile) ?? "default"
    }
}

public struct VolumeMount: Codable, Hashable, Sendable {
    public var mountType: String // "bind" | "volume"
    public var source: String
    public var target: String
    public var readonly: Bool

    enum CodingKeys: String, CodingKey {
        case source, target, readonly
        case mountType = "mount_type"
    }

    public init(mountType: String, source: String, target: String, readonly: Bool = false) {
        self.mountType = mountType
        self.source = source
        self.target = target
        self.readonly = readonly
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        mountType = try c.decode(String.self, forKey: .mountType)
        source = try c.decode(String.self, forKey: .source)
        target = try c.decode(String.self, forKey: .target)
        readonly = try c.decodeIfPresent(Bool.self, forKey: .readonly) ?? false
    }
}

/// 서비스 이미지 빌드 시 `container build --build-arg KEY=VALUE`로 넘길 값.
/// `secret`이면 [EnvVarEntry]와 **같은 포맷**(`enc:v1:` AES-GCM)으로 암호화해 저장한다.
public struct BuildArg: Codable, Hashable, Sendable {
    public var key: String
    /// 평문, 또는 `secret`일 때 `enc:v1:` 암호문.
    public var value: String
    public var secret: Bool

    enum CodingKeys: String, CodingKey { case key, value, secret }

    public init(key: String, value: String, secret: Bool = false) {
        self.key = key
        self.value = value
        self.secret = secret
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        key = try c.decode(String.self, forKey: .key)
        value = try c.decode(String.self, forKey: .value)
        secret = try c.decodeIfPresent(Bool.self, forKey: .secret) ?? false
    }

    /// Dockerfile `ARG` 이름 규칙 = 셸 식별자(`[A-Za-z_][A-Za-z0-9_]*`).
    /// 어긋난 이름은 `container build`가 무시하거나 거부하므로 UI가 저장 전에 막는다.
    public static func isValidKey(_ key: String) -> Bool {
        guard let first = key.first, first.isASCII, first.isLetter || first == "_" else {
            return false
        }
        return key.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_") }
    }
}

public struct ProjectEnvBinding: Codable, Hashable, Sendable {
    public var profileId: String?
    public var selectAll: Bool
    public var selectedKeys: [String] // selectAll = false일 때 사용
    public var excludedKeys: [String] // selectAll = true일 때 사용

    enum CodingKeys: String, CodingKey {
        case profileId = "profile_id"
        case selectAll = "select_all"
        case selectedKeys = "selected_keys"
        case excludedKeys = "excluded_keys"
    }

    public init(profileId: String? = nil, selectAll: Bool = true,
                selectedKeys: [String] = [], excludedKeys: [String] = []) {
        self.profileId = profileId
        self.selectAll = selectAll
        self.selectedKeys = selectedKeys
        self.excludedKeys = excludedKeys
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        profileId = try c.decodeIfPresent(String.self, forKey: .profileId)
        selectAll = try c.decodeIfPresent(Bool.self, forKey: .selectAll) ?? true
        selectedKeys = try c.decodeIfPresent([String].self, forKey: .selectedKeys) ?? []
        excludedKeys = try c.decodeIfPresent([String].self, forKey: .excludedKeys) ?? []
    }
}

public struct Service: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var name: String
    /// 프로젝트 생성 시 함께 만들어지는 기본 서비스 — 삭제 불가, 개명에도 정체성 유지.
    public var isDefault: Bool
    public var image: String?
    public var dockerfile: String?
    public var ports: [String]
    public var volumes: [VolumeMount]?
    public var workingDir: String?
    public var startupCommand: String?
    public var remoteDebug: Bool?
    public var debugPort: UInt16?
    public var envVars: [EnvVarEntry]
    public var envBinding: ProjectEnvBinding
    public var network: String?
    public var restart: String? // "no" | "always" | "on-failure" | "unless-stopped"
    public var dependsOn: [String]
    public var cpus: String?
    public var memory: String?
    public var buildArgs: [BuildArg]

    enum CodingKeys: String, CodingKey {
        case id, name, image, dockerfile, ports, volumes, network, restart, cpus, memory
        case isDefault = "is_default"
        case buildArgs = "build_args"
        case workingDir = "working_dir"
        case startupCommand = "startup_command"
        case remoteDebug = "remote_debug"
        case debugPort = "debug_port"
        case envVars = "env_vars"
        case envBinding = "env_binding"
        case dependsOn = "depends_on"
    }

    public init(id: String, name: String, isDefault: Bool = false, image: String? = nil,
                dockerfile: String? = nil, ports: [String] = [], volumes: [VolumeMount]? = nil,
                workingDir: String? = nil, startupCommand: String? = nil, remoteDebug: Bool? = nil,
                debugPort: UInt16? = nil, envVars: [EnvVarEntry] = [],
                envBinding: ProjectEnvBinding = ProjectEnvBinding(), network: String? = nil,
                restart: String? = nil, dependsOn: [String] = [], cpus: String? = nil,
                memory: String? = nil, buildArgs: [BuildArg] = []) {
        self.id = id
        self.name = name
        self.isDefault = isDefault
        self.image = image
        self.dockerfile = dockerfile
        self.ports = ports
        self.volumes = volumes
        self.workingDir = workingDir
        self.startupCommand = startupCommand
        self.remoteDebug = remoteDebug
        self.debugPort = debugPort
        self.envVars = envVars
        self.envBinding = envBinding
        self.network = network
        self.restart = restart
        self.dependsOn = dependsOn
        self.cpus = cpus
        self.memory = memory
        self.buildArgs = buildArgs
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        isDefault = try c.decodeIfPresent(Bool.self, forKey: .isDefault) ?? false
        image = try c.decodeIfPresent(String.self, forKey: .image)
        dockerfile = try c.decodeIfPresent(String.self, forKey: .dockerfile)
        ports = try c.decodeIfPresent([String].self, forKey: .ports) ?? []
        volumes = try c.decodeIfPresent([VolumeMount].self, forKey: .volumes)
        workingDir = try c.decodeIfPresent(String.self, forKey: .workingDir)
        startupCommand = try c.decodeIfPresent(String.self, forKey: .startupCommand)
        remoteDebug = try c.decodeIfPresent(Bool.self, forKey: .remoteDebug)
        debugPort = try c.decodeIfPresent(UInt16.self, forKey: .debugPort)
        envVars = try c.decodeIfPresent([EnvVarEntry].self, forKey: .envVars) ?? []
        envBinding = try c.decodeIfPresent(ProjectEnvBinding.self, forKey: .envBinding) ?? ProjectEnvBinding()
        network = try c.decodeIfPresent(String.self, forKey: .network)
        restart = try c.decodeIfPresent(String.self, forKey: .restart)
        dependsOn = try c.decodeIfPresent([String].self, forKey: .dependsOn) ?? []
        cpus = try c.decodeIfPresent(String.self, forKey: .cpus)
        memory = try c.decodeIfPresent(String.self, forKey: .memory)
        buildArgs = try c.decodeIfPresent([BuildArg].self, forKey: .buildArgs) ?? []
    }
}

public struct ServiceStatus: Codable, Hashable, Sendable {
    public var serviceId: String
    public var serviceName: String
    public var status: String // "running" | "stopped" | "not_created"
    public var containerId: String?

    enum CodingKeys: String, CodingKey {
        case status
        case serviceId = "service_id"
        case serviceName = "service_name"
        case containerId = "container_id"
    }

    public init(serviceId: String, serviceName: String, status: String, containerId: String? = nil) {
        self.serviceId = serviceId
        self.serviceName = serviceName
        self.status = status
        self.containerId = containerId
    }
}

public struct ProjectNetwork: Codable, Hashable, Sendable {
    public var name: String
    public var driver: String?

    public init(name: String, driver: String? = nil) {
        self.name = name
        self.driver = driver
    }
}

public struct NamedVolume: Codable, Hashable, Sendable {
    public var name: String
    public var driver: String?

    public init(name: String, driver: String? = nil) {
        self.name = name
        self.driver = driver
    }
}

public struct Project: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var workspacePath: String
    public var projectType: String // "dockerfile" | "devcontainer"
    public var envVars: [EnvVarEntry]
    public var dotenvPath: String?
    public var remoteDebug: Bool
    public var debugPort: UInt16
    public var dockerfile: String?
    public var envCommand: String?
    public var ports: [String]
    public var startupCommand: String?
    public var activeProfile: String
    public var profiles: [String]
    public var infisicalConfig: InfisicalConfig?
    public var envBinding: ProjectEnvBinding
    public var domain: String?
    public var dnsDomain: String?
    public var dnsHostname: String?
    public var image: String?
    public var network: String?
    public var initCommands: [String]
    public var volumes: [VolumeMount]
    public var workingDir: String?
    public var cpus: String?
    public var memory: String?
    public var services: [Service]
    public var projectNetworks: [ProjectNetwork]
    public var namedVolumes: [NamedVolume]

    enum CodingKeys: String, CodingKey {
        case id, name, dockerfile, ports, profiles, domain, image, network, volumes, cpus, memory, services
        case workspacePath = "workspace_path"
        case projectType = "project_type"
        case envVars = "env_vars"
        case dotenvPath = "dotenv_path"
        case remoteDebug = "remote_debug"
        case debugPort = "debug_port"
        case envCommand = "env_command"
        case startupCommand = "startup_command"
        case activeProfile = "active_profile"
        case infisicalConfig = "infisical_config"
        case envBinding = "env_binding"
        case dnsDomain = "dns_domain"
        case dnsHostname = "dns_hostname"
        case initCommands = "init_commands"
        case workingDir = "working_dir"
        case projectNetworks = "project_networks"
        case namedVolumes = "named_volumes"
        // 구버전 파일 호환 alias (serde alias와 동일)
        case composeNetworks = "compose_networks"
        case composeVolumes = "compose_volumes"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        workspacePath = try c.decode(String.self, forKey: .workspacePath)
        projectType = try c.decode(String.self, forKey: .projectType)
        envVars = try c.decodeIfPresent([EnvVarEntry].self, forKey: .envVars) ?? []
        dotenvPath = try c.decodeIfPresent(String.self, forKey: .dotenvPath)
        remoteDebug = try c.decodeIfPresent(Bool.self, forKey: .remoteDebug) ?? false
        debugPort = try c.decodeIfPresent(UInt16.self, forKey: .debugPort) ?? 9229
        dockerfile = try c.decodeIfPresent(String.self, forKey: .dockerfile)
        envCommand = try c.decodeIfPresent(String.self, forKey: .envCommand)
        ports = try c.decodeIfPresent([String].self, forKey: .ports) ?? []
        startupCommand = try c.decodeIfPresent(String.self, forKey: .startupCommand)
        activeProfile = try c.decodeIfPresent(String.self, forKey: .activeProfile) ?? "default"
        profiles = try c.decodeIfPresent([String].self, forKey: .profiles) ?? ["default"]
        infisicalConfig = try c.decodeIfPresent(InfisicalConfig.self, forKey: .infisicalConfig)
        envBinding = try c.decodeIfPresent(ProjectEnvBinding.self, forKey: .envBinding) ?? ProjectEnvBinding()
        domain = try c.decodeIfPresent(String.self, forKey: .domain)
        dnsDomain = try c.decodeIfPresent(String.self, forKey: .dnsDomain)
        dnsHostname = try c.decodeIfPresent(String.self, forKey: .dnsHostname)
        image = try c.decodeIfPresent(String.self, forKey: .image)
        network = try c.decodeIfPresent(String.self, forKey: .network)
        initCommands = try c.decodeIfPresent([String].self, forKey: .initCommands) ?? []
        volumes = try c.decodeIfPresent([VolumeMount].self, forKey: .volumes) ?? []
        workingDir = try c.decodeIfPresent(String.self, forKey: .workingDir)
        cpus = try c.decodeIfPresent(String.self, forKey: .cpus)
        memory = try c.decodeIfPresent(String.self, forKey: .memory)
        services = try c.decodeIfPresent([Service].self, forKey: .services) ?? []
        projectNetworks = try c.decodeIfPresent([ProjectNetwork].self, forKey: .projectNetworks)
            ?? c.decodeIfPresent([ProjectNetwork].self, forKey: .composeNetworks) ?? []
        namedVolumes = try c.decodeIfPresent([NamedVolume].self, forKey: .namedVolumes)
            ?? c.decodeIfPresent([NamedVolume].self, forKey: .composeVolumes) ?? []
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(name, forKey: .name)
        try c.encode(workspacePath, forKey: .workspacePath)
        try c.encode(projectType, forKey: .projectType)
        try c.encode(envVars, forKey: .envVars)
        try c.encodeIfPresent(dotenvPath, forKey: .dotenvPath)
        try c.encode(remoteDebug, forKey: .remoteDebug)
        try c.encode(debugPort, forKey: .debugPort)
        try c.encodeIfPresent(dockerfile, forKey: .dockerfile)
        try c.encodeIfPresent(envCommand, forKey: .envCommand)
        try c.encode(ports, forKey: .ports)
        try c.encodeIfPresent(startupCommand, forKey: .startupCommand)
        try c.encode(activeProfile, forKey: .activeProfile)
        try c.encode(profiles, forKey: .profiles)
        try c.encodeIfPresent(infisicalConfig, forKey: .infisicalConfig)
        try c.encode(envBinding, forKey: .envBinding)
        try c.encodeIfPresent(domain, forKey: .domain)
        try c.encodeIfPresent(dnsDomain, forKey: .dnsDomain)
        try c.encodeIfPresent(dnsHostname, forKey: .dnsHostname)
        try c.encodeIfPresent(image, forKey: .image)
        try c.encodeIfPresent(network, forKey: .network)
        try c.encode(initCommands, forKey: .initCommands)
        try c.encode(volumes, forKey: .volumes)
        try c.encodeIfPresent(workingDir, forKey: .workingDir)
        try c.encodeIfPresent(cpus, forKey: .cpus)
        try c.encodeIfPresent(memory, forKey: .memory)
        try c.encode(services, forKey: .services)
        try c.encode(projectNetworks, forKey: .projectNetworks)
        try c.encode(namedVolumes, forKey: .namedVolumes)
    }
}

public struct ProjectsConfig: Codable, Hashable, Sendable {
    public var projects: [Project]

    public init(projects: [Project] = []) {
        self.projects = projects
    }
}

public struct AppSettings: Codable, Hashable, Sendable {
    public var terminal: String
    public var shell: String

    public init(terminal: String = "Terminal.app", shell: String = "/bin/sh") {
        self.terminal = terminal
        self.shell = shell
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        terminal = try c.decodeIfPresent(String.self, forKey: .terminal) ?? "Terminal.app"
        shell = try c.decodeIfPresent(String.self, forKey: .shell) ?? "/bin/sh"
    }

    enum CodingKeys: String, CodingKey { case terminal, shell }
}
