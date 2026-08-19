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
} catch {
    failures += 1
    print("FAIL 픽스처 디코딩 예외: \(error)")
}

if failures > 0 {
    print("\(failures)개 체크 실패")
    exit(1)
}
print("모든 체크 통과")
