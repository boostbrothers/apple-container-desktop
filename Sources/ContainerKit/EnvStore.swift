import Foundation

/// 글로벌 환경변수 (types.rs GlobalEnvVar 대응). JSON 키는 serde 그대로 snake_case.
public struct GlobalEnvVar: Codable, Hashable, Sendable {
    public var key: String
    public var value: String
    public var source: String // "manual" | "dotenv" | "infisical"
    public var secret: Bool
    /// dotenv 파일 경로 또는 infisical project_id.
    public var sourceFile: String?
    /// 소스 간 key 충돌 시 활성 여부.
    public var enabled: Bool

    enum CodingKeys: String, CodingKey {
        case key, value, source, secret, enabled
        case sourceFile = "source_file"
    }

    public init(key: String, value: String, source: String, secret: Bool,
                sourceFile: String? = nil, enabled: Bool = true) {
        self.key = key
        self.value = value
        self.source = source
        self.secret = secret
        self.sourceFile = sourceFile
        self.enabled = enabled
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        key = try c.decode(String.self, forKey: .key)
        value = try c.decode(String.self, forKey: .value)
        source = try c.decode(String.self, forKey: .source)
        secret = try c.decode(Bool.self, forKey: .secret)
        sourceFile = try c.decodeIfPresent(String.self, forKey: .sourceFile)
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
    }
}

public struct InfisicalConfig: Codable, Hashable, Sendable {
    public var projectId: String
    public var environment: String
    public var secretPath: String
    public var autoSync: Bool
    public var profileMapping: [String: String]
    public var token: String?

    enum CodingKeys: String, CodingKey {
        case environment, token
        case projectId = "project_id"
        case secretPath = "secret_path"
        case autoSync = "auto_sync"
        case profileMapping = "profile_mapping"
    }

    public init(projectId: String, environment: String, secretPath: String = "/",
                autoSync: Bool = false, profileMapping: [String: String] = [:], token: String? = nil) {
        self.projectId = projectId
        self.environment = environment
        self.secretPath = secretPath
        self.autoSync = autoSync
        self.profileMapping = profileMapping
        self.token = token
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        projectId = try c.decode(String.self, forKey: .projectId)
        environment = try c.decode(String.self, forKey: .environment)
        secretPath = try c.decodeIfPresent(String.self, forKey: .secretPath) ?? "/"
        autoSync = try c.decodeIfPresent(Bool.self, forKey: .autoSync) ?? false
        profileMapping = try c.decodeIfPresent([String: String].self, forKey: .profileMapping) ?? [:]
        token = try c.decodeIfPresent(String.self, forKey: .token)
    }
}

public struct EnvProfile: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var envVars: [GlobalEnvVar]
    public var infisicalConfig: InfisicalConfig?

    enum CodingKeys: String, CodingKey {
        case id, name
        case envVars = "env_vars"
        case infisicalConfig = "infisical_config"
    }

    public init(id: String, name: String, envVars: [GlobalEnvVar] = [],
                infisicalConfig: InfisicalConfig? = nil) {
        self.id = id
        self.name = name
        self.envVars = envVars
        self.infisicalConfig = infisicalConfig
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        envVars = try c.decodeIfPresent([GlobalEnvVar].self, forKey: .envVars) ?? []
        infisicalConfig = try c.decodeIfPresent(InfisicalConfig.self, forKey: .infisicalConfig)
    }
}

public struct EnvStoreConfig: Codable, Hashable, Sendable {
    public var profiles: [EnvProfile]

    public init(profiles: [EnvProfile] = []) {
        self.profiles = profiles
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        profiles = try c.decodeIfPresent([EnvProfile].self, forKey: .profiles) ?? []
    }

    enum CodingKeys: String, CodingKey { case profiles }
}

/// UI에 시크릿을 내보낼 때의 플레이스홀더. 프론트가 이 값을 되돌려보내면
/// 기존 암호문을 보존하는 계약이 있다 (env_store.rs와 동일).
public let secretMask = "••••••••"

/// 글로벌 env 스토어 영속화 + 해석 (env_store.rs 포팅).
/// 저장 위치: ~/Library/Application Support/apple-container-desktop/env-store.json —
/// Tauri 버전과 동일 파일을 그대로 읽고 쓴다.
public enum EnvStore {
    public static var storeURL: URL {
        appSupportDirectory().appendingPathComponent("env-store.json")
    }

    static func appSupportDirectory() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("apple-container-desktop")
    }

    /// 파일 부재 시 default 프로파일을 생성·저장 (env_store.rs load_store와 동일).
    public static func load() throws -> EnvStoreConfig {
        let url = storeURL
        guard FileManager.default.fileExists(atPath: url.path) else {
            let store = EnvStoreConfig(profiles: [
                EnvProfile(id: UUID().uuidString.lowercased(), name: "default")
            ])
            try save(store)
            return store
        }
        return try JSONDecoder().decode(EnvStoreConfig.self, from: Data(contentsOf: url))
    }

    public static func save(_ store: EnvStoreConfig) throws {
        try FileManager.default.createDirectory(
            at: appSupportDirectory(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(store).write(to: storeURL, options: .atomic)
    }

    /// enabled 항목만, key 중복은 후순위 우선 (env_store.rs get_resolved_vars와 동일).
    public static func resolvedVars(of profile: EnvProfile) -> [GlobalEnvVar] {
        var result: [GlobalEnvVar] = []
        for v in profile.envVars where v.enabled {
            if let pos = result.firstIndex(where: { $0.key == v.key }) {
                result[pos] = v
            } else {
                result.append(v)
            }
        }
        return result
    }

    /// CLI 실행용 — **복호화된** 값 반환 (env_store.rs load_and_resolve_profile).
    public static func loadAndResolveProfile(_ profileId: String) throws -> [GlobalEnvVar] {
        let store = try load()
        guard let profile = store.profiles.first(where: { $0.id == profileId }) else {
            throw ContainerCLIError.emptyResult("profile '\(profileId)'")
        }
        return try resolvedVars(of: profile).map { v in
            var v = v
            if v.secret, EnvCrypto.isEncrypted(v.value) {
                v.value = try EnvCrypto.decrypt(v.value)
            }
            return v
        }
    }

    // ─── UI용 마스킹 (순수 함수 — 체크 가능) ───

    public static func maskSecret(_ v: GlobalEnvVar) -> GlobalEnvVar {
        var v = v
        if v.secret { v.value = secretMask }
        return v
    }

    public static func maskProfileSecrets(_ profile: EnvProfile) -> EnvProfile {
        var p = profile
        p.envVars = p.envVars.map(maskSecret)
        if var cfg = p.infisicalConfig, let t = cfg.token, !t.isEmpty {
            cfg.token = secretMask
            p.infisicalConfig = cfg
        }
        return p
    }
}
