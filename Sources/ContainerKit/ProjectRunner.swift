import Foundation

/// 프로젝트 실행의 순수 로직 (project.rs run_single_service·topological_sort 포팅).
/// 프로세스 실행/이벤트 스트림은 나중 이터레이션의 오케스트레이션 계층이 담당하고,
/// 여기는 픽스처로 검증 가능한 인자 조립과 정렬만 둔다.
public enum ProjectRunner {
    /// depends_on 기준 위상 정렬 — 의존 대상이 먼저 온다. 순환 시 에러.
    /// Rust는 HashMap 순회라 동순위 순서가 비결정적이었으나, 여기서는 입력 순서를
    /// 보존해 결정적으로 만들었다 (유효한 위상 순서라는 점은 동일).
    public static func sortServicesByDependency(_ services: [Service]) throws -> [Service] {
        var inDegree: [String: Int] = [:]
        var dependents: [String: [String]] = [:]
        let byName = Dictionary(services.map { ($0.name, $0) }, uniquingKeysWith: { a, _ in a })

        for svc in services {
            inDegree[svc.name, default: 0] += 0
            // 존재하지 않는 서비스를 가리키는 depends_on은 무시한다. 세지 버리면
            // in-degree가 0으로 내려오지 못해 "순환 의존성"으로 잘못 보고된다
            // (서비스를 삭제·개명한 뒤 형제의 depends_on이 낡은 경우가 실제로 그렇다).
            for dep in svc.dependsOn where byName[dep] != nil {
                dependents[dep, default: []].append(svc.name)
                inDegree[svc.name, default: 0] += 1
            }
        }

        var queue = services.map(\.name).filter { inDegree[$0] == 0 }
        var result: [Service] = []
        var index = 0
        while index < queue.count {
            let name = queue[index]
            index += 1
            if let svc = byName[name] { result.append(svc) }
            for dependent in dependents[name] ?? [] {
                inDegree[dependent]! -= 1
                if inDegree[dependent] == 0 { queue.append(dependent) }
            }
        }

        guard result.count == services.count else {
            throw ContainerCLIError.emptyResult("서비스 depends_on에 순환 의존성이 있음")
        }
        return result
    }

    /// `container build` 인자 조립 (build_cli_args_for_build 포팅).
    /// `buildArgs`는 **이미 복호화된** (key, value) 쌍 — 복호화 실패 경고/스킵은
    /// 호출자(오케스트레이션)가 담당한다. 빈 키는 여기서 떨군다: `--build-arg =v`는
    /// CLI가 거부해 빌드 전체가 깨진다.
    public static func buildArguments(
        imageTag: String, dockerfile: String, buildArgs: [(key: String, value: String)] = []
    ) -> [String] {
        var args = ["build", "-t", imageTag, "-f", dockerfile]
        for (key, value) in buildArgs {
            let key = key.trimmingCharacters(in: .whitespaces)
            if key.isEmpty { continue }
            args += ["--build-arg", "\(key)=\(value)"]
        }
        args.append(".")
        return args
    }

    /// `container run` 인자 조립 (run_single_service 1349-1469행과 동일한 순서).
    /// env는 이미 복호화된 (key, value) 쌍으로 주입받는 순수 함수 —
    /// 복호화 실패 경고/스킵 처리는 호출자(오케스트레이션)가 담당한다.
    public static func runArguments(
        projectName: String,
        service: Service,
        imageTag: String,
        envPairs: [(key: String, value: String)],
        globalEnvPairs: [(key: String, value: String)]
    ) -> [String] {
        var args = ["run", "-d", "--name", service.name, "--label", "com.acd.project=\(projectName)"]

        for vol in service.volumes ?? [] {
            let source = vol.source.trimmingCharacters(in: .whitespaces)
            let target = vol.target.trimmingCharacters(in: .whitespaces)
            if source.isEmpty || target.isEmpty { continue }
            args.append("-v")
            args.append(vol.readonly ? "\(source):\(target):ro" : "\(source):\(target)")
        }

        if let wd = service.workingDir?.trimmingCharacters(in: .whitespaces), !wd.isEmpty {
            args += ["-w", wd]
        }
        if let cpus = service.cpus, !cpus.isEmpty {
            args += ["--cpus", cpus]
        }
        if let memory = service.memory, !memory.isEmpty {
            args += ["--memory", memory]
        }
        if let net = service.network?.trimmingCharacters(in: .whitespaces), !net.isEmpty {
            args += ["--network", net]
        }

        for (key, value) in envPairs {
            args += ["-e", "\(key)=\(value)"]
        }
        for (key, value) in globalEnvPairs {
            args += ["-e", "\(key)=\(value)"]
        }

        for port in service.ports {
            let port = port.trimmingCharacters(in: .whitespaces)
            if !port.isEmpty { args += ["-p", port] }
        }

        // 디버그 포트 (resolve_service 기본값: remote_debug false, debug_port 9229)
        if service.remoteDebug ?? false {
            let debugPort = service.debugPort ?? 9229
            args += ["-p", "\(debugPort):\(debugPort)"]
        }

        args.append(imageTag)

        if let cmd = service.startupCommand, !cmd.trimmingCharacters(in: .whitespaces).isEmpty {
            args += cmd.split(separator: " ").map(String.init)
        }

        return args
    }

    /// 프로젝트(단일 컨테이너) 경로의 run 인자 조립 (project.rs dockerfile_up 866-941행).
    /// envArgs는 collect_env_args가 만든 ["-e", "KEY=VALUE", ...] 형태 그대로 받는다.
    public static func projectRunArguments(
        project: Project, containerName: String, imageTag: String, envArgs: [String]
    ) -> [String] {
        var args = ["run", "-d", "--name", containerName, "--label", "com.acd.project=\(project.name)"]

        for vol in project.volumes {
            let source = vol.source.trimmingCharacters(in: .whitespaces)
            let target = vol.target.trimmingCharacters(in: .whitespaces)
            if source.isEmpty || target.isEmpty { continue }
            args.append("-v")
            args.append(vol.readonly ? "\(source):\(target):ro" : "\(source):\(target)")
        }

        if let wd = project.workingDir?.trimmingCharacters(in: .whitespaces), !wd.isEmpty {
            args += ["-w", wd]
        }
        if let cpus = project.cpus, !cpus.isEmpty {
            args += ["--cpus", cpus]
        }
        if let memory = project.memory, !memory.isEmpty {
            args += ["--memory", memory]
        }
        if let net = project.network?.trimmingCharacters(in: .whitespaces), !net.isEmpty {
            args += ["--network", net]
        }

        args += envArgs

        for port in project.ports {
            let port = port.trimmingCharacters(in: .whitespaces)
            if !port.isEmpty { args += ["-p", port] }
        }
        if project.remoteDebug {
            args += ["-p", "\(project.debugPort):\(project.debugPort)"]
        }

        args.append(imageTag)

        if let cmd = project.startupCommand, !cmd.trimmingCharacters(in: .whitespaces).isEmpty {
            args += cmd.split(separator: " ").map(String.init)
        }
        return args
    }

    /// 글로벌 env 바인딩 해석 — 프로파일 변수에 select/exclude 필터 적용
    /// (project.rs resolve_env_binding). 값은 복호화된 상태로 반환된다.
    public static func resolveEnvBinding(_ binding: ProjectEnvBinding) throws -> [(key: String, value: String)] {
        guard let profileId = binding.profileId else { return [] }
        let vars = try EnvStore.loadAndResolveProfile(profileId)
        return filterBinding(vars, binding: binding).map { ($0.key, $0.value) }
    }

    /// 필터 로직만 분리한 순수 함수 (체크용).
    public static func filterBinding(_ vars: [GlobalEnvVar], binding: ProjectEnvBinding) -> [GlobalEnvVar] {
        vars.filter { v in
            binding.selectAll
                ? !binding.excludedKeys.contains(v.key)
                : binding.selectedKeys.contains(v.key)
        }
    }
}
