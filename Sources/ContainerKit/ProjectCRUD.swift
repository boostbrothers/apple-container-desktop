import CryptoKit
import Foundation

/// `detect_project_type` 결과 (cli/types.rs ProjectTypeDetection 대응).
/// ponytail: Swift 쪽에서 직렬화되지 않으므로 Codable 미채택.
public struct ProjectTypeDetection: Hashable, Sendable {
    public var hasDockerfile: Bool
    public var dockerfiles: [String]
    public var dotenvFiles: [String]

    public init(hasDockerfile: Bool, dockerfiles: [String], dotenvFiles: [String]) {
        self.hasDockerfile = hasDockerfile
        self.dockerfiles = dockerfiles
        self.dotenvFiles = dotenvFiles
    }
}

/// project.rs가 `Err(String)`으로 돌려주던 사용자 노출 문구를 케이스로 고정한다.
/// 문구는 Rust 원본과 **글자 그대로** 동일해야 한다 (프론트가 그대로 표시).
public enum ProjectCRUDError: Error, CustomStringConvertible, LocalizedError {
    case pathDoesNotExist
    case pathAlreadyRegistered
    case projectNotFound
    case serviceNameTaken(String)
    case serviceNotFound
    case defaultServiceNotRemovable
    /// Swift 전용 (Rust 원본 없음) — 마스킹된 시크릿의 복원 짝을 찾지 못해 저장을 거부한다.
    case secretNeedsReentry(String)

    public var description: String {
        switch self {
        case .pathDoesNotExist:
            return "Path does not exist"
        case .pathAlreadyRegistered:
            return "This project path is already registered"
        case .projectNotFound:
            return "Project not found"
        case .serviceNameTaken(let name):
            return "Service '\(name)' already exists"
        case .serviceNotFound:
            return "Service not found"
        case .defaultServiceNotRemovable:
            return "The default service cannot be removed."
        case .secretNeedsReentry(let key):
            return "Re-enter the value for secret “\(key)” before saving."
        }
    }

    public var errorDescription: String? { description }
}

/// 프로젝트/서비스 CRUD (project.rs detect_project_type · add_project · update_project ·
/// remove_project · add_service · update_service · remove_service 포팅).
///
/// **CLI를 호출하지 않는다.** Rust 버전은 `ProjectWithStatus`(라이브 상태 포함)를 돌려주고
/// `rm -f`로 컨테이너까지 치웠지만, 여기서는 저장된 [Project]만 다룬다:
/// 상태 집계는 `ProjectStatusService.status(of:)`, 컨테이너 정리·restart 감시 해제는
/// `ProjectOrchestrator.removeContainers(for:)`가 담당하므로 호출자가 조합한다.
public enum ProjectCRUD {

    // ─── detect_project_type ────────────────────────────────────────────────

    /// 워크스페이스 **루트만** 얕게 확인한다 (Rust와 동일 — 하위 디렉토리 재귀 없음).
    public static let dockerfileCandidates = [
        "Dockerfile", "dockerfile", "Dockerfile.dev", "Dockerfile.development",
    ]
    public static let dotenvCandidates = [".env", ".env.local", ".env.development", ".env.dev"]

    public static func detectProjectType(workspacePath: String) throws -> ProjectTypeDetection {
        let fm = FileManager.default
        guard fm.fileExists(atPath: workspacePath) else { throw ProjectCRUDError.pathDoesNotExist }
        let root = URL(fileURLWithPath: workspacePath)
        let exists = { (name: String) in
            fm.fileExists(atPath: root.appendingPathComponent(name).path)
        }
        let dockerfiles = dockerfileCandidates.filter(exists)
        return ProjectTypeDetection(
            hasDockerfile: !dockerfiles.isEmpty,
            dockerfiles: dockerfiles,
            dotenvFiles: dotenvCandidates.filter(exists))
    }

    // ─── add_project ────────────────────────────────────────────────────────

    /// 새 Project + 기본 서비스 생성 (add_project의 순수부 — 검증·저장 없음).
    /// `dockerfile`은 **기본 서비스**에 들어가고 프로젝트 레벨 필드는 nil로 남는다
    /// (프로젝트 레벨 상속 필드는 하위 호환용으로만 유지 — Rust 주석과 동일).
    public static func newProject(
        name: String, workspacePath: String, dockerfile: String? = nil
    ) -> Project {
        let defaultService = Service(
            id: UUID().uuidString.lowercased(),
            name: "default",
            isDefault: true,
            dockerfile: dockerfile)
        return Project(
            id: UUID().uuidString.lowercased(),
            name: name,
            workspacePath: workspacePath,
            services: [defaultService])
    }

    /// 경로 존재 확인 → 중복 등록 확인(문자열 완전 일치, 정규화 없음) → 저장.
    @discardableResult
    public static func addProject(
        name: String, workspacePath: String, dockerfile: String? = nil
    ) throws -> Project {
        guard FileManager.default.fileExists(atPath: workspacePath) else {
            throw ProjectCRUDError.pathDoesNotExist
        }
        var projects = try ProjectStore.load()
        guard !projects.contains(where: { $0.workspacePath == workspacePath }) else {
            throw ProjectCRUDError.pathAlreadyRegistered
        }
        let project = newProject(name: name, workspacePath: workspacePath, dockerfile: dockerfile)
        projects.append(project)
        try ProjectStore.save(projects)
        return project
    }

    // ─── update_project ─────────────────────────────────────────────────────

    /// 저장 직전 시크릿 보존 (순수 함수 — 프로세스 실행 없이 검증 가능).
    ///
    /// - 프로젝트 레벨 `envVars`: 디스크 값을 **전량** 유지한다 (Rust update_project와 동일).
    ///   프론트는 마스킹된 값을 받으므로 덮어쓰면 암호문이 파괴된다. 프로젝트 env는
    ///   전용 커맨드(set/remove/bulk import)로만 바뀐다.
    /// - infisical 토큰 · 서비스 시크릿: [secretMask]가 그대로 돌아온 항목만 기존 값 복원.
    ///   (Rust는 이 둘을 무조건 덮어써 마스킹된 토큰이 저장될 수 있었다 — 의도적 divergence.
    ///   마스크 문자열은 정상적으로 저장될 수 있는 값이 아니라 합법 동작은 바뀌지 않는다.)
    public static func preservingSecrets(incoming: Project, existing: Project) -> Project {
        var result = incoming
        result.envVars = existing.envVars

        if result.infisicalConfig?.token == secretMask {
            result.infisicalConfig?.token = existing.infisicalConfig?.token
        }

        // 서비스 시크릿: (서비스 id, key, profile)로 매칭 — key만으로는 프로파일 간 충돌.
        var stored: [String: String] = [:]
        for svc in existing.services {
            for entry in svc.envVars where entry.secret {
                stored["\(svc.id)\u{0}\(entry.key)\u{0}\(entry.profile)"] = entry.value
            }
        }
        for (s, svc) in result.services.enumerated() {
            for (e, entry) in svc.envVars.enumerated()
            where entry.secret && entry.value == secretMask {
                if let old = stored["\(svc.id)\u{0}\(entry.key)\u{0}\(entry.profile)"] {
                    result.services[s].envVars[e].value = old
                }
            }
        }
        return result
    }

    /// 서비스 저장 직전 시크릿 정리 (순수 함수 — 키를 주입받아 Keychain 없이 검증 가능).
    ///
    /// [addService]/[updateService]는 [preservingSecrets]를 타지 않는다 (그건 [updateProject]
    /// 전용). 그래서 시크릿에 필요한 두 가지를 여기서 함께 처리한다:
    ///
    /// 1. **마스크 복원** — 사용자가 손대지 않은 시크릿은 [secretMask]로 돌아온다. 그대로
    ///    저장하면 기존 암호문이 파괴되므로 디스크 값으로 되돌린다. 키를 바꾼 채 값을 다시
    ///    입력하지 않아 복원할 짝이 없으면 [ProjectCRUDError.secretNeedsReentry]로 **저장을
    ///    거부한다** — 마스크 문자열을 값으로 심는 것보다 낫다.
    /// 2. **평문 암호화** — 새로 입력된 시크릿은 평문 상태로 들어온다. 그대로 두면
    ///    projects.json에 평문으로 남는데, 실행 경로(`ProjectOrchestrator`)가
    ///    `isEncrypted` 조건부 복호화라 **에러 없이 그냥 동작해** 유출이 조용히 지나간다.
    ///    `ensureEncrypted`로 막는다 (이미 `enc:v1:`이면 그대로 통과 — 재암호화하지 않는다).
    ///
    /// envVars와 buildArgs 양쪽에 같은 규칙을 적용한다.
    ///
    /// - Parameter stored: 디스크에 저장된 **같은 서비스** (신규 서비스면 nil).
    public static func reconcileServiceSecrets(
        _ service: Service, stored: Service?, key: SymmetricKey
    ) throws -> Service {
        var result = service

        for (index, entry) in result.envVars.enumerated() where entry.secret {
            result.envVars[index].value = try reconciledSecret(
                entry.value, name: entry.key, cryptoKey: key,
                // 들어온 key는 이미 trim된 값 — 디스크 쪽도 같이 trim해 비교한다
                // (구버전 파일에 공백이 섞인 key가 있으면 복원 짝을 놓친다).
                // 같은 key가 프로파일별로 따로 있으므로 profile까지 일치해야 한다.
                previous: {
                    stored?.envVars.first {
                        $0.secret && $0.profile == entry.profile
                            && $0.key.trimmingCharacters(in: .whitespacesAndNewlines) == entry.key
                    }?.value
                })
        }

        // build arg에는 profile 개념이 없다 — key만으로 매칭한다.
        for (index, arg) in result.buildArgs.enumerated() where arg.secret {
            result.buildArgs[index].value = try reconciledSecret(
                arg.value, name: arg.key, cryptoKey: key,
                previous: {
                    stored?.buildArgs.first {
                        $0.secret
                            && $0.key.trimmingCharacters(in: .whitespacesAndNewlines) == arg.key
                    }?.value
                })
        }

        return result
    }

    /// 시크릿 값 하나의 처리: 마스크면 디스크 값 복원(짝이 없으면 저장 거부),
    /// 아니면 `ensureEncrypted`(이미 암호문이면 그대로 — 이중 암호화하지 않는다).
    private static func reconciledSecret(
        _ value: String, name: String, cryptoKey: SymmetricKey, previous: () -> String?
    ) throws -> String {
        guard value == secretMask else {
            return try EnvCrypto.ensureEncrypted(value, key: cryptoKey)
        }
        guard let restored = previous() else {
            throw ProjectCRUDError.secretNeedsReentry(name)
        }
        return restored
    }

    public static func updateProject(_ project: Project) throws {
        var projects = try ProjectStore.load()
        guard let idx = projects.firstIndex(where: { $0.id == project.id }) else {
            throw ProjectCRUDError.projectNotFound
        }
        projects[idx] = preservingSecrets(incoming: project, existing: projects[idx])
        try ProjectStore.save(projects)
    }

    // ─── remove_project ─────────────────────────────────────────────────────

    /// 스토어에서만 제거한다. Rust의 `stop_containers: true` 경로에 대응하려면 호출자가
    /// 먼저 `await ProjectOrchestrator.shared.removeContainers(for: project)`를 실행한다.
    public static func removeProject(id: String) throws {
        var projects = try ProjectStore.load()
        guard projects.contains(where: { $0.id == id }) else {
            throw ProjectCRUDError.projectNotFound
        }
        projects.removeAll { $0.id == id }
        try ProjectStore.save(projects)
    }

    // ─── Service CRUD ───────────────────────────────────────────────────────

    /// 이름 중복 시 실패. 반환은 갱신된 프로젝트.
    @discardableResult
    public static func addService(projectId: String, service: Service) throws -> Project {
        let key = try EnvCrypto.getOrCreateKey()
        return try mutate(projectId) { project in
            guard !project.services.contains(where: { $0.name == service.name }) else {
                throw ProjectCRUDError.serviceNameTaken(service.name)
            }
            // 신규 서비스라 복원할 디스크 값이 없다 — 마스크가 섞여 오면 저장을 거부한다.
            project.services.append(
                try reconcileServiceSecrets(service, stored: nil, key: key))
        }
    }

    /// id로 교체. 이름 중복 검사는 하지 않는다 (Rust와 동일 — 개명으로 중복 가능).
    @discardableResult
    public static func updateService(projectId: String, service: Service) throws -> Project {
        let key = try EnvCrypto.getOrCreateKey()
        return try mutate(projectId) { project in
            guard let idx = project.services.firstIndex(where: { $0.id == service.id }) else {
                throw ProjectCRUDError.serviceNotFound
            }
            project.services[idx] = try reconcileServiceSecrets(
                service, stored: project.services[idx], key: key)
        }
    }

    /// 기본 서비스는 프로젝트의 앵커라 삭제 불가. 없는 id는 조용히 no-op (Rust와 동일).
    /// 컨테이너 `rm -f`는 하지 않는다 — 필요하면 호출자가 먼저
    /// `try? Container.remove(svc.name)`을 실행한다.
    @discardableResult
    public static func removeService(projectId: String, serviceId: String) throws -> Project {
        try mutate(projectId) { project in
            guard !project.services.contains(where: { $0.id == serviceId && $0.isDefault }) else {
                throw ProjectCRUDError.defaultServiceNotRemovable
            }
            project.services.removeAll { $0.id == serviceId }
        }
    }

    /// load → 프로젝트 찾기 → 변경 → save → 변경된 프로젝트 반환.
    private static func mutate(
        _ projectId: String, _ body: (inout Project) throws -> Void
    ) throws -> Project {
        var projects = try ProjectStore.load()
        guard let idx = projects.firstIndex(where: { $0.id == projectId }) else {
            throw ProjectCRUDError.projectNotFound
        }
        try body(&projects[idx])
        try ProjectStore.save(projects)
        return projects[idx]
    }
}

/// ProjectModels.swift가 Decodable 커스텀 init을 선언해 memberwise init이 없다.
/// 기본값은 add_project(project.rs 529행)의 필드값과 동일 — 파일 스코프로 닫아
/// 다른 파일의 확장과 충돌하지 않게 한다.
extension Project {
    fileprivate init(
        id: String, name: String, workspacePath: String, projectType: String = "dockerfile",
        services: [Service] = []
    ) {
        self.id = id
        self.name = name
        self.workspacePath = workspacePath
        self.projectType = projectType
        self.envVars = []
        self.dotenvPath = nil
        self.remoteDebug = false
        self.debugPort = 9229
        self.dockerfile = nil
        self.envCommand = nil
        self.ports = []
        self.startupCommand = nil
        self.activeProfile = "default"
        self.profiles = ["default"]
        self.infisicalConfig = nil
        self.envBinding = ProjectEnvBinding()
        self.domain = nil
        self.dnsDomain = nil
        self.dnsHostname = nil
        self.image = nil
        self.network = nil
        self.initCommands = []
        self.volumes = []
        self.workingDir = nil
        self.cpus = nil
        self.memory = nil
        self.services = services
        self.projectNetworks = []
        self.namedVolumes = []
    }
}
