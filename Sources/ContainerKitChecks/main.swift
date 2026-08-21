import ContainerKit
import CryptoKit
import Foundation

// CLT-only 환경에는 XCTest가 없어 `swift run ContainerKitChecks`로 검증한다.
// 픽스처는 이관 전 Rust 구현(src-tauri/src/cli/types.rs, 컷오버로 제거 — git 히스토리 참고)
// 테스트의 실제 1.0.0 출력을 그대로 가져왔다
// (pre-1.0 LIST_LEGACY 픽스처는 1.0.0 최소 버전 정책에 따라 미포팅).

var failures = 0

/// 백그라운드 스트림 태스크가 라인을 모으는 스레드 안전 수집기.
final class LineCollector: @unchecked Sendable {
    private let lock = NSLock()
    private var lines: [String] = []

    func append(_ line: String) {
        lock.lock()
        lines.append(line)
        lock.unlock()
    }

    func snapshot() -> [String] {
        lock.lock()
        defer { lock.unlock() }
        return lines
    }
}

@MainActor
func checkEqual<T: Equatable>(_ actual: T, _ expected: T, _ label: String, line: Int = #line) {
    if actual == expected {
        print("ok   \(label)")
    } else {
        failures += 1
        print("FAIL \(label): \(actual) != \(expected) (main.swift:\(line))")
    }
}

/// types.rs LIST_1_0_0 — 실제 `container list -a --format json` 출력 (1.0.0).
let list100 = #"""
[{"id":"schema-registry","status":{"networks":[{"hostname":"schema-registry.ddocdoc.local.","ipv4Address":"192.168.64.2/24","network":"default"}],"startedDate":"2026-08-19T06:18:09Z","state":"running"},"configuration":{"id":"schema-registry","image":{"reference":"docker.io/confluentinc/cp-schema-registry:7.8.0"},"publishedPorts":[{"containerPort":8081,"hostPort":8081,"proto":"tcp"}],"labels":{"com.acd.project":"ddocdoc-local-machine"},"creationDate":"2026-08-19T06:18:08Z","networks":[{"network":"default","options":{"hostname":"schema-registry.ddocdoc.local.","mtu":1280}}]}}]
"""#

/// types.rs LIST_STOPPED — 정지 컨테이너는 configuration.networks에서 hostname을 얻는다.
let listStopped = #"""
[{"id":"redis","status":{"networks":[],"state":"stopped"},"configuration":{"id":"redis","image":{"reference":"docker.io/library/redis:7"},"publishedPorts":[],"labels":{},"creationDate":"2026-04-15T01:11:31Z","networks":[{"network":"default","options":{"hostname":"redis.ddocdoc.local."}}]}}]
"""#

/// types.rs IMAGE_1_0_0.
let image100 = #"""
[{"id":"3f7b939115cd","configuration":{"name":"docker.io/apache/kafka:4.0.0","creationDate":"2025-03-14T08:43:09Z","descriptor":{"digest":"sha256:3f7b939115cdaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","mediaType":"application/vnd.oci.image.index.v1+json","size":1609}},"variants":[{"size":216397265,"digest":"sha256:abc"}]}]
"""#

/// types.rs VOLUME_1_0_0.
let volume100 = #"""
[{"id":"service_mongo","configuration":{"creationDate":"2026-04-21T05:15:28Z","driver":"local","format":"ext4","labels":{},"name":"service_mongo","options":{},"sizeInBytes":1073741824,"source":"/tmp/volume.img"}}]
"""#

/// types.rs NETWORK_1_0_0.
let network100 = #"""
[{"id":"default","configuration":{"creationDate":"2026-04-14T09:19:28Z","labels":{"com.apple.container.resource.role":"builtin"},"mode":"nat","name":"default","options":{"variant":"reserved"},"plugin":"container-network-vmnet"},"status":{"ipv4Gateway":"192.168.64.1","ipv4Subnet":"192.168.64.0/24","ipv6Subnet":"fd4a:cbb0:4726:2266::/64"}}]
"""#

/// properties.rs LIST — 실제 `container system property list` 출력 (1.0.0).
let propertyList100 = """

[build]
cpus = 2
image = "ghcr.io/apple/container-builder-shim/builder:0.12.0"
memory = "2048mb"
rosetta = true

[container]
cpus = 4
memory = "1gb"

[dns]

[registry]
domain = "docker.io"
"""

/// system.rs 문서 주석의 `container system version` 출력 (1.0.0).
let versionTable100 = """
COMPONENT            VERSION  BUILD    COMMIT
container            1.0.0    release  unspecified
container-apiserver  1.0.0    release  unspecified
"""

/// 이 머신의 실제 `container inspect schema-registry` 출력 (1.0.0, 정지 상태).
let inspectStopped100 = #"""
[{"configuration":{"capAdd":[],"capDrop":[],"creationDate":"1970-01-01T00:00:00Z","dns":{"domain":"ddocdoc.local","nameservers":[],"options":[],"searchDomains":[]},"id":"schema-registry","image":{"descriptor":{"digest":"sha256:ae0695b092314be82fe32058c276d99224855090a77ec169423cf82e02d5e3ac","mediaType":"application\/vnd.docker.distribution.manifest.list.v2+json","size":743},"reference":"docker.io\/confluentinc\/cp-schema-registry:7.8.0"},"initProcess":{"arguments":[],"environment":["SCHEMA_REGISTRY_HOST_NAME=schema-registry.ddocdoc.local","container=oci","PATH=\/usr\/local\/sbin:\/usr\/local\/bin:\/usr\/sbin:\/usr\/bin:\/sbin:\/bin","SCHEMA_REGISTRY_KAFKASTORE_BOOTSTRAP_SERVERS=kafka.ddocdoc.local:9092","COMPONENT=schema-registry","SCHEMA_REGISTRY_LISTENERS=http:\/\/0.0.0.0:8081","LANG=C.UTF-8","LD_LIBRARY_PATH=\/usr\/local\/lib64:\/usr\/local\/lib:","CUB_CLASSPATH=\"\/usr\/share\/java\/cp-base-new\/*\""],"executable":"\/etc\/confluent\/docker\/run","rlimits":[],"supplementalGroups":[],"terminal":false,"user":{"raw":{"userString":"appuser"}},"workingDirectory":"\/app"},"labels":{"com.acd.project":"ddocdoc-local-machine"},"mounts":[{"destination":"\/app","options":[],"source":"\/Users\/yoonho.go\/workspace\/ddocdoc-local-machine\/","type":{"virtiofs":{}}}],"networks":[{"network":"default","options":{"hostname":"schema-registry.ddocdoc.local.","mtu":1280}}],"platform":{"architecture":"arm64","os":"linux"},"publishedPorts":[{"containerPort":8081,"count":1,"hostAddress":"0.0.0.0","hostPort":8081,"proto":"tcp"}],"publishedSockets":[],"readOnly":false,"resources":{"cpuOverhead":1,"cpus":4,"memoryInBytes":1073741824},"rosetta":false,"runtimeHandler":"container-runtime-linux","ssh":false,"sysctls":{},"useInit":false,"virtualization":false},"id":"schema-registry","status":{"networks":[],"state":"stopped"}}]
"""#

do {
    // parses_container_list_1_0_0
    let running: [ContainerListEntry] = try ContainerCLI.decodeJSONArray(list100)
    let c = Container(entry: running[0])
    checkEqual(c.id, "schema-registry", "running: id")
    checkEqual(c.image, "docker.io/confluentinc/cp-schema-registry:7.8.0", "running: image")
    checkEqual(c.state, "running", "running: state")
    checkEqual(c.status, "Up since 2026-08-19T06:18:09Z", "running: status")
    checkEqual(c.ports, "0.0.0.0:8081->8081/tcp", "running: ports (proto 필드)")
    checkEqual(c.project, "ddocdoc-local-machine", "running: project label")
    checkEqual(c.hostname, "schema-registry.ddocdoc.local", "running: runtime hostname")
    checkEqual(c.createdAt, "2026-08-19T06:18:08Z", "running: createdAt")

    // falls_back_to_configured_hostname_when_stopped
    let stopped: [ContainerListEntry] = try ContainerCLI.decodeJSONArray(listStopped)
    let s = Container(entry: stopped[0])
    checkEqual(s.state, "stopped", "stopped: state")
    checkEqual(s.status, "stopped", "stopped: status")
    checkEqual(s.hostname, "redis.ddocdoc.local", "stopped: configured hostname")
    checkEqual(s.ports, "", "stopped: ports 없음")

    // 빈 출력 / JSON-lines 폴백
    let empty: [ContainerListEntry] = try ContainerCLI.decodeJSONArray("  \n ")
    checkEqual(empty.count, 0, "빈 출력 → 빈 배열")

    // parses_image_list_1_0_0 (types.rs IMAGE_1_0_0 픽스처)
    let images: [ImageListEntry] = try ContainerCLI.decodeJSONArray(image100)
    let img = Image(entry: images[0])
    checkEqual(img.repository, "docker.io/apache/kafka", "image: repository")
    checkEqual(img.tag, "4.0.0", "image: tag")
    checkEqual(img.id, "3f7b939115cd", "image: id (digest 앞 12자)")
    checkEqual(img.size, "206.4 MB", "image: size (variants 합산)")
    checkEqual(img.createdAt, "2025-03-14T08:43:09Z", "image: createdAt")

    // parses_volume_list_1_0_0 (types.rs VOLUME_1_0_0 픽스처)
    let volumes: [VolumeListEntry] = try ContainerCLI.decodeJSONArray(volume100)
    let vol = Volume(entry: volumes[0])
    checkEqual(vol.name, "service_mongo", "volume: name")
    checkEqual(vol.driver, "local", "volume: driver")
    checkEqual(vol.format, "ext4", "volume: format")
    checkEqual(vol.size, "1.0 GB", "volume: size")
    checkEqual(vol.createdAt, "2026-04-21T05:15:28Z", "volume: createdAt")

    // parses_network_list_1_0_0 (types.rs NETWORK_1_0_0 픽스처)
    let networks: [NetworkListEntry] = try ContainerCLI.decodeJSONArray(network100)
    let net = Network(entry: networks[0])
    checkEqual(net.name, "default", "network: name")
    checkEqual(net.driver, "container-network-vmnet", "network: plugin 평문 문자열")
    checkEqual(net.scope, "192.168.64.0/24", "network: scope = ipv4Subnet")
    checkEqual(net.ipv6, true, "network: ipv6")

    // flattens_sections_into_dotted_keys (properties.rs LIST 픽스처)
    let props = SystemProperties.parse(propertyList100)
    checkEqual(props["container.cpus"], "4", "properties: container.cpus")
    checkEqual(props["container.memory"], "1gb", "properties: container.memory")
    checkEqual(props["build.cpus"], "2", "properties: build.cpus")
    checkEqual(props["build.memory"], "2048mb", "properties: build.memory")
    checkEqual(props["registry.domain"], "docker.io", "properties: registry.domain")
    checkEqual(props["dns.domain"], nil, "properties: 빈 섹션은 키 없음")
    checkEqual(props["build.rosetta"], "true", "properties: 따옴표 없는 값")

    // system version 테이블 파싱 (system.rs 문서 주석의 1.0.0 출력)
    checkEqual(ContainerSystem.parseVersionTable(versionTable100), "1.0.0", "version: 테이블에서 container 행")
    checkEqual(ContainerSystem.parseVersionTable("  0.9.0\n"), "0.9.0", "version: 단일 라인 폴백")

    // container inspect (실제 1.0.0 출력 픽스처, 정지 상태)
    let detail = try ContainerDetail.parse(inspectOutput: inspectStopped100)
    checkEqual(detail.id, "schema-registry", "inspect: id")
    checkEqual(detail.image, "docker.io/confluentinc/cp-schema-registry:7.8.0", "inspect: image")
    checkEqual(detail.state, "stopped", "inspect: state")
    checkEqual(detail.status, "stopped", "inspect: status")
    checkEqual(detail.created, "1970-01-01T00:00:00Z", "inspect: created")
    checkEqual(detail.platform, "linux/arm64", "inspect: platform")
    checkEqual(detail.envVars.count, 9, "inspect: envVars 개수")
    checkEqual(detail.envVars.first, "SCHEMA_REGISTRY_HOST_NAME=schema-registry.ddocdoc.local", "inspect: envVars[0]")
    checkEqual(detail.ports, [PortBinding(containerPort: "8081", hostPort: "8081", proto: "tcp")], "inspect: ports")
    checkEqual(detail.mounts, [MountInfo(mountType: "virtiofs", source: "/Users/yoonho.go/workspace/ddocdoc-local-machine/", destination: "/app")], "inspect: mounts (type 키 추출)")
    checkEqual(detail.networks.count, 0, "inspect: 정지 상태 런타임 네트워크 없음")
    checkEqual(detail.cmd, "", "inspect: cmd (빈 arguments)")
    checkEqual(detail.entrypoint, "/etc/confluent/docker/run", "inspect: entrypoint")
    checkEqual(detail.hostname, "schema-registry.ddocdoc.local", "inspect: 구성 hostname 폴백 + 점 제거")
    checkEqual(detail.workingDir, "/app", "inspect: workingDirectory")
    checkEqual(detail.user, "appuser", "inspect: user.raw.userString")
    checkEqual(detail.labels, [LabelEntry(key: "com.acd.project", value: "ddocdoc-local-machine")], "inspect: labels")
    checkEqual(detail.restartPolicy, "", "inspect: restartPolicy 부재")
    checkEqual(detail.pid, nil, "inspect: pid 부재")
    checkEqual(detail.rawJSON.contains("\"id\" : \"schema-registry\"") || detail.rawJSON.contains("\"id\":\"schema-registry\""), true, "inspect: rawJSON 보존")

    // container stats — 정지 컨테이너의 실제 출력은 `[]` → emptyResult
    do {
        _ = try ContainerStats.parse("[]")
        checkEqual(false, true, "stats: 빈 배열은 에러여야 함")
    } catch let e as ContainerCLIError {
        checkEqual(e.description, "stats 결과가 비어 있음", "stats: 빈 배열 → emptyResult")
    }

    // stats 단위 포매터 (container.rs 로컬 format_bytes와 동일 규칙)
    let statsOne = try ContainerStats.parse(
        #"[{"memoryUsageBytes":536870912,"memoryLimitBytes":1073741824,"networkRxBytes":1024,"networkTxBytes":0,"blockReadBytes":0,"blockWriteBytes":2097152,"cpuUsageUsec":1500000,"numProcesses":12}]"#)
    checkEqual(statsOne.memoryUsage, "512.00 MiB", "stats: memoryUsage GiB/MiB 포맷")
    checkEqual(statsOne.memoryLimit, "1.00 GiB", "stats: memoryLimit")
    checkEqual(statsOne.memoryPercent, "50.0%", "stats: memoryPercent")
    checkEqual(statsOne.cpuPercent, "1.50%", "stats: cpuUsageUsec → %.2f")
    checkEqual(statsOne.netIO, "1.00 KiB / 0 B", "stats: netIO")
    checkEqual(statsOne.blockIO, "0 B / 2.00 MiB", "stats: blockIO")
    checkEqual(statsOne.pids, "12", "stats: pids")

    // ─── EnvCrypto (crypto.rs 테스트 4종 + 교차 구현 픽스처) ───
    let key = SymmetricKey(data: Data(0..<32)) // 픽스처 생성에 쓴 것과 동일한 키

    // test_encrypt_decrypt_roundtrip
    let original = "super-secret-password-123!@#"
    let encrypted = try EnvCrypto.encrypt(original, key: key)
    checkEqual(encrypted.hasPrefix("enc:v1:"), true, "crypto: 접두사")
    checkEqual(encrypted == original, false, "crypto: 암호문 != 평문")
    checkEqual(try EnvCrypto.decrypt(encrypted, key: key), original, "crypto: roundtrip")

    // test_decrypt_plaintext_passthrough
    checkEqual(try EnvCrypto.decrypt("not-encrypted-value", key: key), "not-encrypted-value", "crypto: 평문 passthrough")

    // test_is_encrypted
    checkEqual(EnvCrypto.isEncrypted("plain-value"), false, "crypto: isEncrypted(평문)")
    checkEqual(EnvCrypto.isEncrypted(encrypted), true, "crypto: isEncrypted(암호문)")

    // test_ensure_encrypted_idempotent
    let first = try EnvCrypto.ensureEncrypted("my-secret", key: key)
    let second = try EnvCrypto.ensureEncrypted(first, key: key)
    checkEqual(first, second, "crypto: ensureEncrypted 멱등")
    checkEqual(try EnvCrypto.decrypt(second, key: key), "my-secret", "crypto: ensureEncrypted 복호화")

    // Rust aes-gcm 크레이트(프로젝트와 동일 버전 계열)가 위 키로 생성한 실제 암호문 —
    // 기존 Tauri 앱이 저장한 시크릿을 그대로 복호화할 수 있음을 증명한다.
    let rustFixture = "enc:v1:ZGVmZ2hpamtsbW5vK2mxFQrEP/NODnKbvwYYmDbv7LgLgFXv59ZxhCcJLATpH0a0j5D84Q=="
    checkEqual(try EnvCrypto.decrypt(rustFixture, key: key), "cross-impl-secret-검증", "crypto: Rust aes-gcm 교차 복호화")

    // ─── EnvStore 모델 + 해석 ───
    // serde가 쓰는 snake_case 레이아웃 그대로의 스토어 JSON.
    let storeJSON = #"""
    {"profiles":[{"id":"abc-123","name":"default","env_vars":[{"key":"A","value":"1","source":"manual","secret":false},{"key":"B","value":"enc:v1:xxxx","source":"dotenv","secret":true,"source_file":"/tmp/.env","enabled":true},{"key":"A","value":"2","source":"infisical","secret":false,"enabled":true},{"key":"C","value":"off","source":"manual","secret":false,"enabled":false}],"infisical_config":{"project_id":"p1","environment":"dev","token":"tok"}}]}
    """#
    let store = try JSONDecoder().decode(EnvStoreConfig.self, from: Data(storeJSON.utf8))
    let profile = store.profiles[0]
    checkEqual(profile.name, "default", "envstore: 프로파일 디코딩")
    checkEqual(profile.envVars.count, 4, "envstore: env_vars 개수")
    checkEqual(profile.envVars[0].enabled, true, "envstore: enabled 기본값 true")
    checkEqual(profile.envVars[1].sourceFile, "/tmp/.env", "envstore: source_file 키")
    checkEqual(profile.infisicalConfig?.projectId, "p1", "envstore: infisical project_id")
    checkEqual(profile.infisicalConfig?.secretPath, "/", "envstore: secret_path 기본값")

    let resolved = EnvStore.resolvedVars(of: profile)
    checkEqual(resolved.map(\.key), ["A", "B"], "envstore: 해석 — disabled 제외, 중복 병합")
    checkEqual(resolved[0].value, "2", "envstore: key 충돌 시 후순위 우선")

    let masked = EnvStore.maskProfileSecrets(profile)
    checkEqual(masked.envVars[1].value, "••••••••", "envstore: secret 마스킹")
    checkEqual(masked.envVars[0].value, "1", "envstore: 비밀 아닌 값 보존")
    checkEqual(masked.infisicalConfig?.token, "••••••••", "envstore: 토큰 마스킹")

    // 저장 왕복 — 인코딩 후 재디코딩해도 동일
    let reencoded = try JSONEncoder().encode(store)
    let store2 = try JSONDecoder().decode(EnvStoreConfig.self, from: reencoded)
    checkEqual(store2, store, "envstore: 인코딩 왕복 보존")

    // ─── projects.json 모델 (serde snake_case + 레거시 alias) ───
    let projectJSON = #"""
    {"projects":[{"id":"p1","name":"myproj","workspace_path":"/ws","project_type":"dockerfile","compose_networks":[{"name":"backend"}],"compose_volumes":[{"name":"data","driver":"local"}],"services":[{"id":"s1","name":"api","is_default":true,"image":"node:24","ports":["3000:3000"],"env_binding":{"profile_id":"prof1","select_all":true,"excluded_keys":["SKIP_ME"]},"depends_on":["db"]},{"id":"s2","name":"db","image":"mongo:8"}]}]}
    """#
    let projects = try JSONDecoder().decode(ProjectsConfig.self, from: Data(projectJSON.utf8)).projects
    let proj = projects[0]
    checkEqual(proj.debugPort, 9229, "project: debug_port 기본값")
    checkEqual(proj.activeProfile, "default", "project: active_profile 기본값")
    checkEqual(proj.profiles, ["default"], "project: profiles 기본값")
    checkEqual(proj.projectNetworks.map(\.name), ["backend"], "project: compose_networks alias")
    checkEqual(proj.namedVolumes.map(\.name), ["data"], "project: compose_volumes alias")
    checkEqual(proj.services.count, 2, "project: services 디코딩")
    checkEqual(proj.services[0].envBinding.profileId, "prof1", "project: 서비스 env_binding")
    checkEqual(proj.services[1].envBinding.selectAll, true, "project: env_binding 기본값")

    // 재인코딩하면 alias가 아닌 정식 키로 저장된다 (serde와 동일)
    let projData = try JSONEncoder().encode(proj)
    let projText = String(decoding: projData, as: UTF8.self)
    checkEqual(projText.contains("project_networks"), true, "project: 정식 키로 인코딩")
    checkEqual(projText.contains("compose_networks"), false, "project: alias는 인코딩 안 함")

    // build_args 왕복 — 모르는 키는 저장 시 사라지므로, 실제 파일에 있는 이 키가
    // 디코딩·재인코딩을 그대로 통과하는지 고정한다 (이 앱이 데이터를 지우지 않는 근거).
    let argsJSON = #"""
    {"id":"s9","name":"acct","build_args":[{"key":"NPM_TOKEN","value":"ghp_x","secret":false},{"key":"T","value":"enc:v1:CT","secret":true}]}
    """#
    let argSvc = try JSONDecoder().decode(Service.self, from: Data(argsJSON.utf8))
    checkEqual(argSvc.buildArgs.map(\.key), ["NPM_TOKEN", "T"], "project: build_args 디코딩")
    checkEqual(argSvc.buildArgs.map(\.secret), [false, true], "project: build_args secret 플래그")
    let argRe = try JSONDecoder().decode(
        Service.self, from: try JSONEncoder().encode(argSvc))
    checkEqual(argRe.buildArgs, argSvc.buildArgs, "project: build_args 인코딩 왕복 보존")
    checkEqual(
        String(decoding: try JSONEncoder().encode(argSvc), as: UTF8.self).contains("build_args"),
        true, "project: build_args snake_case 키로 인코딩")
    // 필드가 없는 구버전 파일은 빈 배열
    checkEqual(
        try JSONDecoder().decode(
            Service.self, from: Data(#"{"id":"s","name":"n"}"#.utf8)).buildArgs.isEmpty,
        true, "project: build_args 없으면 빈 배열")

    // ─── 위상 정렬 ───
    let sorted = try ProjectRunner.sortServicesByDependency(proj.services)
    checkEqual(sorted.map(\.name), ["db", "api"], "runner: depends_on 정렬 (db 먼저)")

    var cyclic = proj.services
    cyclic[1].dependsOn = ["api"] // api ↔ db 순환
    do {
        _ = try ProjectRunner.sortServicesByDependency(cyclic)
        checkEqual(false, true, "runner: 순환 의존성은 에러여야 함")
    } catch {
        checkEqual(true, true, "runner: 순환 의존성 감지")
    }

    // ─── container run 인자 조립 (run_single_service와 동일 순서) ───
    let svc = Service(
        id: "s1", name: "api", image: "node:24",
        ports: ["3000:3000", " ", "9000:9000"],
        volumes: [
            VolumeMount(mountType: "bind", source: "/src", target: "/app"),
            VolumeMount(mountType: "volume", source: "data", target: "/data", readonly: true),
            VolumeMount(mountType: "bind", source: " ", target: "/skip"),
        ],
        workingDir: "/app", remoteDebug: true, debugPort: nil,
        network: "backend", cpus: "2", memory: "1gb"
    )
    let args = ProjectRunner.runArguments(
        projectName: "myproj", service: svc, imageTag: "node:24",
        envPairs: [("KEY", "val")], globalEnvPairs: [("GK", "gv")])
    checkEqual(args, [
        "run", "-d", "--name", "api", "--label", "com.acd.project=myproj",
        "-v", "/src:/app", "-v", "data:/data:ro",
        "-w", "/app", "--cpus", "2", "--memory", "1gb", "--network", "backend",
        "-e", "KEY=val", "-e", "GK=gv",
        "-p", "3000:3000", "-p", "9000:9000",
        "-p", "9229:9229",
        "node:24",
    ], "runner: run 인자 순서·내용")

    let cmdArgs = ProjectRunner.runArguments(
        projectName: "p", service: Service(id: "s", name: "n", startupCommand: "npm run dev"),
        imageTag: "img", envPairs: [], globalEnvPairs: [])
    checkEqual(cmdArgs.suffix(4), ["img", "npm", "run", "dev"], "runner: startup command 분해")

    // ─── build 인자 조립 ───
    checkEqual(
        ProjectRunner.buildArguments(imageTag: "acd-x", dockerfile: "Dockerfile.dev"),
        ["build", "-t", "acd-x", "-f", "Dockerfile.dev", "."],
        "runner: build 기본 인자")
    checkEqual(
        ProjectRunner.buildArguments(
            imageTag: "acd-x", dockerfile: "Dockerfile",
            buildArgs: [("NODE_VERSION", "20"), (" ", "dropped"), ("URL", "https://x?a=b")]),
        ["build", "-t", "acd-x", "-f", "Dockerfile",
         "--build-arg", "NODE_VERSION=20", "--build-arg", "URL=https://x?a=b", "."],
        "runner: --build-arg 전달 + 빈 키 스킵")

    // ─── env 바인딩 필터 ───
    let bindVars = [
        GlobalEnvVar(key: "A", value: "1", source: "manual", secret: false),
        GlobalEnvVar(key: "SKIP_ME", value: "2", source: "manual", secret: false),
    ]
    let filtered = ProjectRunner.filterBinding(
        bindVars, binding: ProjectEnvBinding(profileId: "p", selectAll: true, excludedKeys: ["SKIP_ME"]))
    checkEqual(filtered.map(\.key), ["A"], "runner: select_all + 제외 필터")
    let picked = ProjectRunner.filterBinding(
        bindVars, binding: ProjectEnvBinding(profileId: "p", selectAll: false, selectedKeys: ["SKIP_ME"]))
    checkEqual(picked.map(\.key), ["SKIP_ME"], "runner: 명시 선택 필터")

    // ─── CLI 테이블 파싱 (dns list / registry list 공용) ───
    checkEqual(CLITable.parseTableFirstColumn(""), [], "table: 빈 출력")
    checkEqual(CLITable.parseTableFirstColumn("DOMAIN\n"), [], "table: 헤더만")
    checkEqual(CLITable.parseTableFirstColumn("DOMAIN\nddocdoc.local\ntest.local\n"),
               ["ddocdoc.local", "test.local"], "table: 헤더 스킵 + 행 수집")
    checkEqual(CLITable.parseTableFirstColumn("HOSTNAME  USERNAME  MODIFIED\ndocker.io  me  1d\n"),
               ["docker.io"], "table: 첫 컬럼만")
    checkEqual(CLITable.parseTableFirstColumn("DOMAIN\n\nfoo.local\n"), ["foo.local"], "table: 빈 줄 스킵")

    // ─── DNS 도메인 검증 (root 셸 인젝션 방어 — 원본 Rust에는 없던 가드) ───
    checkEqual(DNSService.isValidDomain("ddocdoc.local"), true, "dns: 정상 도메인")
    checkEqual(DNSService.isValidDomain(""), false, "dns: 빈 문자열 거부")
    checkEqual(DNSService.isValidDomain("a\"; rm -rf /"), false, "dns: 셸 메타문자 거부")
    checkEqual(DNSService.isValidDomain("a b"), false, "dns: 공백 거부")
    checkEqual(DNSService.isValidDomain("a$(id)"), false, "dns: 커맨드 치환 거부")

    // ─── 프로젝트 생성 기본값 ───
    let fresh = ProjectCRUD.newProject(name: "demo", workspacePath: "/ws", dockerfile: "Dockerfile.dev")
    checkEqual(fresh.name, "demo", "crud: 이름")
    checkEqual(fresh.workspacePath, "/ws", "crud: 워크스페이스 경로")
    checkEqual(fresh.projectType, "dockerfile", "crud: 프로젝트 타입")
    checkEqual(fresh.services.count, 1, "crud: 기본 서비스 1개 생성")
    checkEqual(fresh.services[0].isDefault, true, "crud: 기본 서비스 플래그")
    checkEqual(fresh.services[0].dockerfile, "Dockerfile.dev", "crud: dockerfile은 기본 서비스로")
    checkEqual(fresh.dockerfile, nil, "crud: 프로젝트 레벨 dockerfile은 nil")
    checkEqual(fresh.id != fresh.services[0].id, true, "crud: 프로젝트 id ≠ 서비스 id")
    // 저장 왕복 — 기존 Tauri 앱과 같은 스키마여야 한다
    let freshRoundTrip = try JSONDecoder().decode(
        Project.self, from: try JSONEncoder().encode(fresh))
    checkEqual(freshRoundTrip, fresh, "crud: JSON 왕복 보존")

    // ─── 시크릿 보존 (마스킹된 값이 되돌아와도 암호문을 파괴하지 않아야 한다) ───
    // 서비스 시크릿: 디스크에는 암호문, 들어온 값은 마스크 → 기존 암호문 유지
    let existingJSON = #"""
    {"id":"p1","name":"n","workspace_path":"/ws","project_type":"dockerfile","infisical_config":{"project_id":"pid","environment":"dev","token":"enc:v1:TOKEN"},"services":[{"id":"s1","name":"api","is_default":true,"env_vars":[{"key":"SECRET","value":"enc:v1:REAL","source":"manual","secret":true,"profile":"default"},{"key":"PLAIN","value":"v1","source":"manual","secret":false,"profile":"default"}]}]}
    """#
    let incomingJSON = #"""
    {"id":"p1","name":"renamed","workspace_path":"/ws","project_type":"dockerfile","infisical_config":{"project_id":"pid","environment":"dev","token":"••••••••"},"services":[{"id":"s1","name":"api","is_default":true,"env_vars":[{"key":"SECRET","value":"••••••••","source":"manual","secret":true,"profile":"default"},{"key":"PLAIN","value":"v2","source":"manual","secret":false,"profile":"default"}]}]}
    """#
    let existingProject = try JSONDecoder().decode(Project.self, from: Data(existingJSON.utf8))
    let incomingProject = try JSONDecoder().decode(Project.self, from: Data(incomingJSON.utf8))
    let merged = ProjectCRUD.preservingSecrets(incoming: incomingProject, existing: existingProject)
    checkEqual(merged.name, "renamed", "crud: 비밀 아닌 변경은 반영")
    checkEqual(merged.services[0].envVars.first { $0.key == "SECRET" }?.value, "enc:v1:REAL",
               "crud: 마스킹된 시크릿은 기존 암호문 유지")
    checkEqual(merged.services[0].envVars.first { $0.key == "PLAIN" }?.value, "v2",
               "crud: 비밀 아닌 env는 새 값 적용")
    checkEqual(merged.infisicalConfig?.token, "enc:v1:TOKEN", "crud: 마스킹된 토큰은 기존 값 유지")

    // ─── dotenv 파싱 (env_store.rs parse_dotenv 포팅) ───
    let dotenv = EnvStoreCRUD.parseDotenv("""
    # comment

    A=1
    B = "quoted"
    C='single'
    NOEQ
    =novalue
    D="
    """)
    checkEqual(dotenv.map(\.key), ["A", "B", "C", "D"], "dotenv: 주석·빈 줄·key 없는 줄 제외")
    checkEqual(dotenv.first { $0.key == "B" }?.value, "quoted", "dotenv: 쌍따옴표 제거")
    checkEqual(dotenv.first { $0.key == "C" }?.value, "single", "dotenv: 홑따옴표 제거")
    // Rust는 값이 따옴표 한 글자일 때 [1..0] 슬라이스로 패닉한다 — 여기서는 원문 유지
    checkEqual(dotenv.first { $0.key == "D" }?.value, "\"", "dotenv: 따옴표 한 글자는 원문 유지(Rust는 패닉)")
    // Swift의 split(separator:"\n")은 CRLF를 한 Character로 봐 쪼개지 못한다 → isNewline 사용
    checkEqual(EnvStoreCRUD.parseDotenv("A=1\r\nB=2\r\n").map(\.key), ["A", "B"], "dotenv: CRLF 처리")

    // ─── 변수 추가 병합 규칙 (add_global_env_var) ───
    let base = [
        GlobalEnvVar(key: "K", value: "old", source: "dotenv", secret: false),
    ]
    let addedManual = EnvStoreCRUD.appending(
        GlobalEnvVar(key: "K", value: "new", source: "manual", secret: false), to: base)
    checkEqual(addedManual.count, 2, "envcrud: 다른 source는 추가")
    checkEqual(addedManual[1].enabled, false, "envcrud: 활성 항목과 key 충돌 시 신규는 비활성")
    let replacedManual = EnvStoreCRUD.appending(
        GlobalEnvVar(key: "M", value: "v2", source: "manual", secret: false),
        to: [GlobalEnvVar(key: "M", value: "v1", source: "manual", secret: false)])
    checkEqual(replacedManual.count, 1, "envcrud: 같은 manual key는 교체")
    checkEqual(replacedManual[0].value, "v2", "envcrud: 교체된 값")

    // ─── enabled 토글 (toggle_global_env_var) ───
    let toggleBase = [
        GlobalEnvVar(key: "T", value: "1", source: "manual", secret: false),
        GlobalEnvVar(key: "T", value: "2", source: "dotenv", secret: false),
    ]
    let toggled = EnvStoreCRUD.toggled(toggleBase, key: "T", source: "dotenv", enabled: true)
    checkEqual(toggled.map(\.enabled), [false, true], "envcrud: 켜면 같은 key의 다른 source는 꺼진다")
    let toggledOff = EnvStoreCRUD.toggled(toggleBase, key: "T", source: "manual", enabled: false)
    checkEqual(toggledOff.map(\.enabled), [false, true], "envcrud: 끄면 대상만 꺼진다")

    // ─── dotenv 텍스트 생성 ───
    checkEqual(EnvStoreCRUD.dotenvText([
        GlobalEnvVar(key: "A", value: "1", source: "manual", secret: false),
        GlobalEnvVar(key: "B", value: "2", source: "manual", secret: false),
    ]), "A=1\nB=2\n", "envcrud: dotenv 텍스트 생성")

    // ─── Infisical 토큰 보존 (마스킹 값이 되돌아와도 암호문 파괴 금지) ───
    let cryptoKey = SymmetricKey(data: Data(0..<32))
    let existingCfg = InfisicalConfig(
        projectId: "p", environment: "dev",
        token: try EnvCrypto.encrypt("real-token", key: cryptoKey))
    let incomingMasked = InfisicalConfig(
        projectId: "p", environment: "dev", token: secretMask)
    let preserved = try EnvStoreCRUD.preservingToken(
        incoming: incomingMasked, existing: existingCfg, key: cryptoKey)
    checkEqual(preserved.token, existingCfg.token, "infisical: 마스킹된 토큰은 기존 암호문 유지")
    checkEqual(try EnvCrypto.decrypt(preserved.token ?? "", key: cryptoKey), "real-token",
               "infisical: 보존된 토큰이 복호화됨")
    // 새 토큰은 암호화되어 저장되고, 이미 암호화된 값은 이중 암호화되지 않는다
    let newToken = try EnvStoreCRUD.preservingToken(
        incoming: InfisicalConfig(projectId: "p", environment: "dev", token: "fresh"),
        existing: existingCfg, key: cryptoKey)
    checkEqual(EnvCrypto.isEncrypted(newToken.token ?? ""), true, "infisical: 새 토큰 암호화")
    checkEqual(try EnvCrypto.decrypt(newToken.token ?? "", key: cryptoKey), "fresh",
               "infisical: 새 토큰 복호화")
    let alreadyEncrypted = try EnvStoreCRUD.preservingToken(
        incoming: InfisicalConfig(projectId: "p", environment: "dev", token: existingCfg.token),
        existing: existingCfg, key: cryptoKey)
    checkEqual(alreadyEncrypted.token, existingCfg.token, "infisical: 이중 암호화 방지")

    // ─── Infisical export 인자 ───
    checkEqual(EnvStoreCRUD.infisicalExportArgs(
        projectId: "pid", environment: "dev", secretPath: "/", token: "tok").contains("--token=tok"),
        true, "infisical: 토큰 인자 포함")
    checkEqual(EnvStoreCRUD.infisicalExportArgs(
        projectId: "pid", environment: "dev", secretPath: "/", token: "").contains(where: { $0.hasPrefix("--token") }),
        false, "infisical: 빈 토큰은 인자 생략")

    // ─── 터미널 exec (AppleScript 보간 — dns_create와 같은 인젝션 위협군) ───
    checkEqual(TerminalLauncher.isSafeIdentifier("web-1"), true, "term: 정상 컨테이너명")
    checkEqual(TerminalLauncher.isSafeIdentifier(""), false, "term: 빈 이름 거부")
    checkEqual(TerminalLauncher.isSafeIdentifier("a\"; rm -rf /"), false, "term: 셸 메타문자 거부")
    checkEqual(TerminalLauncher.isSafeIdentifier("a b"), false, "term: 공백 거부")
    checkEqual(TerminalLauncher.isSafeIdentifier("a$(id)"), false, "term: 커맨드 치환 거부")
    checkEqual(TerminalLauncher.isSafeIdentifier("한글"), false, "term: 비ASCII 거부")
    checkEqual(TerminalLauncher.isSafeShellPath("/bin/zsh"), true, "term: 셸 절대경로 허용")
    checkEqual(TerminalLauncher.isSafeShellPath("/bin/sh; id"), false, "term: 셸 경로 인젝션 거부")
    checkEqual(TerminalLauncher.isSafeTerminalName("My Term.app"), true, "term: 터미널명 공백 허용")
    checkEqual(TerminalLauncher.isSafeTerminalName("a\"x"), false, "term: 터미널명 따옴표 거부")

    // 앱별 스크립트 형태 (Rust 포맷 문자열과 동일해야 한다)
    let iTermScript = try TerminalLauncher.appleScript(
        terminal: "iTerm", shell: "/bin/sh", containerID: "web-1",
        containerBin: "/usr/local/bin/container")
    checkEqual(iTermScript.contains("create window with default profile"), true, "term: iTerm 분기")
    checkEqual(iTermScript.contains("/usr/local/bin/container exec -it web-1 /bin/sh"), true,
               "term: iTerm 커맨드")
    let warpScript = try TerminalLauncher.appleScript(
        terminal: "Warp", shell: "/bin/sh", containerID: "web-1",
        containerBin: "/usr/local/bin/container")
    checkEqual(warpScript.contains("keystroke"), true, "term: Warp는 System Events keystroke")
    checkEqual(warpScript.contains("key code 36"), true, "term: Warp 엔터")
    let plainScript = try TerminalLauncher.appleScript(
        terminal: "Terminal", shell: "/bin/sh", containerID: "web-1",
        containerBin: "/usr/local/bin/container")
    checkEqual(plainScript.contains("do script"), true, "term: 기본 분기는 do script")

    // 위험한 입력은 스크립트 생성 자체가 거부돼야 한다
    do {
        _ = try TerminalLauncher.appleScript(
            terminal: "Terminal", shell: "/bin/sh", containerID: "a; id")
        checkEqual(false, true, "term: 인젝션 입력은 throw여야 함")
    } catch {
        checkEqual(true, true, "term: 인젝션 입력 거부")
    }

    // ─── 위상 정렬: 존재하지 않는 depends_on은 무시 (순환으로 오보하면 안 된다) ───
    let staleDeps = [
        Service(id: "s1", name: "api", dependsOn: ["deleted-service"]),
        Service(id: "s2", name: "db"),
    ]
    let sortedStale = try ProjectRunner.sortServicesByDependency(staleDeps)
    checkEqual(sortedStale.count, 2, "runner: 낡은 depends_on이 있어도 정렬 성공")
    checkEqual(Set(sortedStale.map(\.name)), Set(["api", "db"]), "runner: 서비스 유실 없음")

    // ─── 오케스트레이터 이름 규칙·정책 (순수 함수) ───
    checkEqual(ProjectOrchestrator.singleContainerName(projectId: "abcdef1234567890"),
               "acd-project-abcdef12", "orch: 컨테이너명 = id 앞 8자")
    checkEqual(ProjectOrchestrator.imageTag(projectName: "My Cool App"),
               "acd-project-my-cool-app", "orch: 이미지 태그 소문자·공백 치환")
    checkEqual(ProjectOrchestrator.serviceImageTag(projectName: "My App", serviceName: "Api Server"),
               "acd-project-my-app-api-server", "orch: 서비스 이미지 태그")
    checkEqual(ProjectOrchestrator.shouldRestart(policy: "always"), true, "orch: always 재시작")
    checkEqual(ProjectOrchestrator.shouldRestart(policy: "on-failure"), true, "orch: on-failure 재시작(exit code 미구분)")
    checkEqual(ProjectOrchestrator.shouldRestart(policy: "no"), false, "orch: no 재시작 안 함")

    // ─── env 수집 파싱 ───
    checkEqual(ProjectOrchestrator.dotenvEnvArgs("# comment\n\nA=1\nBAD_LINE\nB=2=3\n"),
               ["-e", "A=1", "-e", "B=2=3"], "orch: dotenv 파싱 (원문 유지)")
    checkEqual(ProjectOrchestrator.commandOutputEnvArgs(" K=V \n=novalue\n# c\nX=\n"),
               ["-e", "K=V", "-e", "X="], "orch: env_command 출력 파싱 (빈 key 제외)")

    // ─── 프로젝트(단일) run 인자 조립 ───
    let projForRun = try JSONDecoder().decode(ProjectsConfig.self, from: Data(#"""
    {"projects":[{"id":"abcdef1234567890","name":"myproj","workspace_path":"/ws","project_type":"dockerfile","ports":["8080:80"],"remote_debug":true,"volumes":[{"mount_type":"bind","source":"/s","target":"/t","readonly":true}],"working_dir":"/app","cpus":"2","memory":"1gb","network":"backend","startup_command":"npm start"}]}
    """#.utf8)).projects[0]
    let projArgs = ProjectRunner.projectRunArguments(
        project: projForRun, containerName: "acd-project-abcdef12", imageTag: "img:1",
        envArgs: ["-e", "A=1"])
    checkEqual(projArgs, [
        "run", "-d", "--name", "acd-project-abcdef12", "--label", "com.acd.project=myproj",
        "-v", "/s:/t:ro", "-w", "/app", "--cpus", "2", "--memory", "1gb", "--network", "backend",
        "-e", "A=1", "-p", "8080:80", "-p", "9229:9229", "img:1", "npm", "start",
    ], "orch: 프로젝트 run 인자 (dockerfile_up 동일 순서)")

    // ─── 프로세스 라인 스트리밍 (실제 sh 실행) ───
    let collected = LineCollector()
    let exitOK = try await CLIProcess.runStreaming(
        executable: "/bin/sh", arguments: ["-c", "echo one; echo two"],
        onLine: { collected.append($0) })
    checkEqual(exitOK, 0, "stream: 정상 종료 코드")
    checkEqual(collected.snapshot(), ["one", "two"], "stream: stdout 라인 순서")

    let collected2 = LineCollector()
    let exit3 = try await CLIProcess.runStreaming(
        executable: "/bin/sh", arguments: ["-c", "echo err 1>&2; exit 3"],
        onLine: { collected2.append($0) })
    checkEqual(exit3, 3, "stream: 비정상 종료 코드 전달")
    checkEqual(collected2.snapshot(), ["err"], "stream: stderr 라인 수신")

    checkEqual(try CLIProcess.runShell("printf 'K=V\\n'", in: "/tmp"), "K=V\n", "stream: runShell stdout")

    // ─── 프로젝트 상태 집계 (parse_container_status_from_list / multi_service) ───
    let runningContainers: [(id: String, state: String)] = [
        ("acd-project-abcdef12", "running"), ("other", "running"),
    ]
    let dockerStatus = ProjectStatusService.parseDockerfileStatus(
        containers: runningContainers, namePrefix: "acd-project-abcdef12")
    checkEqual(dockerStatus.status, "running", "status: 단일 프로젝트 running")
    checkEqual(dockerStatus.containerIds, ["acd-project-abcdef12"], "status: 접두 매칭 id")

    let stoppedOnly: [(id: String, state: String)] = [("acd-project-abcdef12-extra", "stopped")]
    checkEqual(ProjectStatusService.parseDockerfileStatus(
        containers: stoppedOnly, namePrefix: "acd-project-abcdef12").status,
        "stopped", "status: 접미 컨테이너만 있으면 stopped")
    checkEqual(ProjectStatusService.parseDockerfileStatus(
        containers: [], namePrefix: "acd-project-abcdef12").status,
        "not_created", "status: 컨테이너 없음 → not_created")

    let svcList = [Service(id: "s1", name: "api"), Service(id: "s2", name: "db")]
    let multi = ProjectStatusService.parseMultiServiceStatus(
        containers: [("api", "stopped"), ("db", "running")], services: svcList)
    checkEqual(multi.status, "running", "status: 멀티 — 하나라도 running이면 running")
    checkEqual(multi.serviceStatuses.map(\.status), ["stopped", "running"], "status: 서비스별 상태")
    checkEqual(multi.serviceStatuses[0].containerId, "api", "status: 서비스 containerId")
    let multiNone = ProjectStatusService.parseMultiServiceStatus(
        containers: [], services: svcList)
    checkEqual(multiNone.status, "not_created", "status: 멀티 — 전부 미생성")
    checkEqual(multiNone.serviceStatuses.map(\.status), ["not_created", "not_created"], "status: 서비스 미생성")

    // ─── 빠른 실행 run 인자 (run_container 포팅) ───
    checkEqual(Container.quickRunArguments(
        image: "nginx:1", name: "web", ports: "8080:80, 8443:443,", envVars: ["A=1", ""],
        cpus: "2", memory: "512mb"),
        ["run", "-d", "--name", "web", "--cpus", "2", "--memory", "512mb",
         "-p", "8080:80", "-p", "8443:443", "-e", "A=1", "nginx:1"],
        "quickrun: 인자 조립 (빈 항목 스킵)")
    checkEqual(Container.quickRunArguments(image: "alpine"),
               ["run", "-d", "alpine"], "quickrun: 최소 인자")
} catch {
    failures += 1
    print("FAIL 픽스처 디코딩 예외: \(error)")
}

// 옵션 --real-store: 이 머신의 실제 저장 파일 디코딩 스모크.
// 파일이 존재할 때만 읽고(부재 시 생성하는 load()의 부수효과 회피), 내용은 출력하지 않는다.
if CommandLine.arguments.contains("--real-store") {
    do {
        if FileManager.default.fileExists(atPath: ProjectStore.storeURL.path) {
            let projects = try ProjectStore.load()
            print("ok   real: projects.json 디코딩 (프로젝트 \(projects.count)개, 서비스 \(projects.map(\.services.count).reduce(0, +))개)")
        } else {
            print("skip real: projects.json 없음")
        }
        if FileManager.default.fileExists(atPath: EnvStore.storeURL.path) {
            let store = try EnvStore.load()
            print("ok   real: env-store.json 디코딩 (프로파일 \(store.profiles.count)개)")
        } else {
            print("skip real: env-store.json 없음")
        }
    } catch {
        failures += 1
        print("FAIL real: 실제 저장 파일 디코딩 실패: \(error)")
    }
}

// 옵션 --live: 실제 container CLI를 호출하는 스모크. 픽스처 파싱으로는 잡히지 않는
// "커맨드 인자가 실제로 맞는가", "스트림 취소가 자식 프로세스를 정리하는가"를 검증한다.
// 컨테이너가 없거나 서비스가 정지면 건너뛴다(실패로 치지 않음).
if CommandLine.arguments.contains("--live") {
    do {
        let all = try Container.list()
        if let first = all.first {
            // inspect: 실제 1.0.0 출력에 대해 커맨드+파싱이 동작하는지
            let detail = try Container.inspect(first.id)
            checkEqual(detail.id, first.id, "live: inspect id 일치")
            checkEqual(detail.image.isEmpty, false, "live: inspect image 존재")

            // 로그 스트림 — 지원되는 정리 경로 두 가지를 실측한다.
            let baseline = LiveProcesses.shared.count
            let streamer = ContainerLogStreamer()

            // (a) 앱이 쓰는 경로: 소비 태스크 취소 → onTermination → 프로세스 종료
            let liveLines = LineCollector()
            let consumer = Task {
                for await line in try await streamer.stream(id: first.id) {
                    liveLines.append(line)
                }
            }
            // 라인이 오거나 10초가 지날 때까지 대기 (CLI가 VM에 붙는 시간이 필요)
            var elapsed = 0
            while liveLines.snapshot().isEmpty, elapsed < 100 {
                try await Task.sleep(for: .milliseconds(100))
                elapsed += 1
            }
            checkEqual(LiveProcesses.shared.count, baseline + 1, "live: 스트림 자식 프로세스 추적")
            checkEqual(liveLines.snapshot().isEmpty, false, "live: 로그 라인 수신")
            consumer.cancel()
            _ = await consumer.result

            var waited = 0
            while LiveProcesses.shared.count > baseline, waited < 30 {
                try await Task.sleep(for: .milliseconds(100))
                waited += 1
            }
            checkEqual(LiveProcesses.shared.count, baseline, "live: 소비 취소 시 자식 프로세스 정리")

            // (b) 명시적 stop 경로 + 같은 id 재구독은 누적되지 않고 교체된다
            let held = try await streamer.stream(id: first.id)
            checkEqual(LiveProcesses.shared.count, baseline + 1, "live: 재구독 프로세스 추적")
            _ = try await streamer.stream(id: first.id)
            checkEqual(LiveProcesses.shared.count, baseline + 1, "live: 같은 id 재구독은 교체")
            await streamer.stop(id: first.id)
            checkEqual(LiveProcesses.shared.count, baseline, "live: 명시적 stop으로 정리")
            _ = held
        } else {
            print("skip live: 컨테이너 없음")
        }
    } catch {
        // 서비스 정지 등 환경 문제는 스킵, 그 외는 실패
        if case ContainerCLIError.pluginsUnavailable = error {
            print("skip live: 컨테이너 서비스 정지")
        } else {
            failures += 1
            print("FAIL live: \(error)")
        }
    }
}

do {
    // ─── ComposeIO (project.rs import_compose/export_compose 포팅) ───────────────

    /// 여러 서비스 + ports + volumes + environment(맵/리스트) + depends_on(리스트/맵) +
    /// deploy limits + 최상위 networks/volumes(external 포함)를 모두 가진 실전형 compose.
    let composeFixture = """
    services:
      web:
        image: nginx:1.27
        ports:
          - "8080:80"
          - 3000:3000
          - 9000
        volumes:
          - ./src:/app/src
          - data:/var/lib/data:ro
          - /etc/localtime:/etc/localtime:ro
        environment:
          PORT: 5432
          DEBUG: true
          RATIO: 1.5
          EMPTY:
          NAME: "web app"
        depends_on:
          - db
          - cache
        command: ["npm", "run", "dev"]
        working_dir: /app
        restart: no
        networks:
          - frontend
        deploy:
          resources:
            limits:
              cpus: "2"
              memory: 1g
      db:
        build:
          context: .
          dockerfile: Dockerfile.db
        environment:
          - POSTGRES_USER=admin
          - POSTGRES_PASSWORD=s3cr3t
          - NO_EQUALS
          - =empty-key
        depends_on:
          cache:
            condition: service_healthy
        cpus: 1.5
        mem_limit: 512m
        restart: unless-stopped
      cache:
        image: redis:7
        command: redis-server --appendonly yes
    networks:
      frontend:
      backend:
        driver: bridge
      external_net:
        external: true
    volumes:
      data:
        driver: local
      ext_vol:
        external: true
    """

    // do/catch 대신 Result — 최상위 do 블록 안의 중첩 함수에서는 컴파일러가
    // "catch 도달 불가"를 오탐한다(런타임에는 정상 동작). 경고 0을 유지하려고 우회.
    func composeErrorText(_ yaml: String) -> String {
        let result = Result {
            try ComposeIO.project(fromComposeYAML: yaml, name: "p", workspacePath: "/tmp")
        }
        switch result {
        case .success: return "<no error>"
        case .failure(let error): return "\(error)"
        }
    }

    let imported = try ComposeIO.project(
        fromComposeYAML: composeFixture, name: "shop", workspacePath: "/tmp/shop")

    // (1) 서비스는 문서 순서를 유지하고 첫 서비스가 기본 서비스가 된다
    checkEqual(imported.services.map(\.name), ["web", "db", "cache"], "compose: 서비스 문서 순서")
    checkEqual(imported.services.map(\.isDefault), [true, false, false], "compose: 첫 서비스가 default")
    checkEqual(imported.name, "shop", "compose: 프로젝트 이름")
    checkEqual(imported.workspacePath, "/tmp/shop", "compose: 워크스페이스 경로")

    let web = imported.services[0]
    // (2) image / build.dockerfile
    checkEqual(web.image, "nginx:1.27", "compose: image")
    checkEqual(web.dockerfile, nil, "compose: image 서비스는 dockerfile 없음")
    // (3) ports — 문자열만 취한다 (bare `- 9000`은 Rust as_str()이 None이라 버려짐)
    checkEqual(web.ports, ["8080:80", "3000:3000"], "compose: ports는 문자열만")
    // (4) volumes — bind/volume 판정 + :ro
    checkEqual(web.volumes?.count, 3, "compose: volumes 개수")
    checkEqual(web.volumes?[0].mountType, "bind", "compose: ./src는 bind")
    checkEqual(web.volumes?[0].source, "./src", "compose: volume source")
    checkEqual(web.volumes?[0].target, "/app/src", "compose: volume target")
    checkEqual(web.volumes?[0].readonly, false, "compose: volume readonly 기본값")
    checkEqual(web.volumes?[1].mountType, "volume", "compose: named volume은 volume")
    checkEqual(web.volumes?[1].readonly, true, "compose: :ro 반영")
    // (5) environment 맵 형태 — 문서 순서 유지, Number/Bool 문자열화, 빈 값은 ""
    checkEqual(web.envVars.map(\.key), ["PORT", "DEBUG", "RATIO", "EMPTY", "NAME"], "compose: env 맵 순서")
    checkEqual(web.envVars.map(\.value), ["5432", "true", "1.5", "", "web app"], "compose: env 맵 값")
    checkEqual(web.envVars.allSatisfy { $0.source == "manual" && !$0.secret && $0.profile == "default" },
               true, "compose: env 엔트리 기본 필드")
    // (6) depends_on 리스트 형태 · command 시퀀스 join · working_dir · networks 첫 항목
    checkEqual(web.dependsOn, ["db", "cache"], "compose: depends_on 리스트")
    checkEqual(web.startupCommand, "npm run dev", "compose: command 시퀀스는 공백 join")
    checkEqual(web.workingDir, "/app", "compose: working_dir")
    checkEqual(web.network, "frontend", "compose: networks 첫 항목")
    // (7) 인용 없는 `restart: no` — serde_yaml은 문자열 "no" (Yams YAML 1.1 Bool 트랩 방어)
    checkEqual(web.restart, "no", "compose: restart: no는 문자열")
    // (8) deploy.resources.limits
    checkEqual(web.cpus, "2", "compose: deploy limits cpus")
    checkEqual(web.memory, "1g", "compose: deploy limits memory")

    let db = imported.services[1]
    // (9) build.dockerfile / environment 리스트 형태 / depends_on 맵 형태
    checkEqual(db.image, nil, "compose: build 서비스는 image 없음")
    checkEqual(db.dockerfile, "Dockerfile.db", "compose: build.dockerfile")
    checkEqual(db.envVars.map(\.key), ["POSTGRES_USER", "POSTGRES_PASSWORD", ""],
               "compose: env 리스트 — '='없는 항목은 버리고 '=v'는 빈 키")
    checkEqual(db.envVars.map(\.value), ["admin", "s3cr3t", "empty-key"], "compose: env 리스트 값")
    checkEqual(db.dependsOn, ["cache"], "compose: depends_on 맵은 키만")
    // (10) cpus는 Number도 받고 memory(mem_limit)는 문자열만
    checkEqual(db.cpus, "1.5", "compose: cpus 숫자 폴백")
    checkEqual(db.memory, "512m", "compose: mem_limit 폴백")
    checkEqual(db.restart, "unless-stopped", "compose: restart")

    // (11) command 문자열 형태
    checkEqual(imported.services[2].startupCommand, "redis-server --appendonly yes",
               "compose: command 문자열")

    // (12) 최상위 networks/volumes — external: true는 제외
    checkEqual(imported.projectNetworks.map(\.name), ["frontend", "backend"],
               "compose: networks(external 제외)")
    checkEqual(imported.projectNetworks.map { $0.driver ?? "-" }, ["-", "bridge"],
               "compose: network driver")
    checkEqual(imported.namedVolumes.map(\.name), ["data"], "compose: volumes(external 제외)")
    checkEqual(imported.namedVolumes.first?.driver, "local", "compose: volume driver")

    // (13) parseVolume — Rust splitn(3, ':') 그대로 (빈 조각 유지, "ro"만 readonly)
    let v1 = ComposeIO.parseVolume("/host/path")
    checkEqual([v1.mountType, v1.source, v1.target], ["bind", "/host/path", "/host/path"],
               "parseVolume: 조각 1개는 source=target")
    let v2 = ComposeIO.parseVolume(":/data")
    checkEqual([v2.mountType, v2.source, v2.target], ["volume", "", "/data"],
               "parseVolume: 빈 source 유지")
    let v3 = ComposeIO.parseVolume("vol:/data:rw")
    checkEqual(v3.readonly, false, "parseVolume: rw는 readonly 아님")
    let v4 = ComposeIO.parseVolume("vol:/data:ro")
    checkEqual(v4.readonly, true, "parseVolume: ro는 readonly")
    let v5 = ComposeIO.parseVolume("a:b:c:d")
    checkEqual([v5.source, v5.target, String(v5.readonly)], ["a", "b", "false"],
               "parseVolume: maxSplits 2 — 3번째 조각에 나머지가 남는다")

    // (14) parseEnvironment — 리스트/맵/그 외
    checkEqual(ComposeIO.parseEnvironment(["K=v", "NOEQ", "=x", "P=a=b"]).map { "\($0.key)=\($0.value)" },
               ["K=v", "=x", "P=a=b"], "parseEnvironment: 리스트 형태")
    checkEqual(ComposeIO.parseEnvironment(["Z": 1, "A": true, "M": 2.0, "S": "s", "N": NSNull()])
                 .map { "\($0.key)=\($0.value)" },
               ["A=true", "M=2.0", "N=", "S=s", "Z=1"], "parseEnvironment: 맵 형태(키 정렬)")
    checkEqual(ComposeIO.parseEnvironment(nil).count, 0, "parseEnvironment: nil은 빈 배열")
    checkEqual(ComposeIO.parseEnvironment("not-a-map").count, 0, "parseEnvironment: 스칼라는 빈 배열")

    // (15) 에러 문구는 Rust 원본과 글자 그대로 동일
    checkEqual(composeErrorText("version: '3'"), "No 'services' key found in compose file",
               "compose: services 키 없음")
    checkEqual(composeErrorText(""), "No 'services' key found in compose file",
               "compose: 빈 문서")
    checkEqual(composeErrorText("services: [a, b]"), "No 'services' key found in compose file",
               "compose: services가 매핑이 아님")
    checkEqual(composeErrorText("services:\n  web: {\n").hasPrefix("Failed to parse YAML: "), true,
               "compose: YAML 파싱 실패 문구")

    // (16) 폴백 동작 — 문자열 아닌 서비스 키는 "unnamed", 스칼라 서비스는 빈 서비스(에러 아님)
    let odd = try ComposeIO.project(
        fromComposeYAML: "services:\n  123:\n    image: x\n  web: nginx\n",
        name: "odd", workspacePath: "/tmp")
    checkEqual(odd.services.map(\.name), ["unnamed", "web"], "compose: 문자열 아닌 키는 unnamed")
    checkEqual(odd.services[1].image, nil, "compose: 스칼라 서비스는 빈 서비스")
    let empty = try ComposeIO.project(
        fromComposeYAML: "services: {}\n", name: "e", workspacePath: "/tmp")
    checkEqual(empty.services.count, 0, "compose: 빈 services 맵")

    // (17) export — 키 순서와 인용 규칙이 serde_yaml 출력과 같다
    var one = try ComposeIO.project(
        fromComposeYAML: """
        services:
          app:
            image: nginx
            ports: ["8080:80"]
            volumes: ["./a:/b", "vol:/c:ro"]
            environment:
              K: v
              NUM: "5432"
              BLANK: ""
            networks: [net]
            restart: always
            depends_on: [dbsvc]
            deploy:
              resources:
                limits:
                  cpus: "2"
                  memory: 1g
        """, name: "one", workspacePath: "/tmp")
    let exported = try ComposeIO.composeYAML(from: one)
    checkEqual(exported, """
    services:
      app:
        image: nginx
        ports:
        - 8080:80
        volumes:
        - ./a:/b
        - vol:/c:ro
        environment:
          K: v
          NUM: '5432'
          BLANK: ''
        networks:
        - net
        restart: always
        depends_on:
        - dbsvc
        deploy:
          resources:
            limits:
              cpus: '2'
              memory: 1g
    networks:
      net: null
    volumes:
      vol: null

    """, "export: 키 순서 · 인용 · 최상위 networks/volumes 수집")

    // (18) export 생략 규칙 — restart "no"/"" 와 공백 working_dir는 쓰지 않는다
    one.services[0].restart = "no"
    one.services[0].workingDir = "   "
    one.services[0].envVars = []
    one.services[0].cpus = ""
    one.services[0].memory = nil
    let trimmed = try ComposeIO.composeYAML(from: one)
    checkEqual(trimmed.contains("restart:"), false, "export: restart: no는 생략")
    checkEqual(trimmed.contains("working_dir:"), false, "export: 공백 working_dir 생략")
    checkEqual(trimmed.contains("environment:"), false, "export: 빈 env 생략")
    checkEqual(trimmed.contains("deploy:"), false, "export: 빈 cpus/memory는 deploy 생략")

    // (19) 서비스가 없는 프로젝트는 프로젝트 레벨 필드로 서비스 하나를 만든다
    var single = try ComposeIO.project(
        fromComposeYAML: "services: {}\n", name: "single-app", workspacePath: "/tmp")
    single.image = "alpine:3"
    single.ports = ["1234:1234"]
    single.volumes = [ComposeIO.parseVolume("/host:/ctr")]
    single.envVars = [EnvVarEntry(key: "A", value: "1", source: "manual")]
    let singleYAML = try ComposeIO.composeYAML(from: single)
    checkEqual(singleYAML, """
    services:
      single-app:
        image: alpine:3
        ports:
        - 1234:1234
        volumes:
        - /host:/ctr
        environment:
          A: '1'

    """, "export: 단일 모드 프로젝트는 프로젝트 이름의 서비스 하나")

    // (20) 왕복 — export한 텍스트를 다시 import하면 export가 쓰는 필드가 모두 살아남는다
    let round = try ComposeIO.project(
        fromComposeYAML: try ComposeIO.composeYAML(from: imported),
        name: "shop", workspacePath: "/tmp/shop")
    checkEqual(round.services.map(\.name), imported.services.map(\.name), "왕복: 서비스 이름·순서")
    checkEqual(round.services.map(\.image), imported.services.map(\.image), "왕복: image")
    checkEqual(round.services.map(\.dockerfile), imported.services.map(\.dockerfile), "왕복: dockerfile")
    checkEqual(round.services.map(\.ports), imported.services.map(\.ports), "왕복: ports")
    checkEqual(round.services.map { $0.volumes ?? [] }, imported.services.map { $0.volumes ?? [] },
               "왕복: volumes(mountType·readonly 포함)")
    checkEqual(round.services.map(\.envVars), imported.services.map(\.envVars),
               "왕복: env(순서·빈 값·숫자꼴 값)")
    checkEqual(round.services.map(\.dependsOn), imported.services.map(\.dependsOn), "왕복: depends_on")
    checkEqual(round.services.map(\.startupCommand), imported.services.map(\.startupCommand),
               "왕복: command")
    checkEqual(round.services.map(\.workingDir), imported.services.map(\.workingDir), "왕복: working_dir")
    checkEqual(round.services.map(\.network), imported.services.map(\.network), "왕복: networks")
    checkEqual(round.services.map(\.cpus), imported.services.map(\.cpus), "왕복: cpus")
    checkEqual(round.services.map(\.memory), imported.services.map(\.memory), "왕복: memory")
    checkEqual(round.projectNetworks, imported.projectNetworks, "왕복: 최상위 networks")
    checkEqual(round.namedVolumes, imported.namedVolumes, "왕복: 최상위 volumes")
    // restart "no"만 의도적으로 사라진다 (export가 "no"를 생략 — Rust와 동일)
    checkEqual(round.services.map { $0.restart ?? "-" }, ["-", "unless-stopped", "-"],
               "왕복: restart no는 export에서 생략된다")

    // (21) 한글/공백/특수문자 env 값 왕복
    var uni = single
    uni.envVars = [
        EnvVarEntry(key: "MSG", value: "한글 값 · with: colon", source: "manual"),
        EnvVarEntry(key: "MULTI", value: "line1\nline2", source: "manual"),
    ]
    let uniRound = try ComposeIO.project(
        fromComposeYAML: try ComposeIO.composeYAML(from: uni), name: "u", workspacePath: "/tmp")
    checkEqual(uniRound.services.first?.envVars.map(\.value),
               ["한글 값 · with: colon", "line1\nline2"], "왕복: 한글·콜론·개행 env 값")

    // (22) build.args — 맵/리스트 두 형태, 빈 키 스킵, 중복은 나중 값
    let argsMapYAML = """
    services:
      web:
        build:
          context: .
          dockerfile: Dockerfile
          args:
            NODE_VERSION: "20"
            API_URL: https://x.example.com
            EMPTY:
    """
    let mapArgs = try ComposeIO.project(
        fromComposeYAML: argsMapYAML, name: "a", workspacePath: "/tmp").services[0].buildArgs
    checkEqual(mapArgs.map(\.key), ["NODE_VERSION", "API_URL", "EMPTY"], "build.args: 맵 형태 키")
    checkEqual(mapArgs.map(\.value), ["20", "https://x.example.com", ""], "build.args: 맵 형태 값")
    checkEqual(mapArgs.allSatisfy { !$0.secret }, true, "build.args: 가져온 값은 secret이 아니다")

    let argsListYAML = """
    services:
      web:
        build:
          dockerfile: Dockerfile
          args:
            - NODE_VERSION=20
            - FOO=a=b=c
            - BARE_KEY
            - "=novalue"
            - "  "
            - NODE_VERSION=21
    """
    let listArgs = try ComposeIO.project(
        fromComposeYAML: argsListYAML, name: "a", workspacePath: "/tmp").services[0].buildArgs
    checkEqual(listArgs.map(\.key), ["NODE_VERSION", "FOO", "BARE_KEY"], "build.args: 리스트 형태 키")
    checkEqual(listArgs.map(\.value), ["21", "a=b=c", ""],
               "build.args: 첫 = 에서 분리 + 중복은 나중 값")

    // args가 없거나 build가 스칼라면 빈 배열
    checkEqual(
        try ComposeIO.project(
            fromComposeYAML: "services:\n  web:\n    build: ./sub\n",
            name: "a", workspacePath: "/tmp").services[0].buildArgs.isEmpty,
        true, "build.args: 스칼라 build는 빈 배열")

    // (23) export — 평문 args만 나가고, 시크릿은 상단 주석으로만 알린다
    var argProject = ProjectCRUD.newProject(name: "argp", workspacePath: "/tmp/argp")
    argProject.services = [
        Service(id: "s1", name: "web", isDefault: true, dockerfile: "Dockerfile",
                buildArgs: [
                    BuildArg(key: "NODE_VERSION", value: "20"),
                    BuildArg(key: "NPM_TOKEN", value: "enc:v1:CT", secret: true),
                    BuildArg(key: "GH_PAT", value: "enc:v1:CT2", secret: true),
                ]),
    ]
    let argYAML = try ComposeIO.composeYAML(from: argProject)
    checkEqual(argYAML.contains("NODE_VERSION: '20'"), true, "export: 평문 build arg 포함")
    checkEqual(argYAML.contains("enc:v1:"), false, "export: 시크릿 값은 나가지 않는다")
    checkEqual(argYAML.hasPrefix("# note: the following secret build args were redacted"), true,
               "export: 시크릿 리댁션 주석이 파일 맨 앞")
    checkEqual(argYAML.contains("#   service 'web': NPM_TOKEN, GH_PAT"), true,
               "export: 리댁션 주석에 서비스·키 나열")
    // 주석이 붙어도 다시 읽힌다 (평문 arg만 살아 돌아온다)
    let argRound = try ComposeIO.project(
        fromComposeYAML: argYAML, name: "argp", workspacePath: "/tmp/argp")
    checkEqual(argRound.services[0].buildArgs.map(\.key), ["NODE_VERSION"],
               "export: 왕복 후 평문 arg만 남는다")
    // 시크릿이 없으면 주석도 없다
    checkEqual(ComposeIO.redactionNote(for: [Service(id: "s", name: "n")]), "",
               "export: 뺄 시크릿이 없으면 주석 없음")

    // (24) 파일 래퍼 — exportFile → importFile 왕복, 없는 경로는 read 에러
    let tmpCompose = FileManager.default.temporaryDirectory
        .appendingPathComponent("acd-compose-check.yml").path
    try ComposeIO.exportFile(project: imported, path: tmpCompose)
    let fromDisk = try ComposeIO.importFile(path: tmpCompose, name: "shop", workspacePath: "/tmp/shop")
    checkEqual(fromDisk.services.map(\.name), ["web", "db", "cache"], "파일: exportFile → importFile 왕복")
    try? FileManager.default.removeItem(atPath: tmpCompose)
    do {
        _ = try ComposeIO.importFile(path: "/nonexistent/compose.yml", name: "x", workspacePath: "/tmp")
        checkEqual("<no error>", "Failed to read file: ...", "파일: 없는 경로는 read 에러")
    } catch {
        checkEqual("\(error)".hasPrefix("Failed to read file: "), true, "파일: 없는 경로는 read 에러")
    }

} catch {
    failures += 1
    print("FAIL compose 블록 예외: \(error)")
}

// ─── 서비스 시크릿 정리 (마스크 복원 + 평문 암호화 — 저장 직전 마지막 방어선) ───
do {
    let svcKey = SymmetricKey(data: Data(0..<32))
    func sv(_ key: String, _ value: String, secret: Bool = true, profile: String = "default")
        -> EnvVarEntry {
        EnvVarEntry(key: key, value: value, source: "manual", secret: secret, profile: profile)
    }
    let stored = [
        sv("SECRET", "enc:v1:REAL"),
        sv(" PADDED ", "enc:v1:PAD"),
        sv("NOTSECRET", "plain", secret: false),
        sv("DUAL", "enc:v1:DEF"),
        sv("DUAL", "enc:v1:PROD", profile: "prod"),
    ]
    func restore(_ vars: [EnvVarEntry], stored: [EnvVarEntry] = stored) -> Result<Service, Error> {
        var svc = Service(id: "s1", name: "api")
        svc.envVars = vars
        var onDisk = Service(id: "s1", name: "api")
        onDisk.envVars = stored
        return Result { try ProjectCRUD.reconcileServiceSecrets(svc, stored: onDisk, key: svcKey) }
    }
    func values(_ result: Result<Service, Error>) -> [String] {
        (try? result.get())?.envVars.map(\.value) ?? ["<throw>"]
    }
    func errorText(_ result: Result<Service, Error>) -> String {
        switch result {
        case .success: return "<no error>"
        case .failure(let error): return "\(error)"
        }
    }

    // (1) 마스크가 없으면 stored를 참조하지 않고 그대로 통과
    checkEqual(values(restore([sv("A", "1", secret: false)], stored: [])), ["1"],
               "secret: 마스크 없으면 그대로 통과")
    // (2) 마스크 → 디스크 암호문 복원
    checkEqual(values(restore([sv("SECRET", secretMask)])), ["enc:v1:REAL"],
               "secret: 마스크는 기존 암호문으로 복원")
    // (3) 짝이 없으면 저장 거부(throw) — 마스크가 저장되는 일은 없다
    let renamed = restore([sv("RENAMED", secretMask)])
    checkEqual(values(renamed), ["<throw>"], "secret: 짝 없는 마스크는 저장 거부")
    checkEqual(errorText(renamed), "Re-enter the value for secret \u{201C}RENAMED\u{201D} before saving.",
               "secret: 재입력 안내 문구")
    // (4) 프로파일까지 일치해야 복원 — 다르면 거부
    checkEqual(values(restore([sv("SECRET", secretMask, profile: "prod")])), ["<throw>"],
               "secret: 프로파일 불일치는 거부")
    // (5) 디스크 쪽이 secret=false면 복원 대상이 아니다 → 거부
    checkEqual(values(restore([sv("NOTSECRET", secretMask)])), ["<throw>"],
               "secret: 디스크가 비밀 아니면 거부")
    // (6) 디스크 key에 공백이 있어도 trim 비교로 복원
    checkEqual(values(restore([sv("PADDED", secretMask)])), ["enc:v1:PAD"],
               "secret: 공백 있는 디스크 key도 복원")
    // (7) 새로 입력한 평문 시크릿은 암호화되어 저장된다 (평문이 디스크에 남지 않는다)
    let freshSecret = restore([sv("SECRET", "newpw")])
    checkEqual(values(freshSecret).first.map(EnvCrypto.isEncrypted) ?? false, true,
               "secret: 새 평문 값은 암호화")
    checkEqual((try? EnvCrypto.decrypt(values(freshSecret)[0], key: svcKey)) ?? "<throw>", "newpw",
               "secret: 암호화된 새 값이 복호화됨")
    // (7-1) 이미 암호문이면 이중 암호화하지 않는다
    let already = try EnvCrypto.encrypt("kept", key: svcKey)
    checkEqual(values(restore([sv("SECRET", already)])), [already], "secret: 이중 암호화 방지")
    // (7-2) secret=false 항목은 암호화 대상이 아니다
    checkEqual(values(restore([sv("PLAIN", "visible", secret: false)], stored: [])), ["visible"],
               "secret: 비밀 아닌 값은 평문 유지")
    // (8) secret=false인데 값이 우연히 마스크 문자열이면 손대지 않는다
    checkEqual(values(restore([sv("LOOKSMASKED", secretMask, secret: false), sv("SECRET", secretMask)])),
               [secretMask, "enc:v1:REAL"], "secret: 비밀 아닌 항목은 마스크 문자열도 그대로")
    // (9) 같은 key라도 프로파일별로 독립 복원
    checkEqual(values(restore([sv("DUAL", secretMask), sv("DUAL", secretMask, profile: "prod")])),
               ["enc:v1:DEF", "enc:v1:PROD"], "secret: 프로파일별 독립 복원")

    // ─ build args도 같은 규칙 (profile 없이 key로만 매칭) ─
    func ba(_ key: String, _ value: String, secret: Bool = true) -> BuildArg {
        BuildArg(key: key, value: value, secret: secret)
    }
    func reconcileArgs(_ args: [BuildArg], stored: [BuildArg] = [ba("TOKEN", "enc:v1:OLD")])
        -> Result<Service, Error> {
        var svc = Service(id: "s1", name: "api")
        svc.buildArgs = args
        var onDisk = Service(id: "s1", name: "api")
        onDisk.buildArgs = stored
        return Result { try ProjectCRUD.reconcileServiceSecrets(svc, stored: onDisk, key: svcKey) }
    }
    func argValues(_ result: Result<Service, Error>) -> [String] {
        (try? result.get())?.buildArgs.map(\.value) ?? ["<throw>"]
    }
    checkEqual(argValues(reconcileArgs([ba("TOKEN", secretMask)])), ["enc:v1:OLD"],
               "buildArg: 마스크는 기존 암호문으로 복원")
    checkEqual(argValues(reconcileArgs([ba("RENAMED", secretMask)])), ["<throw>"],
               "buildArg: 짝 없는 마스크는 저장 거부")
    let freshArg = reconcileArgs([ba("TOKEN", "ghp_plain")])
    checkEqual(argValues(freshArg).first.map(EnvCrypto.isEncrypted) ?? false, true,
               "buildArg: 새 평문 값은 암호화")
    checkEqual((try? EnvCrypto.decrypt(argValues(freshArg)[0], key: svcKey)) ?? "<throw>", "ghp_plain",
               "buildArg: 암호화된 새 값이 복호화됨")
    checkEqual(argValues(reconcileArgs([ba("NODE_VERSION", "20", secret: false)])), ["20"],
               "buildArg: 비밀 아닌 값은 평문 유지")

    // ─ ARG 이름 규칙 (UI가 저장을 막는 기준) ─
    checkEqual(["NPM_TOKEN", "_x", "A1", "a"].allSatisfy(BuildArg.isValidKey), true,
               "buildArg: 유효한 ARG 이름")
    checkEqual(["", "1ABC", "A-B", "A B", "A.B", "키", "A$"].contains(where: BuildArg.isValidKey), false,
               "buildArg: 잘못된 ARG 이름 거부")
} catch {
    failures += 1
    print("FAIL 서비스 시크릿 블록 예외: \(error)")
}

if failures > 0 {
    print("\(failures)개 체크 실패")
    exit(1)
}
print("모든 체크 통과")
