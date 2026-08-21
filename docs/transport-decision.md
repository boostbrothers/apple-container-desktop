# 전송 계층 결정: CLI 서브프로세스 유지 (SDK/XPC 미채택)

**결정일**: 2026-08-21 · **대상 버전**: Apple Container 1.0.0 · **상태**: 유지(keep), 아래 전환 신호가 켜지면 재검토

이 앱은 `container` 바이너리를 서브프로세스로 띄워 `--format json`을 파싱한다.
Apple이 공개한 Swift SDK(XPC 직결)로 바꾸지 **않는다**. 이 문서는 그 근거와, 결정을
뒤집어야 하는 조건을 남긴다. **임의로 전환하지 말 것** — 신호가 켜졌는지 먼저 확인한다.

## Apple이 제공하는 것 (조사 결과)

SwiftPM 패키지 두 개가 공개 라이브러리 product를 노출한다.

| 패키지 | 쓸 만한 product | 성격 |
|---|---|---|
| `apple/container` | `ContainerAPIClient`(1.0.0 태그 기준, main에서도 동일) 외 22개 | CLI가 `container-apiserver`와 통신할 때 쓰는 클라이언트. XPC |
| `apple/containerization` | `Containerization` · `ContainerizationOCI` · `ContainerizationEXT4` · `ContainerizationArchive` … | 경량 VM·OCI 하위 프레임워크. `container`가 `exact`로 물고 있다 |

XPC 표면의 실제 형태 (`Sources/ContainerXPC`, `Sources/Services/ContainerAPIService/Client`):

- mach 서비스 이름 `com.apple.container.apiserver`
- `XPCRoute` / `XPCKeys`가 raw value 문자열 enum (`containerList`, `containers`, …)
- 페이로드는 xpc 딕셔너리 안의 `Data`(JSON). 에러는 `ContainerXPCError { code, message }`
- `.ping` 라우트가 `apiServerVersion` · `apiServerCommit` · `apiServerBuild`를 반환 →
  **버전 감지는 가능하다. 협상은 불가능하다** (요청에 프로토콜 버전 필드가 없다)
- 인증은 **EUID 일치 검사뿐**이다 (`XPCServer.swift`, `xpc_dictionary_get_audit_token` →
  `audit_token_to_euid`). 코드 서명·팀 ID·entitlement 검사 없음 — 1.0.0 사실이며 상류가
  나중에 강화할 수 있다

## 우리 환경에서 되는가 — 실측함

스크래치패드에 `apple/container` 1.0.0을 물린 프로브 패키지를 만들어 확인했다.

- **CLT-only 빌드 가능.** full Xcode 없이 통과 — 2983 유닛 / **162초** (현행 clean build 3.6초)
- **ad-hoc 서명 바이너리에서 XPC ping 성공.** `codesign` flags=0x2(adhoc)로 `apiServerVersion`
  수신 → 서명은 블로커가 아니다
- **페이로드 JSON ≠ CLI `--format json`.** `ContainerCommands/Container/ContainerList.swift`가
  `client.list()` 결과를 `ManagedContainer(...)`로 투영한 뒤 인코딩한다 → 기존
  `ContainerList`/`ImageList` 디코더는 **재사용 불가**, 모델 타입 신규 필요
- `swift-tools-version: 6.2` 필수 (현재 이 저장소는 6.0)

## 다른 앱들은 어떻게 하는가

| 앱 | ★ | 방식 |
|---|---|---|
| andrew-waters/orchard | 1309 | **XPC 우선**(`ContainerAPIClient`, container 1.2.2) + CLI 5곳. macOS 26 전용 · Developer ID 서명+공증 |
| Mcrich23/Container-Compose | 890 | SDK. CLI 도구 |
| socktainer/socktainer | 525 | SDK(exact pin). Docker REST 데몬 — attach/stream 시맨틱상 **구조적으로 강제** |
| nico81/iContainer | 219 | CLI 서브프로세스 (+ containerization을 주변부에만) |
| 0Itsuki0/AppleContainerDesktop | 181 | SDK/XPC (`ClientContainer` + `XPCClient`) |
| lcandy2/container-ui (Crane) | 179 | CLI |
| KeepCoolCH/AppleContainerGUI · AndyBold/container-manager | 23 · 14 | CLI |

GUI만 보면 XPC 2 : CLI 4. 상위 두 GUI가 XPC로 갔다.

## XPC로 해도 CLI로 남는 것 (orchard가 문서화)

orchard README가 XPC로 불가능한 작업 5가지를 명시한다. 우리 기능과 겹쳐보면 **전환해도
System 섹션과 시스템 제어·빌드는 CLI로 남는다.**

| XPC 불가 | 이유 | 우리 쪽 |
|---|---|---|
| system start/stop/restart | 데몬이 launchd 등록물 — 정지 상태엔 XPC 대상이 없다 | `ContainerSystem`, DaemonStatusPill, TrayMenu, 온보딩 |
| builder 라이프사이클 | API 표면 없음 (CLI가 클라이언트 측 오케스트레이션) | build 경로 |
| system properties | 로컬 defaults store지 API가 아니다 | Resource Settings |
| DNS 도메인 create/delete | root 필요 → admin 권한으로 CLI | DomainsView |
| kernel 선택 | 프로비저닝 포함, 단일 API 호출로 노출 안 됨 | 미대응 |

전환 이득은 **Objects 섹션(컨테이너·이미지·볼륨·네트워크 목록/inspect/stats) + 로그 스트리밍**으로 한정된다.

## 유지 근거

1. **전환 이득이 이 앱의 차별점과 무관하다.** 값은 프로젝트/compose 오케스트레이션,
   환경변수 프로파일·Infisical·`enc:v1:` 암호화에 있다. 전송을 바꿔도 사용자가 체감하는
   기능은 0개 늘지 않는다. orchard가 XPC 위에서 얻은 것(k8s, 모델 서버)은 전송 덕이 아니라
   그 위에 새로 지은 기능 덕이다.
2. **릴리스 빌드 비용이 45배.** 3.6초 → 162초. 증분 빌드 영향은 작지만 **CI는 매 릴리스
   clean build**고 새 기여자는 첫 빌드에서 전액 지불한다. "Yams 1개 + CLT-only"라는 가벼움
   위에 검증 구조(`swift test` 없이 `ContainerKitChecks`)가 서 있다.
3. **세 축이 orchard와 다르다.** orchard는 container 1.2.2+ 요구 · macOS 26 전용 ·
   Developer ID. 우리는 container 1.0.0 최소 지원 · macOS 15 · ad-hoc. 상류 버전을 추적하는
   되풀이 비용을 감당할 근거가 더 약하다.

## 전환 신호 (하나라도 켜지면 재검토)

1. **로그 스트리밍의 고아 프로세스·취소 계약이 실제 버그로 반복될 때**
   → `containerLogs` 라우트만 fd 전달로 바꾸는 것이 최소 실행 단위.
   `XPCKeys.logs` + `XPCMessage.fileHandles(key:)`가 fd를 넘겨주므로
   `LiveProcesses`·`lineStream` 우회가 통째로 사라진다
2. **`--format json` 스키마가 1.x에서 또 깨질 때** — 0.x→1.0에서 이미 한 번 당했다
   (CLAUDE.md의 1.0.0 주의사항). 두 번째면 파서 유지비가 SDK 비용을 넘는다
3. **3초 폴링의 프로세스 스폰이 성능·배터리 민원이 될 때**
4. **배포 타깃을 macOS 26으로 올리기로 결정할 때** — tools 6.2가 같이 오므로 전환 비용의
   절반이 이미 지불된 상태가 된다

## 전환할 때의 설계 (신호가 켜진 뒤에만)

전면 교체가 아니라 **폴백 있는 하이브리드**다. XPC 단독은 스큐를 감당할 수 없지만,
CLI가 폴백으로 남으면 스큐의 대가가 "앱이 안 됨"에서 "느린 경로로 돌아감"으로 내려간다.

```
앱 시작 → ping (실패 시 즉시 CLI)
            ├─ apiServerVersion ∈ 검증된 범위 ──▶ XPC (읽기 라우트만)
            └─ 그 외 / 디코딩 실패 / unauthorized ──▶ CLI
변경(run/create/delete/build/registry login)은 처음부터 끝까지 CLI
```

무엇이 감지되는가:

| 상류 변경 | 결과 | 감지 |
|---|---|---|
| 필드 추가 | `JSONDecoder`가 모르는 키 무시 | 불필요 (하위 호환) |
| 라우트 rename/삭제 | `ContainerXPCError` | 가능 → 폴백 |
| 필드 rename/삭제/타입 변경 | 디코딩 throw | 가능 → 폴백 |
| **의미 변경**(같은 이름, 다른 뜻) | 조용히 틀린 값 | **불가** |

마지막 줄은 타입으로 막을 수 없다. 대응은 하나뿐 — **`ContainerKitChecks`에 차분 체크**:
같은 머신에서 XPC와 CLI를 둘 다 호출해 결과를 비교한다 (`make check-live`에 자리가 있다).

경계 설계는 orchard의 `ContainerBackend.swift` 패턴을 따른다 — 백엔드 경계가 클라이언트
모델 타입을 호출자에게 흘리지 않도록 **앱 소유 타입**으로 자른다.

**이 절연 계층을 미리 깔지 말 것.** 뷰는 이미 도메인 함수 뒤에 있고(`ContainerCLI` 직접
참조 1곳), `ContainerKitChecks` 픽스처가 스키마를 고정한다. 신호가 켜지기 전에 짓는 것은
payoff 0의 투기다.
