import CryptoKit
import Foundation

/// env_store.rs가 `Err(String)`으로 프론트에 그대로 넘겼던 문구를 케이스로 고정한다.
/// 문구는 Rust 원본과 **글자 그대로** 동일해야 한다 (UI가 그대로 표시).
public enum EnvStoreError: Error, CustomStringConvertible, LocalizedError {
    case profileNotFound
    case emptyProfileName
    case profileAlreadyExists(String)
    case cannotDeleteDefault
    case cannotRenameDefault
    case noInfisicalConfig
    case infisicalExportFailed(String)
    case secretNotFound(String)
    case dotenvReadFailed(String)
    case encryptFailed(key: String, message: String)
    /// Rust는 PATH 해석에 맡겨 "Failed to run infisical: …"를 냈다. 여기서는 고정
    /// 디렉토리 탐색이 실패한 시점에 설치 안내를 담아 던진다 (의도적 divergence).
    case infisicalNotInstalled

    public var description: String {
        switch self {
        case .profileNotFound:
            return "Profile not found"
        case .emptyProfileName:
            return "Profile name cannot be empty"
        case .profileAlreadyExists(let name):
            return "Profile '\(name)' already exists"
        case .cannotDeleteDefault:
            return "Cannot delete the 'default' profile"
        case .cannotRenameDefault:
            return "Cannot rename the 'default' profile"
        case .noInfisicalConfig:
            return "No Infisical configuration set for this profile"
        case .infisicalExportFailed(let stderr):
            return "infisical export failed: \(stderr)"
        case .secretNotFound(let key):
            return "Secret '\(key)' not found"
        case .dotenvReadFailed(let message):
            return "Failed to read .env file: \(message)"
        case .encryptFailed(let key, let message):
            return "Failed to encrypt secret '\(key)': \(message)"
        case .infisicalNotInstalled:
            return "infisical CLI를 찾을 수 없습니다. `brew install infisical/get-cli/infisical`로 "
                + "설치한 뒤 다시 시도하세요."
        }
    }

    public var errorDescription: String? { description }
}

/// infisical 실행기. SystemServices.swift의 captureProcess는 private이고 기존 파일은
/// 수정 대상이 아니라 같은 형태를 여기에 둔다. CLIProcess.runShell은 토큰을 셸 문자열에
/// 보간해야 하고(주입), runStreaming은 stderr를 stdout에 섞어 dotenv 파싱을 망친다.
///
/// ponytail: 파이프 순차 읽기 — stdout을 먼저 비우므로 시크릿이 많아도 안전하지만,
/// stderr가 64KB를 넘기면 교착한다. infisical은 stderr에 몇 줄만 쓴다.
private func captureInfisical(_ executable: String, _ arguments: [String]) throws
    -> (status: Int32, stdout: String, stderr: String)
{
    let process = Process()
    process.executableURL = URL(fileURLWithPath: executable)
    process.arguments = arguments
    var env = ProcessInfo.processInfo.environment
    env["PATH"] = ContainerCLI.extendedPATH
    process.environment = env

    let out = Pipe()
    let err = Pipe()
    process.standardOutput = out
    process.standardError = err

    do {
        try process.run()
    } catch {
        throw ContainerCLIError.launchFailed("\(executable): \(error)")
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

/// 글로벌 env 스토어 CRUD (commands/env_store.rs 포팅).
///
/// 영속화·해석·마스킹은 [EnvStore], 암복호화는 [EnvCrypto]를 그대로 재사용한다.
/// 커맨드 하나당 static 함수 하나로, Rust와 **같은 순서**로 검증·변경·저장한다
/// (검사 순서가 바뀌면 에러 문구가 달라지므로 순서 자체가 계약이다).
///
/// 파싱·병합은 전부 순수 함수로 빼 두었다 — 프로세스·Keychain·파일 없이 검증 가능:
/// [parseDotenv] · [dotenvText] · [appending] · [toggled] · [mergedDotenv] ·
/// [mergedInfisical] · [preservingToken] · [infisicalExportArgs].
///
/// 미포팅: `list_env_profiles` · `get_resolved_env_vars`는 기존 API 한 줄 조합이라
/// 호출자가 직접 쓴다 — `EnvStore.load().profiles.map(EnvStore.maskProfileSecrets)`,
/// `EnvStore.resolvedVars(of:).map(EnvStore.maskSecret)`.
public enum EnvStoreCRUD {

    // MARK: - 프로파일 CRUD

    /// create_env_profile — 이름은 trim + 소문자 정규화, 중복은 거부.
    @discardableResult
    public static func createProfile(name: String) throws -> EnvProfile {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !name.isEmpty else { throw EnvStoreError.emptyProfileName }
        var store = try EnvStore.load()
        guard !store.profiles.contains(where: { $0.name == name }) else {
            throw EnvStoreError.profileAlreadyExists(name)
        }
        let profile = EnvProfile(id: UUID().uuidString.lowercased(), name: name)
        store.profiles.append(profile)
        try EnvStore.save(store)
        return EnvStore.maskProfileSecrets(profile)
    }

    /// delete_env_profile — `default`는 삭제 불가. 소속 env_vars도 프로파일과 함께 사라진다.
    public static func deleteProfile(id profileId: String) throws {
        var store = try EnvStore.load()
        guard let profile = store.profiles.first(where: { $0.id == profileId }) else {
            throw EnvStoreError.profileNotFound
        }
        guard profile.name != "default" else { throw EnvStoreError.cannotDeleteDefault }
        store.profiles.removeAll { $0.id == profileId }
        try EnvStore.save(store)
    }

    /// rename_env_profile — 이름 중복 검사가 **프로파일 조회보다 먼저**다 (Rust와 동일:
    /// 없는 id + 중복 이름이면 "already exists"가 뜬다). `default`는 개명 불가.
    @discardableResult
    public static func renameProfile(id profileId: String, newName: String) throws -> EnvProfile {
        let newName = newName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !newName.isEmpty else { throw EnvStoreError.emptyProfileName }
        var store = try EnvStore.load()
        guard !store.profiles.contains(where: { $0.name == newName && $0.id != profileId }) else {
            throw EnvStoreError.profileAlreadyExists(newName)
        }
        let idx = try index(of: profileId, in: store)
        guard store.profiles[idx].name != "default" else { throw EnvStoreError.cannotRenameDefault }
        store.profiles[idx].name = newName
        let result = EnvStore.maskProfileSecrets(store.profiles[idx])
        try EnvStore.save(store)
        return result
    }

    // MARK: - 변수 CRUD

    /// add_global_env_var — secret이면 저장 전에 암호화한다.
    /// 프로파일 조회가 암호화보다 **먼저**다 (Rust와 동일 — 없는 프로파일엔 Keychain을 안 건드림).
    @discardableResult
    public static func addVar(profileId: String, entry: GlobalEnvVar) throws -> EnvProfile {
        try mutate(profileId) { profile in
            var entry = entry
            if entry.secret {
                entry.value = try EnvCrypto.ensureEncrypted(entry.value)
            }
            profile.envVars = appending(entry, to: profile.envVars)
        }
    }

    /// add_global_env_var의 병합 규칙 (순수 함수).
    /// - `source == "manual"`: 같은 key의 manual 항목이 있으면 **교체**(enabled까지 덮어씀),
    ///   없으면 추가 — 이때 같은 key의 활성 항목이 이미 있으면 비활성으로 넣는다.
    /// - 그 외 source: 충돌 검사 없이 그대로 추가 (Rust와 동일).
    public static func appending(
        _ entry: GlobalEnvVar, to vars: [GlobalEnvVar]
    ) -> [GlobalEnvVar] {
        var vars = vars
        guard entry.source == "manual" else {
            vars.append(entry)
            return vars
        }
        if let idx = vars.firstIndex(where: { $0.key == entry.key && $0.source == "manual" }) {
            vars[idx] = entry
            return vars
        }
        var newEntry = entry
        if vars.contains(where: { $0.key == entry.key && $0.enabled }) {
            newEntry.enabled = false
        }
        vars.append(newEntry)
        return vars
    }

    /// remove_global_env_var — key + source가 **둘 다** 맞는 항목만 제거 (같은 key의
    /// 다른 source는 남는다). 일치 항목이 없어도 성공하고 저장까지 한다 (Rust와 동일).
    @discardableResult
    public static func removeVar(
        profileId: String, key: String, source: String
    ) throws -> EnvProfile {
        try mutate(profileId) { profile in
            profile.envVars.removeAll { $0.key == key && $0.source == source }
        }
    }

    /// toggle_global_env_var.
    @discardableResult
    public static func toggleVar(
        profileId: String, key: String, source: String, enabled: Bool
    ) throws -> EnvProfile {
        try mutate(profileId) { profile in
            profile.envVars = toggled(
                profile.envVars, key: key, source: source, enabled: enabled)
        }
    }

    /// toggle_global_env_var의 규칙 (순수 함수). `enabled == true`면 같은 key의 **다른
    /// source**를 전부 비활성화한 뒤, key + source가 맞는 **첫** 항목만 갱신한다.
    /// 일치 항목이 없으면 조용한 no-op이지만 다른 source 비활성화는 남는다 (Rust와 동일).
    public static func toggled(
        _ vars: [GlobalEnvVar], key: String, source: String, enabled: Bool
    ) -> [GlobalEnvVar] {
        var vars = vars
        if enabled {
            for i in vars.indices where vars[i].key == key && vars[i].source != source {
                vars[i].enabled = false
            }
        }
        if let idx = vars.firstIndex(where: { $0.key == key && $0.source == source }) {
            vars[idx].enabled = enabled
        }
        return vars
    }

    // MARK: - dotenv

    /// .env 텍스트 → key/value 쌍 (순수 함수, env_store.rs `parse_dotenv` 포팅).
    /// 빈 줄과 `#` 주석은 건너뛰고, 첫 `=`로 자른 뒤 양쪽을 trim하고,
    /// 값이 같은 종류의 따옴표로 감싸여 있으면 한 겹 벗긴다. key가 비면 버린다.
    ///
    /// divergence: 값이 따옴표 **한 글자**(`K="`)면 Rust는 `[1..0]` 슬라이스로 패닉한다.
    /// 여기서는 2글자 미만이면 원문을 그대로 쓴다 — 크래시는 재현하지 않는다.
    ///
    /// 줄 분리는 `isNewline`으로 한다. Swift는 `"\r\n"`을 **한 Character**로 묶어
    /// `split(separator: "\n")`이 CRLF 파일을 전혀 쪼개지 못한다 (Rust `lines()`는
    /// `\n`으로 자르고 `\r`을 떼므로 결과가 같아진다).
    public static func parseDotenv(_ content: String) -> [(key: String, value: String)] {
        var pairs: [(key: String, value: String)] = []
        for rawLine in content.split(whereSeparator: \.isNewline) {
            let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty || trimmed.hasPrefix("#") { continue }
            guard let eq = trimmed.firstIndex(of: "=") else { continue }
            let key = trimmed[..<eq].trimmingCharacters(in: .whitespacesAndNewlines)
            let raw = trimmed[trimmed.index(after: eq)...]
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let quoted = (raw.hasPrefix("\"") && raw.hasSuffix("\""))
                || (raw.hasPrefix("'") && raw.hasSuffix("'"))
            let value = (quoted && raw.count >= 2) ? String(raw.dropFirst().dropLast()) : raw
            if !key.isEmpty { pairs.append((key: key, value: value)) }
        }
        return pairs
    }

    /// import_dotenv_to_profile의 병합 (순수 함수). 같은 파일에서 온 기존 dotenv 항목을
    /// 먼저 전부 걷어내고, 파싱된 순서대로 다시 넣는다.
    ///
    /// `enabled` 판정은 **누적되는 목록**을 기준으로 한다 (Rust의 증분 검사와 동일) —
    /// 파일 안에 같은 key가 두 번 나오면 첫 항목만 활성이 된다.
    public static func mergedDotenv(
        existing: [GlobalEnvVar], parsed: [(key: String, value: String)], filePath: String
    ) -> [GlobalEnvVar] {
        var vars = existing.filter { !($0.source == "dotenv" && $0.sourceFile == filePath) }
        for pair in parsed {
            let hasEnabled = vars.contains { $0.key == pair.key && $0.enabled }
            vars.append(GlobalEnvVar(
                key: pair.key, value: pair.value, source: "dotenv", secret: false,
                sourceFile: filePath, enabled: !hasEnabled))
        }
        return vars
    }

    /// import_dotenv_to_profile — 파일 읽기가 스토어 로드보다 **먼저**다 (Rust와 동일).
    /// dotenv 값은 암호화하지 않는다 (`secret: false`).
    @discardableResult
    public static func importDotenv(profileId: String, filePath: String) throws -> EnvProfile {
        let content: String
        do {
            content = try String(contentsOf: URL(fileURLWithPath: filePath), encoding: .utf8)
        } catch {
            throw EnvStoreError.dotenvReadFailed(String(describing: error))
        }
        let parsed = parseDotenv(content)
        return try mutate(profileId) { profile in
            profile.envVars = mergedDotenv(
                existing: profile.envVars, parsed: parsed, filePath: filePath)
        }
    }

    /// reimport_dotenv — Rust처럼 import와 완전히 같은 경로다 (재읽기 = 교체 후 재삽입).
    @discardableResult
    public static func reimportDotenv(profileId: String, filePath: String) throws -> EnvProfile {
        try importDotenv(profileId: profileId, filePath: filePath)
    }

    /// 변수 목록 → .env 텍스트 (순수 함수). 값은 **이미 복호화된** 상태여야 한다.
    /// 각 줄 끝에 개행 — env_secrets.rs `export_profile_to_dotenv`의 `writeln!`과 동일.
    public static func dotenvText(_ vars: [GlobalEnvVar]) -> String {
        vars.map { "\($0.key)=\($0.value)\n" }.joined()
    }

    /// 프로파일을 .env 파일로 내보낸다.
    ///
    /// **Rust에 대응 커맨드가 없는 신규 기능**이다 (env_store.rs에는 export가 없고,
    /// env_secrets.rs의 export는 프로젝트용이다). 내보내는 집합은 [EnvStore.resolvedVars]
    /// — 실제로 컨테이너에 주입되는 것과 같아 중복 key가 나오지 않는다.
    public static func exportProfileToDotenv(profileId: String, filePath: String) throws {
        let store = try EnvStore.load()
        let idx = try index(of: profileId, in: store)
        let vars = try EnvStore.resolvedVars(of: store.profiles[idx]).map { v -> GlobalEnvVar in
            var v = v
            if v.secret, EnvCrypto.isEncrypted(v.value) {
                v.value = try EnvCrypto.decrypt(v.value)
            }
            return v
        }
        try Data(dotenvText(vars).utf8)
            .write(to: URL(fileURLWithPath: filePath), options: .atomic)
    }

    // MARK: - Infisical

    /// infisical 바이너리 — container와 같은 고정 후보 디렉토리(`ContainerCLI.searchDirs`).
    ///
    /// divergence: Rust는 `Command::new("infisical")`로 PATH에 맡겼지만, .app 번들의
    /// 최소 PATH에는 `/opt/homebrew/bin`이 없어 Homebrew 설치를 못 찾는다. `Process`는
    /// `executableURL`을 PATH 해석하지 않으므로 맨 이름 폴백도 의미가 없다.
    public static func infisicalBinaryPath() -> String? {
        for dir in ContainerCLI.searchDirs {
            let path = "\(dir)/infisical"
            if FileManager.default.isExecutableFile(atPath: path) { return path }
        }
        return nil
    }

    /// check_infisical_installed 대응. `--version`을 실행하지 않고 실행 가능 파일 존재만 본다
    /// (Rust는 프로세스를 띄웠고, 미설치 시 `Err`였다 — 여기서는 그냥 false).
    public static var isInfisicalInstalled: Bool { infisicalBinaryPath() != nil }

    /// `infisical export` 인자 (순수 함수). `token`은 **복호화된** 값이며 nil·빈 문자열이면
    /// 생략한다. 인자 순서·형식은 env_store.rs / env_secrets.rs와 글자 단위로 동일.
    ///
    /// 토큰이 argv에 실려 `ps`에 노출된다 — Rust와 동일한 노출 수준을 유지한 것이다
    /// (infisical CLI는 stdin으로 토큰을 받지 않는다).
    public static func infisicalExportArgs(
        projectId: String, environment: String, secretPath: String, token: String?
    ) -> [String] {
        var args = [
            "export",
            "--projectId=\(projectId)",
            "--env=\(environment)",
            "--path=\(secretPath)",
            "--format=dotenv",
        ]
        if let token, !token.isEmpty { args.append("--token=\(token)") }
        return args
    }

    /// configure_profile_infisical의 토큰 처리 (순수 함수 — 키 주입으로 Keychain 없이 검증).
    /// 프론트가 마스킹 플레이스홀더([secretMask])를 되돌려보내면 **기존 암호문을 보존**하고,
    /// 새 값이면 암호화한다. 빈 문자열은 그대로 빈 문자열로 남는다 (Rust와 동일).
    public static func preservingToken(
        incoming: InfisicalConfig, existing: InfisicalConfig?, key: SymmetricKey
    ) throws -> InfisicalConfig {
        var config = incoming
        if let token = config.token {
            if token == secretMask {
                config.token = existing?.token
            } else if !token.isEmpty {
                config.token = try EnvCrypto.ensureEncrypted(token, key: key)
            }
        }
        return config
    }

    /// configure_profile_infisical.
    @discardableResult
    public static func configureInfisical(
        profileId: String, config: InfisicalConfig
    ) throws -> EnvProfile {
        try mutate(profileId) { profile in
            profile.infisicalConfig = try preservingToken(
                incoming: config, existing: profile.infisicalConfig,
                key: try EnvCrypto.getOrCreateKey())
        }
    }

    /// sync_profile_infisical의 병합 (순수 함수 — 키 주입).
    /// 기존 infisical 항목은 **project 구분 없이 전부** 제거한다 (Rust와 동일).
    /// 값은 항상 새로 암호화한다(`ensureEncrypted`가 아니다 — Rust `crypto::encrypt` 그대로).
    /// `enabled`는 누적 목록 기준이라 같은 key가 두 번 오면 첫 항목만 활성이 된다.
    public static func mergedInfisical(
        existing: [GlobalEnvVar], parsed: [(key: String, value: String)],
        projectId: String, key: SymmetricKey
    ) throws -> [GlobalEnvVar] {
        var vars = existing.filter { $0.source != "infisical" }
        for pair in parsed {
            let hasEnabled = vars.contains { $0.key == pair.key && $0.enabled }
            let encrypted: String
            do {
                encrypted = try EnvCrypto.encrypt(pair.value, key: key)
            } catch {
                throw EnvStoreError.encryptFailed(
                    key: pair.key, message: String(describing: error))
            }
            vars.append(GlobalEnvVar(
                key: pair.key, value: encrypted, source: "infisical", secret: true,
                sourceFile: projectId, enabled: !hasEnabled))
        }
        return vars
    }

    /// sync_profile_infisical — `infisical export --format=dotenv`를 파싱해 교체 삽입.
    ///
    /// 글로벌 프로파일은 `profile_mapping`을 **쓰지 않는다** — cfg.environment를 그대로
    /// 넘긴다 (매핑은 프로젝트용 `sync_infisical`에만 있다).
    @discardableResult
    public static func syncInfisical(profileId: String) throws -> EnvProfile {
        var store = try EnvStore.load()
        let idx = try index(of: profileId, in: store)
        guard let cfg = store.profiles[idx].infisicalConfig else {
            throw EnvStoreError.noInfisicalConfig
        }

        let result = try runInfisicalExport(cfg)
        guard result.status == 0 else {
            // Rust는 stderr를 trim하지 않고 그대로 문구에 넣었다 — 동일하게 유지.
            throw EnvStoreError.infisicalExportFailed(result.stderr)
        }

        store.profiles[idx].envVars = try mergedInfisical(
            existing: store.profiles[idx].envVars,
            parsed: parseDotenv(result.stdout),
            projectId: cfg.projectId,
            key: try EnvCrypto.getOrCreateKey())
        let masked = EnvStore.maskProfileSecrets(store.profiles[idx])
        try EnvStore.save(store)
        return masked
    }

    /// test_profile_infisical — export의 종료 코드만 본다. 스토어를 **저장하지 않는다**.
    public static func testInfisical(profileId: String) throws -> Bool {
        let store = try EnvStore.load()
        let idx = try index(of: profileId, in: store)
        guard let cfg = store.profiles[idx].infisicalConfig else {
            throw EnvStoreError.noInfisicalConfig
        }
        return try runInfisicalExport(cfg).status == 0
    }

    // MARK: - 시크릿 노출

    /// decrypt_global_env_secret — UI의 "값 보기"용. secret 플래그가 켜진 항목만 찾는다
    /// (같은 key의 비-secret 항목은 후보가 아니다). 평문 값은 그대로 통과한다.
    public static func decryptSecret(profileId: String, key: String) throws -> String {
        let store = try EnvStore.load()
        let idx = try index(of: profileId, in: store)
        guard let entry = store.profiles[idx].envVars.first(where: {
            $0.key == key && $0.secret
        }) else {
            throw EnvStoreError.secretNotFound(key)
        }
        return try EnvCrypto.decrypt(entry.value)
    }

    // MARK: - 내부 공통

    private static func index(of profileId: String, in store: EnvStoreConfig) throws -> Int {
        guard let idx = store.profiles.firstIndex(where: { $0.id == profileId }) else {
            throw EnvStoreError.profileNotFound
        }
        return idx
    }

    /// load → 프로파일 찾기 → 변경 → (마스킹) → save → 마스킹된 프로파일 반환.
    /// Rust 커맨드 대부분의 공통 꼬리. 반환값은 변경 직후 스냅샷의 마스킹 복사본이고,
    /// 디스크에는 마스킹되지 않은 원본이 저장된다 (Rust `mask_profile_secrets(clone)`와 동일).
    private static func mutate(
        _ profileId: String, _ body: (inout EnvProfile) throws -> Void
    ) throws -> EnvProfile {
        var store = try EnvStore.load()
        let idx = try index(of: profileId, in: store)
        try body(&store.profiles[idx])
        let masked = EnvStore.maskProfileSecrets(store.profiles[idx])
        try EnvStore.save(store)
        return masked
    }

    private static func runInfisicalExport(_ cfg: InfisicalConfig) throws
        -> (status: Int32, stdout: String, stderr: String)
    {
        guard let binary = infisicalBinaryPath() else {
            throw EnvStoreError.infisicalNotInstalled
        }
        var token: String?
        if let stored = cfg.token, !stored.isEmpty {
            token = try EnvCrypto.decrypt(stored)
        }
        return try captureInfisical(binary, infisicalExportArgs(
            projectId: cfg.projectId, environment: cfg.environment,
            secretPath: cfg.secretPath, token: token))
    }
}
