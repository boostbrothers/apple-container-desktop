import ContainerKit
import Foundation

// CLT-only 환경에는 XCTest가 없어 `swift run ContainerKitChecks`로 검증한다.
// 픽스처는 src-tauri/src/cli/types.rs 테스트의 실제 1.0.0 출력을 그대로 가져왔다
// (pre-1.0 LIST_LEGACY 픽스처는 1.0.0 최소 버전 정책에 따라 미포팅).

var failures = 0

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
} catch {
    failures += 1
    print("FAIL 픽스처 디코딩 예외: \(error)")
}

if failures > 0 {
    print("\(failures)개 체크 실패")
    exit(1)
}
print("모든 체크 통과")
