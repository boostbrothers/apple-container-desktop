import Foundation

/// 프로젝트 up/stop/rebuild 오케스트레이션 (project.rs 포팅).
/// Tauri 이벤트 emit은 `emit` 클로저로 치환 — 이벤트 문구와 `[done]`/`[error] ` 센티널
/// 계약은 프론트가 소비하던 그대로 유지한다.
public actor ProjectOrchestrator {
    public static let shared = ProjectOrchestrator()

    /// 컨테이너명 → restart 정책. Apple Container CLI에 --restart가 없어 앱이 에뮬레이션.
    private var restartPolicies: [String: String] = [:]

    public init() {}

    // ─── 이름 규칙 (순수 함수 — 체크 가능) ───

    public static func singleContainerName(projectId: String) -> String {
        "acd-project-\(projectId.prefix(8))"
    }

    public static func imageTag(projectName: String) -> String {
        "acd-project-" + projectName.lowercased().replacingOccurrences(of: " ", with: "-")
    }

    public static func serviceImageTag(projectName: String, serviceName: String) -> String {
        imageTag(projectName: projectName) + "-"
            + serviceName.lowercased().replacingOccurrences(of: " ", with: "-")
    }

    /// on-failure는 exit code 미구분으로 전부 재시작 (Rust와 동일).
    public static func shouldRestart(policy: String) -> Bool {
        ["always", "unless-stopped", "on-failure"].contains(policy)
    }

    // ─── env 수집 (collect_env_args의 순수 파싱부) ───

    /// dotenv 내용 → ["-e", "KEY=VALUE", ...]. 빈 줄·주석 스킵, '=' 있는 줄만, 원문 그대로.
    public static func dotenvEnvArgs(_ content: String) -> [String] {
        var args: [String] = []
        for raw in content.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }
            if line.contains("=") { args += ["-e", line] }
        }
        return args
    }

    /// env_command stdout → ["-e", ...]. key가 비어있지 않은 KEY=VALUE 줄만.
    public static func commandOutputEnvArgs(_ stdout: String) -> [String] {
        var args: [String] = []
        for raw in stdout.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }
            guard let eq = line.firstIndex(of: "="),
                  !line[..<eq].trimmingCharacters(in: .whitespaces).isEmpty
            else { continue }
            args += ["-e", line]
        }
        return args
    }

    // ─── 공개 오케스트레이션 ───

    /// project.rs project_up 포팅. Infisical auto-sync는 아직 미이관 — 경고만 남긴다.
    public func up(projectId: String, emit: @escaping @Sendable (String) -> Void) async throws {
        let project = try ProjectStore.find(projectId, in: ProjectStore.load())

        if project.infisicalConfig?.autoSync == true {
            emit("Infisical sync warning: auto-sync는 Swift 포트에서 아직 지원되지 않습니다")
        }

        // compose 레벨 네트워크/볼륨 생성 (실패 무시 — 이미 존재 가능)
        for net in project.projectNetworks {
            emit("Creating network: \(net.name)")
            _ = try? Network.create(name: net.name)
        }
        for vol in project.namedVolumes {
            emit("Creating volume: \(vol.name)")
            _ = try? Volume.create(name: vol.name, driver: vol.driver)
        }

        do {
            if project.services.isEmpty {
                try await dockerfileUp(project: project, emit: emit)
            } else {
                try await multiServiceUp(project: project, emit: emit)
            }
        } catch {
            emit("[error] \(error)")
            emit("[done]")
            throw error
        }
    }

    /// project.rs project_stop 포팅 — 단일 컨테이너는 에러 전파, 서비스는 개별 무시.
    public func stop(projectId: String) async throws {
        let project = try ProjectStore.find(projectId, in: ProjectStore.load())
        unregisterMonitors(for: project)

        if project.services.isEmpty {
            try Container.stop(Self.singleContainerName(projectId: project.id))
        } else {
            for svc in project.services {
                try? Container.stop(svc.name)
            }
        }
    }

    /// project.rs project_rebuild 포팅 — stop 후 다시 up 경로.
    public func rebuild(projectId: String, emit: @escaping @Sendable (String) -> Void) async throws {
        let project = try ProjectStore.find(projectId, in: ProjectStore.load())
        try? await stop(projectId: projectId)

        do {
            if project.services.isEmpty {
                try await dockerfileUp(project: project, emit: emit)
            } else {
                try await multiServiceUp(project: project, emit: emit)
            }        } catch {
            emit("[error] \(error)")
            emit("[done]")
            throw error
        }
    }

    /// remove_project 경로의 컨테이너 정리 — 이름과 달리 `rm -f`(삭제)다 (Rust 동일).
    public func removeContainers(for project: Project) async {
        unregisterMonitors(for: project)
        if project.services.isEmpty {
            try? Container.remove(Self.singleContainerName(projectId: project.id))
        } else {
            for svc in project.services {
                try? Container.remove(svc.name)
            }
        }
    }

    // ─── 단일 서비스(dockerfile) 경로 ───

    private func dockerfileUp(project: Project, emit: @escaping @Sendable (String) -> Void) async throws {
        let containerName = Self.singleContainerName(projectId: project.id)

        if !project.initCommands.isEmpty {
            try await runInitCommands(project: project, emit: emit)
        }

        let imageTag: String
        if let img = project.image?.trimmingCharacters(in: .whitespaces), !img.isEmpty {
            emit("Using image: \(img)")
            imageTag = img
        } else {
            imageTag = try await buildImage(
                tag: Self.imageTag(projectName: project.name),
                dockerfile: project.dockerfile ?? "Dockerfile",
                workspace: project.workspacePath,
                buildingMessage: "Building container image...",
                failureMessage: "Container build failed. Check logs.",
                emitDoneOnFailure: true,
                emit: emit)
        }

        try? Container.remove(containerName)
        emit("Starting container...")

        var envArgs = try collectEnvArgs(project: project, emit: emit)
        let globalPairs: [(key: String, value: String)]
        do {
            globalPairs = try ProjectRunner.resolveEnvBinding(project.envBinding)
        } catch {
            throw error // dockerfile 경로는 글로벌 env 실패를 전파 (Rust와 동일)
        }
        for (key, value) in globalPairs {
            envArgs += ["-e", "\(key)=\(value)"]
        }

        let args = ProjectRunner.projectRunArguments(
            project: project, containerName: containerName, imageTag: imageTag, envArgs: envArgs)

        let status = try await CLIProcess.runStreaming(
            executable: ContainerCLI.binaryPath, arguments: args, onLine: emit)

        emit("[done]")
        guard status == 0 else {
            throw ContainerCLIError.failed(exitCode: status, stderr: "Container run failed. Check logs.")
        }
    }

    /// collect_env_args 포팅: dotenv → env_command → 프로젝트 env_vars(활성 프로파일, 복호화) 순.
    /// dockerfile 경로는 복호화 실패를 전파한다 (서비스 경로는 경고 후 스킵).
    func collectEnvArgs(project: Project, emit: @escaping @Sendable (String) -> Void) throws -> [String] {
        var args: [String] = []

        if let dotenvPath = project.dotenvPath {
            let fullPath = dotenvPath.hasPrefix("/")
                ? dotenvPath : "\(project.workspacePath)/\(dotenvPath)"
            if let content = try? String(contentsOfFile: fullPath, encoding: .utf8) {
                args += Self.dotenvEnvArgs(content)
            }
        }

        if let cmd = project.envCommand, !cmd.trimmingCharacters(in: .whitespaces).isEmpty {
            emit("Fetching env vars: \(cmd)")
            let stdout: String
            do {
                stdout = try CLIProcess.runShell(cmd, in: project.workspacePath)
            } catch {
                emit("env_command failed: \(error)")
                throw error
            }
            let cmdArgs = Self.commandOutputEnvArgs(stdout)
            args += cmdArgs
            emit("Loaded \(cmdArgs.count / 2) env vars from command")
        }

        for envVar in project.envVars where envVar.profile == project.activeProfile {
            let value: String
            if envVar.secret, EnvCrypto.isEncrypted(envVar.value) {
                value = try EnvCrypto.decrypt(envVar.value)
            } else {
                value = envVar.value
            }
            args += ["-e", "\(envVar.key)=\(value)"]
        }

        return args
    }

    private func runInitCommands(project: Project, emit: @escaping @Sendable (String) -> Void) async throws {
        let commands = project.initCommands
        for (i, raw) in commands.enumerated() {
            let cmd = raw.trimmingCharacters(in: .whitespaces)
            if cmd.isEmpty { continue }
            emit("Running init command [\(i + 1)/\(commands.count)]: \(cmd)")

            let status = try await CLIProcess.runStreaming(
                executable: "/bin/sh", arguments: ["-c", cmd],
                currentDirectory: project.workspacePath, onLine: emit)

            guard status == 0 else {
                emit("Init command failed: \(cmd)")
                emit("[done]")
                throw ContainerCLIError.failed(exitCode: status, stderr: "Init command failed: \(cmd)")
            }
        }
    }

    // ─── 멀티 서비스 경로 ───

    private func multiServiceUp(project: Project, emit: @escaping @Sendable (String) -> Void) async throws {
        if !project.initCommands.isEmpty {
            try await runInitCommands(project: project, emit: emit)
        }
        let ordered = try ProjectRunner.sortServicesByDependency(project.services)
        for svc in ordered {
            try await runSingleService(project: project, service: svc, emit: emit)
        }
        emit("[done]")
    }

    private func runSingleService(
        project: Project, service: Service, emit: @escaping @Sendable (String) -> Void
    ) async throws {
        emit("── Service: \(service.name) ──")

        let imageTag: String
        if let img = service.image?.trimmingCharacters(in: .whitespaces), !img.isEmpty {
            emit("[\(service.name)] Using image: \(img)")
            imageTag = img
        } else {
            imageTag = try await buildImage(
                tag: Self.serviceImageTag(projectName: project.name, serviceName: service.name),
                dockerfile: service.dockerfile ?? "Dockerfile",
                workspace: project.workspacePath,
                buildingMessage: "[\(service.name)] Building image...",
                failureMessage: "Build failed for service: \(service.name)",
                emitDoneOnFailure: false,
                buildArgs: resolveBuildArgs(service.buildArgs, label: service.name, emit: emit),
                emit: emit)
        }

        try? Container.remove(service.name)

        // 서비스 env: 복호화 실패는 경고 후 해당 변수 스킵 (Rust와 동일)
        var envPairs: [(key: String, value: String)] = []
        for envVar in service.envVars {
            if envVar.secret, EnvCrypto.isEncrypted(envVar.value) {
                do {
                    envPairs.append((envVar.key, try EnvCrypto.decrypt(envVar.value)))
                } catch {
                    emit("[\(service.name)] Warning: failed to decrypt env '\(envVar.key)' (\(error)); skipping.")
                }
            } else {
                envPairs.append((envVar.key, envVar.value))
            }
        }

        // 글로벌 env: 실패는 경고로 격하 (컨테이너는 글로벌 변수 없이 기동)
        var globalPairs: [(key: String, value: String)] = []
        do {
            globalPairs = try ProjectRunner.resolveEnvBinding(service.envBinding)
        } catch {
            emit("[\(service.name)] Warning: could not resolve global env: \(error). Starting without global vars.")
        }

        let args = ProjectRunner.runArguments(
            projectName: project.name, service: service, imageTag: imageTag,
            envPairs: envPairs, globalEnvPairs: globalPairs)

        emit("[\(service.name)] Starting container...")
        let status = try await CLIProcess.runStreaming(
            executable: ContainerCLI.binaryPath, arguments: args, onLine: emit)

        if status != 0 {
            emit("[\(service.name)] Container run failed!")
        } else {
            emit("[\(service.name)] Started.")
            if let restart = service.restart, !restart.isEmpty, restart != "no" {
                registerRestartMonitor(containerName: service.name, policy: restart)
            }
        }
    }

    /// 시크릿 build arg를 복호화한다. 실패는 **경고 후 그 인자만 스킵** —
    /// 서비스 env_vars와 같은 정책이다(빌드 전체를 세우지 않는다).
    /// 빈 키 스킵은 `ProjectRunner.buildArguments`가 처리한다.
    private func resolveBuildArgs(
        _ args: [BuildArg], label: String, emit: @escaping @Sendable (String) -> Void
    ) -> [(key: String, value: String)] {
        var out: [(key: String, value: String)] = []
        for arg in args {
            guard arg.secret, EnvCrypto.isEncrypted(arg.value) else {
                out.append((arg.key, arg.value))
                continue
            }
            do {
                out.append((arg.key, try EnvCrypto.decrypt(arg.value)))
            } catch {
                emit("[\(label)] Warning: failed to decrypt build arg '\(arg.key)' (\(error)); skipping.")
            }
        }
        return out
    }

    private func buildImage(
        tag: String, dockerfile: String, workspace: String,
        buildingMessage: String, failureMessage: String, emitDoneOnFailure: Bool,
        buildArgs: [(key: String, value: String)] = [],
        emit: @escaping @Sendable (String) -> Void
    ) async throws -> String {
        emit(buildingMessage)
        let status = try await CLIProcess.runStreaming(
            executable: ContainerCLI.binaryPath,
            arguments: ProjectRunner.buildArguments(
                imageTag: tag, dockerfile: dockerfile, buildArgs: buildArgs),
            currentDirectory: workspace, onLine: emit)
        guard status == 0 else {
            if emitDoneOnFailure { emit("[done]") }
            throw ContainerCLIError.failed(exitCode: status, stderr: failureMessage)
        }
        return tag
    }

    // ─── restart 정책 에뮬레이션 (spawn_restart_monitor 포팅) ───

    public func registerRestartMonitor(containerName: String, policy: String) {
        restartPolicies[containerName] = policy
        Task.detached { [weak self] in
            while true {
                try? await Task.sleep(for: .seconds(5))
                guard let self else { return }
                guard let policy = await self.policy(for: containerName) else { return }

                // ponytail: 5초 주기 폴링에서 동기 CLI 호출 — 부하 미미. 상태 캐시가 생기면 교체.
                guard let all = try? Container.list() else { continue }
                guard let container = all.first(where: { $0.name == containerName }) else {
                    await self.unregister(containerName) // 컨테이너 삭제됨 — 감시 종료
                    return
                }
                if container.state == "running" { continue }
                if Self.shouldRestart(policy: policy) {
                    try? Container.start(containerName)
                } else {
                    return
                }
            }
        }
    }

    func policy(for name: String) -> String? { restartPolicies[name] }

    func unregister(_ name: String) { restartPolicies.removeValue(forKey: name) }

    public func unregisterMonitors(for project: Project) {
        if project.services.isEmpty {
            restartPolicies.removeValue(forKey: Self.singleContainerName(projectId: project.id))
        } else {
            for svc in project.services {
                restartPolicies.removeValue(forKey: svc.name)
            }
        }
    }
}
