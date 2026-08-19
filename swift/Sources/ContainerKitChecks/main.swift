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
} catch {
    failures += 1
    print("FAIL 픽스처 디코딩 예외: \(error)")
}

if failures > 0 {
    print("\(failures)개 체크 실패")
    exit(1)
}
print("모든 체크 통과")
