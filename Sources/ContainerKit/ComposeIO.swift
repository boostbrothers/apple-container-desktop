import Foundation
import Yams

/// project.rs가 `Err(String)`으로 돌려주던 사용자 노출 문구를 케이스로 고정한다.
/// 문구는 Rust 원본과 **글자 그대로** 동일해야 한다 (프론트가 그대로 표시).
///
/// ponytail: Rust에는 이 다섯 가지 하드 에러밖에 없다. 값의 타입이 어긋나는 경우
/// (`image: 3`, 스칼라 서비스, 문자열 아닌 네트워크 키 등)는 전부 serde_yaml의
/// `as_str()`/`as_mapping()`이 `None`을 주고 Rust가 **정의된 폴백**으로 넘어가므로,
/// 캐스팅 실패용 `invalidFormat` 케이스를 새로 만들면 오히려 동작이 갈린다.
public enum ComposeError: Error, CustomStringConvertible, LocalizedError {
    case readFailed(String)
    case parseFailed(String)
    case missingServices
    case serializeFailed(String)
    case writeFailed(String)

    public var description: String {
        switch self {
        case .readFailed(let m): return "Failed to read file: \(m)"
        case .parseFailed(let m): return "Failed to parse YAML: \(m)"
        case .missingServices: return "No 'services' key found in compose file"
        case .serializeFailed(let m): return "Failed to serialize YAML: \(m)"
        case .writeFailed(let m): return "Failed to write file: \(m)"
        }
    }

    public var errorDescription: String? { description }
}

/// docker-compose.yml ↔ [Project] 변환 (project.rs `import_compose` · `export_compose` ·
/// `parse_compose_volume` · `parse_compose_environment` 포팅).
///
/// 변환은 전부 순수 함수다 — 파일 IO는 [importFile] · [exportFile] 래퍼에만 있고,
/// 저장(projects.json)은 하지 않는다. import 결과를 영속화하려면 호출자가
/// `ProjectCRUD`로 넘긴다 (Rust는 한 커맨드에서 다 했지만 여기서는 역할 분리).
///
/// **Yams는 YAML 1.1 리졸버**라 `no`/`yes`를 Bool로, `2026-01-01`을 Date로,
/// `1:30`을 60진수 Int로 해석한다. Rust(serde_yaml)는 이들을 모두 String으로 두므로
/// 태그를 믿지 않고 **스칼라 원문 + 인용 스타일**로 직접 판정한다([serdeString]).
public enum ComposeIO {

    // ─── import (compose → Project) ─────────────────────────────────────────

    /// compose YAML 텍스트 → 새 [Project]. Rust `import_compose`는 기존 프로젝트의
    /// services/networks/volumes를 **교체**했고, 여기서는 같은 결과를 담은 새 프로젝트를
    /// 만들어 돌려준다 (프로젝트 레벨 필드는 `ProjectCRUD.newProject` 기본값).
    public static func project(
        fromComposeYAML yaml: String, name: String, workspacePath: String
    ) throws -> Project {
        let root: Node?
        do {
            root = try Yams.compose(yaml: yaml)
        } catch {
            throw ComposeError.parseFailed("\(error)")
        }
        // 빈 문서·시퀀스 루트·services가 매핑이 아닌 경우 모두 Rust와 같은 에러
        // (`doc.get("services").and_then(as_mapping)`이 None).
        guard let servicesMap = root?["services"]?.mapping else {
            throw ComposeError.missingServices
        }

        var services: [Service] = []
        for (nameNode, serviceNode) in servicesMap {
            // Rust: `name_val.as_str().unwrap_or("unnamed")` — 숫자 키는 "unnamed"가 된다.
            let serviceName = serdeString(nameNode) ?? "unnamed"
            // 스칼라 서비스(`web: nginx`)는 모든 키가 없는 것과 동일 — Rust도 에러 없이
            // 빈 서비스를 만든다.
            let svc = serviceNode.mapping
            services.append(
                Service(
                    id: UUID().uuidString.lowercased(),
                    name: serviceName,
                    isDefault: false,
                    image: serdeString(svc?["image"]),
                    dockerfile: dockerfile(fromBuild: svc?["build"]),
                    ports: (svc?["ports"]?.sequence).map { $0.compactMap(serdeString) } ?? [],
                    volumes: (svc?["volumes"]?.sequence).map {
                        $0.compactMap(serdeString).map(parseVolume)
                    },
                    workingDir: serdeString(svc?["working_dir"]),
                    startupCommand: command(from: svc?["command"]),
                    remoteDebug: nil,
                    debugPort: nil,
                    envVars: envEntries(from: svc?["environment"]),
                    envBinding: ProjectEnvBinding(),
                    // 첫 항목만 본다 (Rust와 동일 — 매핑 형태 `networks: {a: {...}}`는 무시).
                    network: (svc?["networks"]?.sequence?.first).flatMap(serdeString),
                    restart: serdeString(svc?["restart"]),
                    dependsOn: dependsOn(from: svc?["depends_on"]),
                    cpus: cpus(from: svc),
                    memory: memory(from: svc),
                    buildArgs: buildArgs(fromBuild: svc?["build"])))
        }
        // 프로젝트는 import 후에도 기본 서비스를 하나 갖고 있어야 한다.
        if !services.contains(where: { $0.isDefault }), !services.isEmpty {
            services[0].isDefault = true
        }

        var project = ProjectCRUD.newProject(name: name, workspacePath: workspacePath)
        project.services = services
        project.projectNetworks = (root?["networks"]?.mapping).map { map in
            namedEntries(map).map { ProjectNetwork(name: $0.name, driver: $0.driver) }
        } ?? []
        project.namedVolumes = (root?["volumes"]?.mapping).map { map in
            namedEntries(map).map { NamedVolume(name: $0.name, driver: $0.driver) }
        } ?? []
        return project
    }

    /// 파일에서 읽어 [project(fromComposeYAML:name:workspacePath:)]. **저장은 하지 않는다.**
    public static func importFile(
        path: String, name: String, workspacePath: String
    ) throws -> Project {
        let content: String
        do {
            content = try String(contentsOf: URL(fileURLWithPath: path), encoding: .utf8)
        } catch {
            throw ComposeError.readFailed("\(error)")
        }
        return try project(fromComposeYAML: content, name: name, workspacePath: workspacePath)
    }

    // ─── export (Project → compose) ─────────────────────────────────────────

    /// [Project] → docker-compose.yml 텍스트. 키 순서는 Rust(serde_yaml `Mapping` =
    /// 삽입 순서 보존)와 동일하며, `Yams.Node`로 트리를 직접 쌓아 순서를 유지한다
    /// (`Yams.dump(object:)`는 Swift Dictionary를 받아 순서가 사라진다).
    public static func composeYAML(from project: Project) throws -> String {
        // 서비스가 없는 단일 모드 프로젝트는 프로젝트 레벨 필드로 서비스 하나를 만든다.
        let servicesToExport =
            project.services.isEmpty ? [singleModeService(of: project)] : project.services

        var servicesMap = Node.Mapping([])
        for svc in servicesToExport {
            servicesMap[scalar(svc.name)] = .mapping(serviceMapping(svc))
        }

        var root = Node.Mapping([])
        root[scalar("services")] = .mapping(servicesMap)

        // 최상위 networks: project_networks + 서비스가 참조한 이름
        var networksMap = Node.Mapping([])
        for net in project.projectNetworks {
            networksMap[scalar(net.name)] = driverMapping(net.driver)
        }
        for svc in servicesToExport {
            guard let net = svc.network?.trimmingCharacters(in: .whitespacesAndNewlines),
                !net.isEmpty
            else { continue }
            let key = scalar(net)
            if networksMap[key] == nil { networksMap[key] = nullNode }
        }
        if !networksMap.isEmpty { root[scalar("networks")] = .mapping(networksMap) }

        // 최상위 volumes: named_volumes + 서비스가 참조한 named volume
        var volumesMap = Node.Mapping([])
        for vol in project.namedVolumes {
            volumesMap[scalar(vol.name)] = driverMapping(vol.driver)
        }
        for svc in servicesToExport {
            for mount in svc.volumes ?? [] {
                let source = mount.source.trimmingCharacters(in: .whitespacesAndNewlines)
                guard mount.mountType == "volume", !source.isEmpty else { continue }
                let key = scalar(source)
                if volumesMap[key] == nil { volumesMap[key] = nullNode }
            }
        }
        if !volumesMap.isEmpty { root[scalar("volumes")] = .mapping(volumesMap) }

        let body: String
        do {
            // allowUnicode: 한글 env 값을 \uXXXX로 escape하지 않는다 (serde_yaml과 동일).
            // width -1: 긴 스칼라를 접지 않는다.
            body = try Yams.serialize(
                node: .mapping(root), width: -1, allowUnicode: true)
        } catch {
            throw ComposeError.serializeFailed("\(error)")
        }
        return redactionNote(for: servicesToExport) + body
    }

    /// 시크릿 build arg는 값이 빠진 채 내보내지므로, 무엇이 빠졌는지 파일 상단 주석으로
    /// 남긴다 — 안 그러면 이 파일을 그대로 `docker compose`에 물린 사람이 빌드가 왜
    /// 깨지는지 알 방법이 없다. 뺄 것이 없으면 빈 문자열.
    public static func redactionNote(for services: [Service]) -> String {
        let redacted = services.compactMap { svc -> (name: String, keys: [String])? in
            let keys = svc.buildArgs
                .filter { $0.secret && !$0.key.trimmingCharacters(in: .whitespaces).isEmpty }
                .map(\.key)
            return keys.isEmpty ? nil : (svc.name, keys)
        }
        guard !redacted.isEmpty else { return "" }
        var note = "# note: the following secret build args were redacted from this export\n"
        note += "#       (they remain encrypted in the app's project store):\n"
        for entry in redacted {
            note += "#   service '\(entry.name)': \(entry.keys.joined(separator: ", "))\n"
        }
        return note + "\n"
    }

    public static func exportFile(project: Project, path: String) throws {
        let yaml = try composeYAML(from: project)
        do {
            try yaml.write(to: URL(fileURLWithPath: path), atomically: true, encoding: .utf8)
        } catch {
            throw ComposeError.writeFailed("\(error)")
        }
    }

    // ─── 순수 변환 헬퍼 (Rust와 1:1) ─────────────────────────────────────────

    /// `"src:dst:ro"` → [VolumeMount]. Rust `splitn(3, ':')` 대응이라 **빈 조각도 유지**하고
    /// 3번째 조각은 `"ro"`일 때만 readonly. `/` 또는 `.`로 시작하는 source는 bind.
    public static func parseVolume(_ spec: String) -> VolumeMount {
        let parts = spec.split(separator: ":", maxSplits: 2, omittingEmptySubsequences: false)
            .map(String.init)
        let source = parts[0]
        return VolumeMount(
            mountType: source.hasPrefix("/") || source.hasPrefix(".") ? "bind" : "volume",
            source: source,
            target: parts.count >= 2 ? parts[1] : source,
            readonly: parts.count >= 3 && parts[2] == "ro")
    }

    /// compose `environment` 값 → [EnvVarEntry]. 맵(`{KEY: value}`)과
    /// 리스트(`["KEY=value"]`) 양쪽을 받는다 (Rust `parse_compose_environment`와 동일:
    /// 리스트 항목에 `=`가 없으면 버리고, `"=v"`는 빈 키 엔트리가 된다).
    ///
    /// 받는 타입은 내부 파서가 넘기는 `Yams.Node`, 또는 호출자가 직접 만든
    /// `[String: Any]` / `[Any]`. Swift Dictionary는 순서가 없어 **키 정렬** 결과를 주고,
    /// Node 경로는 YAML 문서 순서를 유지한다.
    public static func parseEnvironment(_ value: Any?) -> [EnvVarEntry] {
        switch value {
        case let node as Node:
            return envEntries(from: node)
        case let map as [String: Any]:
            return map.sorted { $0.key < $1.key }.map { entry($0.key, plainScalarText($0.value)) }
        case let list as [Any]:
            return list.compactMap { $0 as? String }.compactMap(assignmentEntry)
        default:
            return []
        }
    }

    // ─── import 내부 ────────────────────────────────────────────────────────

    /// Rust: `build`가 문자열(`build: ./path`)이면 None, 매핑이면 `dockerfile` 키.
    private static func dockerfile(fromBuild build: Node?) -> String? {
        guard let build else { return nil }
        if build.scalar != nil { return nil }
        return serdeString(build.mapping?["dockerfile"])
    }

    /// compose `build.args` → [BuildArg] (Rust `parse_build_args`).
    /// 맵(`{K: v}`)과 리스트(`["K=v"]`) 양쪽을 받는다. 리스트는 **첫 `=`에서만** 자르고
    /// (`FOO=a=b=c` → `a=b=c`), `=`가 없으면 값이 빈 문자열이다. 빈 키는 버리고,
    /// 같은 키가 두 번 나오면 나중 값이 이긴다(첫 위치 유지).
    ///
    /// **가져온 값은 절대 secret이 아니다** — compose 파일에는 그 정보가 없다.
    /// 시크릿으로 쓸 값은 사용자가 UI에서 직접 표시해야 암호화된다.
    private static func buildArgs(fromBuild build: Node?) -> [BuildArg] {
        guard let args = build?.mapping?["args"] else { return [] }
        var out: [BuildArg] = []
        func put(_ rawKey: String, _ value: String) {
            let key = rawKey.trimmingCharacters(in: .whitespaces)
            guard !key.isEmpty else { return }
            if let index = out.firstIndex(where: { $0.key == key }) {
                out[index].value = value
            } else {
                out.append(BuildArg(key: key, value: value))
            }
        }
        if let map = args.mapping {
            for (keyNode, valueNode) in map {
                guard let key = serdeString(keyNode) else { continue }
                put(key, envScalarText(valueNode))
            }
        } else if let seq = args.sequence {
            for item in seq {
                guard let text = serdeString(item) else { continue }
                guard let eq = text.firstIndex(of: "=") else {
                    put(text, "")
                    continue
                }
                put(String(text[text.startIndex..<eq]), String(text[text.index(after: eq)...]))
            }
        }
        return out
    }

    /// Rust: 문자열이면 그대로, 시퀀스면 공백 join(빈 시퀀스는 `""`), 그 외 None.
    private static func command(from node: Node?) -> String? {
        guard let node else { return nil }
        if let seq = node.sequence {
            return seq.compactMap(serdeString).joined(separator: " ")
        }
        return serdeString(node)
    }

    /// 리스트 형태 `[db, redis]`와 확장 형태 `{db: {condition: ...}}`(키만) 양쪽.
    private static func dependsOn(from node: Node?) -> [String] {
        guard let node else { return [] }
        if let seq = node.sequence { return seq.compactMap(serdeString) }
        if let map = node.mapping { return map.keys.compactMap(serdeString) }
        return []
    }

    /// `deploy.resources.limits.cpus` → `cpus`. Rust는 여기서 String **과 Number**를 받는다.
    private static func cpus(from svc: Node.Mapping?) -> String? {
        let limit = svc?["deploy"]?.mapping?["resources"]?.mapping?["limits"]?.mapping?["cpus"]
        return numberOrString(limit) ?? numberOrString(svc?["cpus"])
    }

    /// `deploy.resources.limits.memory` → `mem_limit`. cpus와 달리 **String만** 받는다
    /// (Rust가 `as_str()`만 쓴다 — `memory: 512`는 무시).
    private static func memory(from svc: Node.Mapping?) -> String? {
        let limit = svc?["deploy"]?.mapping?["resources"]?.mapping?["limits"]?.mapping?["memory"]
        return serdeString(limit) ?? serdeString(svc?["mem_limit"])
    }

    /// 최상위 `networks:` / `volumes:` 공용 파서. `external: true`는 건너뛰고
    /// 문자열이 아닌 키도 건너뛴다 (Rust `name_val.as_str()?`).
    private static func namedEntries(_ map: Node.Mapping) -> [(name: String, driver: String?)] {
        map.compactMap { key, value in
            guard let name = serdeString(key) else { return nil }
            if serdeBool(value.mapping?["external"]) == true { return nil }
            return (name, serdeString(value.mapping?["driver"]))
        }
    }

    private static func envEntries(from node: Node?) -> [EnvVarEntry] {
        guard let node else { return [] }
        if let map = node.mapping {
            return map.compactMap { key, value in
                serdeString(key).map { entry($0, envScalarText(value)) }
            }
        }
        if let seq = node.sequence {
            return seq.compactMap(serdeString).compactMap(assignmentEntry)
        }
        return []
    }

    private static func assignmentEntry(_ s: String) -> EnvVarEntry? {
        guard let eq = s.firstIndex(of: "=") else { return nil }
        return entry(String(s[s.startIndex..<eq]), String(s[s.index(after: eq)...]))
    }

    private static func entry(_ key: String, _ value: String) -> EnvVarEntry {
        EnvVarEntry(key: key, value: value, source: "manual", secret: false, profile: "default")
    }

    // ─── export 내부 ────────────────────────────────────────────────────────

    private static func singleModeService(of project: Project) -> Service {
        Service(
            id: project.id,
            name: project.name,
            isDefault: true,
            image: project.image,
            dockerfile: project.dockerfile,
            ports: project.ports,
            volumes: project.volumes.isEmpty ? nil : project.volumes,
            workingDir: project.workingDir,
            startupCommand: project.startupCommand,
            remoteDebug: project.remoteDebug,
            debugPort: project.debugPort,
            envVars: project.envVars,
            envBinding: project.envBinding,
            network: project.network,
            restart: nil,
            dependsOn: [],
            cpus: project.cpus,
            memory: project.memory)
    }

    /// 키 삽입 순서는 Rust `export_compose`와 동일:
    /// image|build → ports → volumes → environment → command → working_dir →
    /// networks → restart → depends_on → deploy.
    private static func serviceMapping(_ svc: Service) -> Node.Mapping {
        var map = Node.Mapping([])

        if let image = svc.image {
            map[scalar("image")] = scalar(image)
        } else if let dockerfile = svc.dockerfile {
            var build = Node.Mapping([])
            build[scalar("context")] = scalar(".")
            build[scalar("dockerfile")] = scalar(dockerfile)
            // 시크릿 build arg는 내보내지 않는다 — 파일 상단 주석으로만 알린다
            // (`redactedBuildArgKeys`). compose 파일은 보통 커밋되기 때문이다.
            var args = Node.Mapping([])
            for arg in svc.buildArgs where !arg.secret {
                let key = arg.key.trimmingCharacters(in: .whitespaces)
                if key.isEmpty { continue }
                args[scalar(key)] = scalar(arg.value)
            }
            if !args.isEmpty { build[scalar("args")] = .mapping(args) }
            map[scalar("build")] = .mapping(build)
        }

        if !svc.ports.isEmpty {
            map[scalar("ports")] = .sequence(.init(svc.ports.map(scalar)))
        }

        if let volumes = svc.volumes, !volumes.isEmpty {
            map[scalar("volumes")] = .sequence(
                .init(
                    volumes.map {
                        scalar("\($0.source):\($0.target)" + ($0.readonly ? ":ro" : ""))
                    }))
        }

        if !svc.envVars.isEmpty {
            var env = Node.Mapping([])
            // 같은 키가 여러 프로파일에 있으면 첫 위치에 마지막 값이 남는다
            // (serde_yaml `Mapping`(IndexMap) 삽입 의미와 동일).
            for entry in svc.envVars { env[scalar(entry.key)] = scalar(entry.value) }
            map[scalar("environment")] = .mapping(env)
        }

        if let command = svc.startupCommand {
            map[scalar("command")] = scalar(command)
        }

        if let workingDir = svc.workingDir,
            !workingDir.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            map[scalar("working_dir")] = scalar(workingDir)
        }

        if let network = svc.network {
            map[scalar("networks")] = .sequence(.init([scalar(network)]))
        }

        if let restart = svc.restart, !restart.isEmpty, restart != "no" {
            map[scalar("restart")] = scalar(restart)
        }

        if !svc.dependsOn.isEmpty {
            map[scalar("depends_on")] = .sequence(.init(svc.dependsOn.map(scalar)))
        }

        if svc.cpus != nil || svc.memory != nil {
            var limits = Node.Mapping([])
            if let cpus = svc.cpus, !cpus.isEmpty { limits[scalar("cpus")] = scalar(cpus) }
            if let memory = svc.memory, !memory.isEmpty {
                limits[scalar("memory")] = scalar(memory)
            }
            if !limits.isEmpty {
                var resources = Node.Mapping([])
                resources[scalar("limits")] = .mapping(limits)
                var deploy = Node.Mapping([])
                deploy[scalar("resources")] = .mapping(resources)
                map[scalar("deploy")] = .mapping(deploy)
            }
        }
        return map
    }

    private static func driverMapping(_ driver: String?) -> Node {
        guard let driver else { return nullNode }
        var map = Node.Mapping([])
        map[scalar("driver")] = scalar(driver)
        return .mapping(map)
    }

    /// ponytail: Yams `Node`가 Sendable이 아니라 static let으로 둘 수 없다 — 매번 만든다.
    private static var nullNode: Node { Node("null", Tag(.null)) }

    /// 문자열 스칼라 노드. [looksNonString]에 걸리는 값은 **인용**해서 쓴다 —
    /// libyaml 이미터는 str 태그라도 `5432`·`true`·`""`를 그냥 평문으로 뱉어
    /// 다시 읽으면 문자열이 아니게 되기 때문이다 (serde_yaml은 `'5432'`로 인용했다).
    private static func scalar(_ s: String) -> Node {
        Node(s, Tag(.str), looksNonString(s) ? .singleQuoted : .any)
    }

    // ─── serde_yaml 스칼라 해석 재현 ────────────────────────────────────────

    private static let nullLiterals: Set<String> = ["", "~", "null", "Null", "NULL"]
    private static let boolLiterals: Set<String> = [
        "true", "True", "TRUE", "false", "False", "FALSE",
    ]

    /// 인용 없는 스칼라 원문이 serde_yaml에서 String이 **아닌** 값(null/bool/number)으로
    /// 해석되는지. import(문자열 판정)와 export(인용 여부)가 같은 함수를 쓰므로
    /// 왕복이 구조적으로 보장된다.
    ///
    /// ponytail: 16진수(`0x1F`)·`.inf`·`1_000`처럼 serde_yaml만 숫자로 보는 표기는
    /// 문자열로 남는다 — compose 값으로 나올 일이 없어 판정에 넣지 않았다.
    static func looksNonString(_ s: String) -> Bool {
        if nullLiterals.contains(s) || boolLiterals.contains(s) { return true }
        guard let first = s.unicodeScalars.first,
            "0123456789+-.".unicodeScalars.contains(first)
        else { return false }  // "nan"/"infinity"를 숫자로 먹지 않도록 첫 글자를 제한
        return Int(s) != nil || Double(s) != nil
    }

    /// Rust `Value::as_str()` 대응 — serde_yaml이 String으로 봤을 스칼라만 돌려준다.
    /// 인용·블록 스칼라는 무조건 문자열, 평문은 [looksNonString] 판정.
    private static func serdeString(_ node: Node?) -> String? {
        guard let scalar = node?.scalar else { return nil }
        if isQuoted(scalar.style) { return scalar.string }
        return looksNonString(scalar.string) ? nil : scalar.string
    }

    /// Rust `Value::as_bool()` 대응 — `true`/`false` 평문만 Bool
    /// (`yes`/`no`는 serde_yaml에서 문자열이므로 nil).
    private static func serdeBool(_ node: Node?) -> Bool? {
        guard let scalar = node?.scalar, !isQuoted(scalar.style) else { return nil }
        switch scalar.string {
        case "true", "True", "TRUE": return true
        case "false", "False", "FALSE": return false
        default: return nil
        }
    }

    /// String 또는 Number를 받는 자리(cpus)용 — Bool·Null·비스칼라만 nil.
    private static func numberOrString(_ node: Node?) -> String? {
        guard let scalar = node?.scalar else { return nil }
        if let s = serdeString(node) { return s }
        return boolLiterals.contains(scalar.string) || nullLiterals.contains(scalar.string)
            ? nil : scalar.string
    }

    /// env 값 변환. Rust: String→그대로, Number/Bool→문자열화, 그 외(Null·시퀀스·매핑)→`""`.
    private static func envScalarText(_ node: Node) -> String {
        guard let scalar = node.scalar else { return "" }
        if isQuoted(scalar.style) { return scalar.string }
        return nullLiterals.contains(scalar.string) ? "" : scalar.string
    }

    /// [parseEnvironment]의 `[String: Any]` 경로용 값 변환 (Node 없이 호출될 때).
    private static func plainScalarText(_ value: Any) -> String {
        switch value {
        case let b as Bool: return b ? "true" : "false"
        case let s as String: return s
        case let i as Int: return String(i)
        case let d as Double: return String(d)
        default: return ""
        }
    }

    private static func isQuoted(_ style: Node.Scalar.Style) -> Bool {
        switch style {
        case .singleQuoted, .doubleQuoted, .literal, .folded: return true
        default: return false
        }
    }
}
