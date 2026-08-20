import Foundation

/// 시스템 설정 서비스 계열 에러. Rust는 `Result<_, String>`로 문구를 그대로
/// 프론트에 보냈으므로, 사용자에게 보이는 문구를 원본과 동일하게 유지한다.
public enum SystemServiceError: Error, CustomStringConvertible {
    case message(String)

    public var description: String {
        switch self {
        case .message(let m): return m
        }
    }
}

/// container 바이너리 **외** 프로세스 실행기 — osascript, sysctl, 그리고 stdin
/// 파이프가 필요한 `registry login`. ContainerCLI.run은 container 전용이라 재사용 불가.
///
/// ponytail: 파이프 순차 읽기 — 여기 쓰이는 커맨드는 출력이 몇 줄이라 안전하다.
/// 대용량 출력 커맨드를 추가하면 ProcessStream의 lineStream으로 교체.
private func captureProcess(
    _ executable: String,
    _ arguments: [String],
    stdin: String? = nil
) throws -> (status: Int32, stdout: String, stderr: String) {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: executable)
    process.arguments = arguments
    var env = ProcessInfo.processInfo.environment
    env["PATH"] = ContainerCLI.extendedPATH
    process.environment = env

    let inPipe = Pipe()
    let out = Pipe()
    let err = Pipe()
    if stdin != nil { process.standardInput = inPipe }
    process.standardOutput = out
    process.standardError = err

    do {
        try process.run()
    } catch {
        throw SystemServiceError.message("Failed to run \(executable): \(error)")
    }

    if let stdin {
        // Rust와 동일하게 개행 없이 바이트만 쓰고 **즉시 닫는다** —
        // 닫지 않으면 자식이 EOF를 기다리며 영구 대기한다.
        inPipe.fileHandleForWriting.write(Data(stdin.utf8))
        try? inPipe.fileHandleForWriting.close()
    }

    let stdoutData = out.fileHandleForReading.readDataToEndOfFile()
    let stderrData = err.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    return (
        process.terminationStatus,
        String(decoding: stdoutData, as: UTF8.self),
        String(decoding: stderrData, as: UTF8.self)
    )
}

/// Apple Container 1.0.0의 공백 정렬 테이블 출력 파서.
public enum CLITable {
    /// 헤더 1줄을 버리고 각 행의 첫 컬럼만 뽑는다.
    /// - `system dns list` → `DOMAIN` 헤더 + 도메인 1컬럼
    /// - `registry list` → `HOSTNAME USERNAME MODIFIED CREATED` 헤더 + 행별 첫 컬럼
    ///
    /// 프로세스 실행 없이 픽스처로 검증 가능한 순수 함수.
    public static func parseTableFirstColumn(_ output: String) -> [String] {
        output.split(separator: "\n", omittingEmptySubsequences: false)
            .dropFirst()
            .compactMap { $0.split(whereSeparator: \.isWhitespace).first.map(String.init) }
    }
}

// MARK: - DNS (Container Domains)

public struct DNSList: Hashable, Sendable {
    public let domains: [String]
    public let defaultDomain: String

    public init(domains: [String], defaultDomain: String) {
        self.domains = domains
        self.defaultDomain = defaultDomain
    }
}

/// `container system dns` (commands/proxy.rs 포팅).
public enum DNSService {
    /// CLI 실패(서비스 정지·플러그인 미가용)는 삼키고 빈 목록을 돌려준다
    /// — proxy.rs의 `unwrap_or_default()`와 동일.
    public static func list() -> DNSList {
        let output = (try? ContainerCLI.run(["system", "dns", "list"])) ?? ""
        return DNSList(
            domains: CLITable.parseTableFirstColumn(output),
            defaultDomain: SystemProperties.get("dns.domain")
        )
    }

    /// `system dns create`는 `/etc/resolver`에 쓰기 때문에 root가 필요하다.
    /// GUI 앱에서는 sudo 프롬프트를 띄울 수 없어, osascript의
    /// `do shell script ... with administrator privileges`로 시스템 인증
    /// 다이얼로그를 받아 실행한다 (proxy.rs와 동일 방식).
    public static func create(domain: String) throws {
        try runPrivileged(verb: "create", domain: domain)
    }

    public static func delete(domain: String) throws {
        try runPrivileged(verb: "delete", domain: domain)
    }

    /// 1.0.0은 `system property set`을 제거해 기본 도메인을 바꿀 수 없다.
    public static func setDefault(domain: String) throws {
        throw SystemServiceError.message(SystemProperties.setUnsupported)
    }

    /// 도메인은 root 셸 커맨드 문자열에 보간되므로 DNS 라벨 문자만 허용한다.
    /// (Rust 원본은 검증 없이 보간했다 — 권한 상승 경로라 가드를 추가했다.)
    public static func isValidDomain(_ domain: String) -> Bool {
        !domain.isEmpty && domain.allSatisfy {
            $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "." || $0 == "-")
        }
    }

    private static func runPrivileged(verb: String, domain: String) throws {
        guard isValidDomain(domain) else {
            throw SystemServiceError.message("Invalid DNS domain: \(domain)")
        }
        // binaryPath는 고정된 후보 디렉터리에서만 오므로 공백/따옴표가 없다.
        let script = "do shell script \"\(ContainerCLI.binaryPath) system dns \(verb) "
            + "\(domain)\" with administrator privileges"
        let result = try captureProcess("/usr/bin/osascript", ["-e", script])
        guard result.status == 0 else {
            let stderr = result.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            throw SystemServiceError.message("Failed to \(verb) DNS domain: \(stderr)")
        }
    }
}

// MARK: - Registry

public struct RegistrySettings: Hashable, Sendable {
    public let registries: [String]
    public let defaultDomain: String

    public init(registries: [String], defaultDomain: String) {
        self.registries = registries
        self.defaultDomain = defaultDomain
    }
}

/// `container registry` (commands/registry_settings.rs 포팅).
public enum RegistryService {
    /// CLI 실패는 삼키고 빈 목록 (registry_settings.rs `unwrap_or_default()`와 동일).
    public static func settings() -> RegistrySettings {
        let output = (try? ContainerCLI.run(["registry", "list"])) ?? ""
        return RegistrySettings(
            registries: CLITable.parseTableFirstColumn(output),
            defaultDomain: SystemProperties.get("registry.domain")
        )
    }

    /// 비밀번호는 `--password-stdin`으로만 넘긴다 — argv에 실으면 `ps`로 노출된다.
    public static func login(registry: String, username: String, password: String) throws {
        let result = try captureProcess(
            ContainerCLI.binaryPath,
            ["registry", "login", registry, "-u", username, "--password-stdin"],
            stdin: password
        )
        guard result.status == 0 else {
            let stderr = result.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            throw SystemServiceError.message("Login failed: \(stderr)")
        }
    }

    public static func logout(registry: String) throws {
        try ContainerCLI.run(["registry", "logout", registry])
    }

    /// 1.0.0은 `system property set`을 제거해 기본 레지스트리를 바꿀 수 없다.
    public static func setDefaultRegistry(domain: String) throws {
        throw SystemServiceError.message(SystemProperties.setUnsupported)
    }
}

// MARK: - Resource settings

/// 기본 컨테이너/빌더 자원 — 1.0.0에서는 **읽기 전용**.
public struct ResourceSettings: Hashable, Sendable {
    public let containerCpus: String
    public let containerMemory: String
    public let buildCpus: String
    public let buildMemory: String

    public init(containerCpus: String, containerMemory: String,
                buildCpus: String, buildMemory: String) {
        self.containerCpus = containerCpus
        self.containerMemory = containerMemory
        self.buildCpus = buildCpus
        self.buildMemory = buildMemory
    }
}

public struct HostInfo: Hashable, Sendable {
    public let cpus: Int
    public let memoryGiB: Double

    public init(cpus: Int, memoryGiB: Double) {
        self.cpus = cpus
        self.memoryGiB = memoryGiB
    }
}

/// commands/resource_settings.rs 포팅.
public enum ResourceSettingsService {
    /// `property list` 한 번으로 네 키를 모두 덮는다 (1.0.0에 `property get`이 없다).
    /// 미설정 키는 빈 문자열.
    public static func settings() -> ResourceSettings {
        let props = SystemProperties.list()
        return ResourceSettings(
            containerCpus: props["container.cpus"] ?? "",
            containerMemory: props["container.memory"] ?? "",
            buildCpus: props["build.cpus"] ?? "",
            buildMemory: props["build.memory"] ?? ""
        )
    }

    public static func hostInfo() throws -> HostInfo {
        let cpuStr = try sysctl("hw.ncpu")
        guard let cpus = Int(cpuStr) else {
            throw SystemServiceError.message("Failed to parse CPU count: \(cpuStr)")
        }
        let memStr = try sysctl("hw.memsize")
        guard let memBytes = UInt64(memStr) else {
            throw SystemServiceError.message("Failed to parse memory: \(memStr)")
        }
        return HostInfo(cpus: cpus, memoryGiB: Double(memBytes) / 1_073_741_824.0)
    }

    /// 1.0.0은 `system property set`을 제거해 자원 설정을 바꿀 수 없다.
    public static func apply() throws {
        throw SystemServiceError.message(SystemProperties.setUnsupported)
    }

    /// .app 번들의 최소 PATH에 /usr/sbin이 없을 수 있어 절대 경로로 부른다.
    private static func sysctl(_ key: String) throws -> String {
        let result = try captureProcess("/usr/sbin/sysctl", ["-n", key])
        guard result.status == 0 else {
            let stderr = result.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            throw SystemServiceError.message("sysctl failed: \(stderr)")
        }
        return result.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

// MARK: - App settings

/// app-settings.json 영속화 (commands/app_settings.rs 포팅).
///
/// 저장 위치: `~/Library/Application Support/apple-container-desktop/app-settings.json`
/// — Rust의 `dirs::config_dir()`이 macOS에서 같은 경로라 Tauri 버전이 쓴 파일을
/// 그대로 읽고 쓴다. 모델은 ProjectModels의 [AppSettings]를 재사용한다.
///
/// **파일 존재 자체가 온보딩 완료 마커**다 (onboarding.rs 규약). 따라서 [load]는
/// 파일이 없어도 절대 만들지 않는다 — 만들면 온보딩이 영구 스킵된다.
public enum AppSettingsStore {
    public static var storeURL: URL {
        EnvStore.appSupportDirectory().appendingPathComponent("app-settings.json")
    }

    /// 파일 부재·읽기 실패·JSON 파손 전부 삼키고 기본값
    /// (Terminal.app / /bin/sh) — app_settings.rs `load_app_settings`와 동일.
    public static func load() -> AppSettings {
        guard let data = try? Data(contentsOf: storeURL),
              let settings = try? JSONDecoder().decode(AppSettings.self, from: data)
        else { return AppSettings() }
        return settings
    }

    public static func save(terminal: String, shell: String) throws {
        try FileManager.default.createDirectory(
            at: EnvStore.appSupportDirectory(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(AppSettings(terminal: terminal, shell: shell))
            .write(to: storeURL, options: .atomic)
    }
}

// MARK: - Onboarding

/// commands/onboarding.rs 포팅.
public enum OnboardingService {
    /// executor.rs `find_binary`와 동일 — 후보 경로의 **존재 여부만** 본다
    /// (실행 권한은 검사하지 않는다). ContainerCLI.binaryPath는 미설치 시
    /// 맨 이름 `"container"`로 폴백하므로 설치 판정에 쓸 수 없다.
    public static func containerInstalled() -> (installed: Bool, path: String?) {
        for dir in ContainerCLI.searchDirs {
            let path = "\(dir)/container"
            if FileManager.default.fileExists(atPath: path) { return (true, path) }
        }
        return (false, nil)
    }

    /// app-settings.json 부재 = 온보딩 필요.
    public static func isNeeded() -> Bool {
        !FileManager.default.fileExists(atPath: AppSettingsStore.storeURL.path)
    }

    /// 마커 파일만 만든다. 원본처럼 리터럴 `{}`를 써서 이후 [AppSettingsStore.load]가
    /// 기본값을 채우게 한다 (설정 값을 여기서 확정하지 않는다).
    ///
    /// 파일이 이미 있으면 아무것도 쓰지 않는다 — Rust 원본은 무조건 덮어써서, 온보딩이
    /// 다시 호출되는 경로가 생기면 사용자의 terminal/shell 설정이 `{}`로 날아갔다.
    /// 정상 흐름(파일 부재 시에만 온보딩)에서는 동작이 같다.
    public static func complete() throws {
        guard !FileManager.default.fileExists(atPath: AppSettingsStore.storeURL.path) else { return }
        try FileManager.default.createDirectory(
            at: EnvStore.appSupportDirectory(), withIntermediateDirectories: true)
        try Data("{}".utf8).write(to: AppSettingsStore.storeURL, options: .atomic)
    }
}
