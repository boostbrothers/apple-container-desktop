> **역사 기록** — 이 문서는 Tauri(Rust+React) 구현을 Swift로 이관하기 위해
> 작성한 전수 인벤토리다. 참조하는 `src-tauri/`·`src/` 경로는 컷오버(`20a39fc`)에서
> 제거됐으므로 원본은 git 히스토리에서만 볼 수 있다. 이관 결과는 `MIGRATION.md` 참고.

# CLI 레이어 인벤토리 (src-tauri/src/cli/)

모듈 구성: `mod.rs`(src-tauri/src/cli/mod.rs:1-3)는 `executor`, `types`, `properties` 3개 모듈만 선언. 총 1,285줄.

## 1. CLI 실행기 (executor.rs, 119줄)

### 1.1 바이너리 해석

| 항목 | 내용 | 위치 |
|---|---|---|
| 해석 순서 | `/opt/homebrew/bin/container` → `/usr/local/bin/container` → `/usr/bin/container` 순으로 파일 존재 검사, 전부 없으면 bare name `"container"` (PATH 의존) | executor.rs:27-29, 107-119 |
| 캐싱 | `LazyLock<String>` — **프로세스당 1회만 해석**. 앱 실행 중 CLI를 설치해도 재해석 안 됨 (Swift 포팅 시 `lazy static` 동일 동작 여부 결정 필요) | executor.rs:27 |
| 접근 API | `container_cmd() -> &'static str` | executor.rs:32-34 |
| `find_binary(name)` | 공개 함수 — 다른 바이너리(예: infisical) 탐색에도 재사용 가능 형태 | executor.rs:107-119 |

### 1.2 환경변수

| 항목 | 내용 | 위치 |
|---|---|---|
| `EXTENDED_PATH` | `.app` 번들의 최소 PATH(`/usr/bin:/bin:...`)에 `/opt/homebrew/bin`, `/opt/homebrew/sbin`, `/usr/local/bin`, `/usr/local/sbin`을 앞에 붙이고 기존 PATH를 중복 제거하여 이어붙임. `LazyLock` 1회 계산 | executor.rs:8-23 |
| 적용 | 모든 `CliExecutor::run*` 호출에 `.env("PATH", &*EXTENDED_PATH)` | executor.rs:42 |
| 기타 env | PATH 외 환경변수 주입 없음 |

### 1.3 실행/출력 처리 API

| 메서드 | 동작 | 위치 |
|---|---|---|
| `run(program, args) -> Result<String, String>` | `tokio::process::Command::output()`으로 종료까지 대기. exit 0 → stdout을 **strict UTF-8** 파싱(실패 시 `"Invalid UTF-8 output: {e}"` 에러). exit ≠ 0 → stderr를 **lossy UTF-8** + trim하여 `"{program} failed: {stderr}"` 에러 | executor.rs:39-54 |
| `run_json_lines<T>` | stdout을 줄 단위 JSON(JSON Lines)으로 파싱, 빈 줄 스킵. 파싱 실패 시 `"JSON parse error: {e} for line: {line}"` | executor.rs:56-72 |
| `run_json_array<T>` | trim 후 빈 출력 → 빈 Vec. `[`로 시작 → JSON 배열 파싱, 아니면 JSON Lines 폴백. 1.0.0 list 계열이 배열을 내므로 실질 주 경로 | executor.rs:76-102 |

### 1.4 타임아웃 — **없음**

`tokio::time::timeout` 사용처가 cli/·commands/ 어디에도 없다(전수 grep 확인). `container` 프로세스가 행에 걸리면 해당 Tauri 커맨드는 무기한 블록. Swift 포팅 시 타임아웃 정책은 새로 설계해야 함.

### 1.5 에러 분류/전파 관례 — 분류 체계 **없음**

- 에러 타입은 전부 평문 `Err(String)`. 커스텀 enum·에러 코드·분류 없음. Tauri IPC를 통해 문자열 그대로 프론트엔드로 전파.
- **"Plugins are unavailable..." 특별 처리 없음**: 해당 문자열은 코드베이스 어디에도 등장하지 않음(전수 grep 확인). 플러그인 미가용 에러도 `"container failed: Error: Plugins are unavailable..."` 형태의 일반 문자열로 프론트에 그대로 노출된다.
- 서비스 정지 상태를 견뎌야 하는 호출부가 **각자 개별적으로** 에러를 삼키는 관례:

| 호출부 | 처리 | 위치 |
|---|---|---|
| `properties::list` | `unwrap_or_default()` → 빈 맵 | properties.rs:25-30 |
| DNS 도메인 목록 | `unwrap_or_default()` → 빈 출력 | commands/proxy.rs:13-15 |
| `system_status` | `Err(_)` → `SystemStatus::stopped()` (non-zero exit = 서비스 정지로 해석) | commands/system.rs:35-41 |
| `system_restart`의 stop 단계 | `.ok()`로 무시 | commands/system.rs:58 |
| `container_version` | `Err` → 빈 문자열 | commands/system.rs:16-19 |

- Swift 포팅 시 복사할 분류 로직 자체가 없으므로, 에러 도메인(서비스 정지 / 플러그인 미가용 / 파싱 실패 / 실행 실패)을 새로 설계할지 결정해야 한다.
- **범위 주의**: 로그 스트리밍(commands/container.rs:117-124)과 이미지 pull(commands/image.rs:16-22)은 `CliExecutor`를 우회해 직접 `Command::new(container_cmd()).spawn()`을 쓰되 `EXTENDED_PATH`는 재사용한다. executor는 "종료까지 대기하는 단발 호출" 전용.

## 2. 파싱 타입 (types.rs, 1,062줄)

### 2.1 CLI JSON 파싱 타입 (Deserialize) — 커맨드별

#### `container list -a --format json` → `ContainerListEntry` (types.rs:8-121) → `Container` (types.rs:123-226)

| 필드 (JSON) | Rust 필드 | 비고 |
|---|---|---|
| `status` | `ContainerStatusField` (untagged enum) | **1.0.0: 객체** `{state, startedDate, networks[]}` / **pre-1.0: 문자열**. 둘 다 수용 (types.rs:20-25) |
| `status.startedDate` | `started_date: Option<String>` | 1.0.0은 **이미 ISO-8601 문자열**. pre-1.0의 CFAbsoluteTime 숫자(`LIST_LEGACY`의 `0.0`)는 **변환 없이 버림** — legacy 경로에서 `None` 반환 (types.rs:42-47). 앱에 CFAbsoluteTime→ISO 변환 코드는 존재하지 않으므로 Swift는 ISO8601 파싱만 필요 |
| `configuration.id` | `id: String` | id=name으로 겸용 (types.rs:160-161) |
| `configuration.image.reference` | `image` | |
| `configuration.publishedPorts[]` | `published_ports: Vec<ContainerListPort>` | `containerPort: u16`, `hostPort: u16`, **`proto`(1.0.0) / `protocol`(pre-1.0) alias** (types.rs:109). 빈 값이면 `"tcp"` 기본 (types.rs:180-184) |
| `configuration.labels` | `serde_json::Value` | `com.acd.project` 라벨에서 project명 추출 (types.rs:193-199) |
| `configuration.creationDate` | `creation_date: Option<String>` | ISO-8601 |
| `configuration.networks[].options.hostname` | 설정 시점 hostname | **정지 컨테이너의 유일한 hostname 소스** (types.rs:79-81) |
| `status.networks[]` (1.0.0) / 최상위 `networks[]` (pre-1.0) | `{network, hostname, ipv4Address}` | 런타임 hostname. 우선순위: 런타임 → 설정, 끝의 `.` trim (types.rs:201-212) |

파생 문자열: `status` = `"Up since {ISO}"` / state 그대로, `ports` = `"0.0.0.0:{host}->{container}/{proto}"` 콤마 조인 (types.rs:169-188).

#### `container image list --format json` → `ImageListEntry` (types.rs:233-274) → `Image` (types.rs:276-346)

| 필드 (JSON) | Rust 필드 | 비고 |
|---|---|---|
| `configuration.name` | reference | 1.0.0에서 필드가 `configuration` 아래로 이동. pre-1.0 최상위 `reference` 폴백 (types.rs:289-293) |
| `configuration.creationDate` | ISO-8601 | |
| `configuration.descriptor.{digest,size,mediaType}` | `ImageDescriptor` | id = digest의 `sha256:` 제거 후 앞 12자 (types.rs:314-323) |
| `variants[].size` | `Vec<ImageVariant>` | **1.0.0은 `fullSize` 제거** → variants size 합산으로 크기 계산, 0이면 pre-1.0 `fullSize` 문자열 폴백 (types.rs:325-331) |
| reference 파싱 | — | `rfind(':')`로 repo/tag 분리, tag에 `/` 포함(레지스트리 포트) 시 전체를 repo + `"latest"` (types.rs:296-307) |

#### `container volume list --format json` → `VolumeListEntry` (types.rs:381-407) → `Volume` (types.rs:409-436)

| 필드 (JSON) | Rust 필드 | 비고 |
|---|---|---|
| `configuration.{name, driver, format, source, sizeInBytes, creationDate, labels}` | `VolumeConfig` (`rename_all = "camelCase"`) | 1.0.0 레이아웃 |
| pre-1.0 최상위 동일 필드 | `#[serde(flatten)] legacy: VolumeConfig` | **flatten으로 이중 수용** — configuration.name이 비면 legacy 사용 (types.rs:422-425) |
| `creationDate` / `createdAt` | `alias = "createdAt"` | 1.0.0 ISO / pre-1.0 구명칭 (types.rs:403) |
| `sizeInBytes: u64` | → `format_bytes()` 사람이 읽는 문자열 (types.rs:438-454, 1024 단위) | |

#### `container network list --format json` → `NetworkListEntry` (types.rs:460-497) → `Network` (types.rs:499-547)

| 필드 (JSON) | Rust 필드 | 비고 |
|---|---|---|
| `configuration` / pre-1.0 `config` | `alias = "config"` (types.rs:465) | |
| `configuration.plugin` (문자열, 1.0.0) / `config.pluginInfo.plugin` (pre-1.0) | driver 결정: plugin → pluginInfo.plugin → mode 순 폴백 (types.rs:515-523) | |
| `status.{ipv4Subnet, ipv6Subnet, ipv4Gateway}` | `NetworkStatus` (camelCase) | **1.0.0은 `state` 제거** → scope에 ipv4Subnet 표시, 없으면 pre-1.0 `state` (types.rs:526-530). ipv6 = ipv6Subnet 존재 여부 |
| `id` | name 겸용 | `internal`은 항상 false 고정 (types.rs:543) |

### 2.2 Serialize 전용 프론트엔드 DTO (CLI 파싱 아님)

`Container`(:123), `Image`(:276), `Volume`(:409), `Network`(:499), `SystemStatus`(:348), `ResourceSettings`(:363), `HostInfo`(:371), `ContainerDetail`(:549, `container inspect` 결과를 commands/container.rs에서 수동 매핑), `LabelEntry`/`PortBinding`/`MountInfo`/`NetworkInfo`(:573-601), `ContainerStats`(:603), `ProjectWithStatus`(:847), `ProjectTypeDetection`(:961). Swift에서는 뷰모델/DTO로 재설계 대상.

### 2.3 앱 자체 영속 설정 타입 (CLI 스키마 아님, 디스크 JSON)

`Service`(:615), `ServiceStatus`(:656), `ProjectNetwork`/`NamedVolume`(:665-677), `VolumeMount`(:680), `EnvVarEntry`(:691), `GlobalEnvVar`(:708), `EnvProfile`(:724), `EnvStoreConfig`(:734), `ProjectEnvBinding`(:740, Default: select_all=true), `InfisicalConfig`(:763), `Project`(:781, `alias = "compose_networks"/"compose_volumes"` 구필드 호환 :833-836), `ProjectsConfig`(:927), `AppSettings`(:932, 기본 Terminal.app + /bin/sh). 마이그레이션 시 **기존 사용자 설정 파일을 읽어야 하므로** default 함수들(`default_profile`=:702 "default", `default_debug_port`=:839 9229, `default_secret_path`=:777 "/", `default_true`=:720)까지 스키마의 일부다.

### 2.4 Swift Codable 포팅 주의점

| serde 패턴 | 사용처 | Swift 대응 |
|---|---|---|
| `#[serde(untagged)]` | `ContainerStatusField` (types.rs:20-25) | 커스텀 `init(from:)` — 객체 디코드 시도 후 실패하면 `String` 디코드 |
| `#[serde(flatten)]` | `VolumeListEntry.legacy` (types.rs:385-387) | **Codable 직접 대응 없음** — 하나의 컨테이너에서 `configuration` 키와 최상위 필드를 모두 수동 디코드 |
| `alias` | `proto`/`protocol`(:109), `configuration`/`config`(:465), `creationDate`/`createdAt`(:403), `project_networks`/`compose_networks`(:833) | CodingKeys 2개를 `decodeIfPresent` 순차 시도 |
| `#[serde(default)]` 전면 사용 | 거의 모든 필드 | `decodeIfPresent` + 기본값. Swift 기본 synthesized Codable은 누락 키에 throw하므로 전 타입 커스텀 init 또는 property wrapper 필요 |
| `serde_json::Value` | labels (:76, :481) | `[String: String]`으로 좁히거나 JSONValue enum 필요 (container labels는 실측상 문자열 맵) |
| `u16`/`u64` 숫자 | 포트, size | 그대로 대응. legacy `startedDate: 0.0`(Double)은 필드 자체가 없어 무시됨 — Swift도 디코드 생략 가능 |
| 날짜 | 1.0.0 전부 ISO-8601 문자열 | `ISO8601DateFormatter`면 충분. CFAbsoluteTime 변환 불필요 |

## 3. types.rs 테스트·픽스처 (types.rs:968-1062)

모든 픽스처는 **실제 Apple Container 1.0.0 출력** (LIST_LEGACY만 pre-1.0 합성 레이아웃).

| 픽스처 const | 위치 | 내용 |
|---|---|---|
| `LIST_1_0_0` | types.rs:973 | `container list -a --format json` — running 상태 schema-registry(cp-schema-registry:7.8.0), status 객체(`startedDate` ISO, `networks[]` hostname/ipv4), `proto:"tcp"` 포트 8081, `com.acd.project` 라벨 |
| `LIST_STOPPED` | types.rs:977 | 정지된 redis:7 — `status.networks` 빈 배열, hostname은 `configuration.networks[].options.hostname`에서만 |
| `LIST_LEGACY` | types.rs:980 | pre-1.0 레이아웃 — `status`가 문자열 `"running"`, `startedDate: 0.0`(CFAbsoluteTime 숫자), 최상위 `networks`, 포트 키 `protocol:"udp"` |
| `IMAGE_1_0_0` | types.rs:982 | `image list` — apache/kafka:4.0.0, `configuration.{name,creationDate,descriptor}`, `variants[].size` 216397265 |
| `VOLUME_1_0_0` | types.rs:984 | `volume list` — service_mongo, `configuration.{driver:local, format:ext4, sizeInBytes:1073741824, creationDate ISO}` |
| `NETWORK_1_0_0` | types.rs:986 | `network list` — default 네트워크, `plugin:"container-network-vmnet"`(문자열), `status.{ipv4Subnet, ipv4Gateway, ipv6Subnet}` |

| 테스트 함수 | 위치 | 검증 내용 |
|---|---|---|
| `parses_container_list_1_0_0` | types.rs:992-1007 | id/image/state, `"Up since {ISO}"`, `proto` 포트 문자열, project 라벨, hostname 끝 `.` 제거, created_at |
| `falls_back_to_configured_hostname_when_stopped` | types.rs:1009-1019 | 정지 시 설정 hostname 폴백, 빈 ports |
| `still_parses_pre_1_0_container_list` | types.rs:1021-1030 | 문자열 status, 최상위 networks hostname, `protocol` alias(udp) |
| `parses_image_list_1_0_0` | types.rs:1033-1041 | repo/tag 분리, digest 12자 id, variants 합산 크기 `"206.4 MB"` |
| `parses_volume_list_1_0_0` | types.rs:1044-1051 | configuration 레이아웃, `"1.0 GB"`, creationDate |
| `parses_network_list_1_0_0` | types.rs:1054-1061 | plugin 문자열 driver, scope=ipv4Subnet, ipv6=true |

Swift 포팅 시 이 6개 픽스처를 그대로 XCTest 픽스처로 이식하면 파서 등가성을 보장할 수 있다.

## 4. properties.rs — TOML property 파싱 (101줄)

| 항목 | 내용 | 위치 |
|---|---|---|
| 배경 | 1.0.0이 `container system property get/set` 제거, `list`만 잔존. 출력은 flat TOML (`[build]` / `cpus = 2` / `memory = "2048mb"`) | properties.rs:1-13 |
| `SET_UNSUPPORTED` | 쓰기 불가 안내 상수 문자열 — 설정 화면에서 read-only 사유로 노출 | properties.rs:20-21 |
| `list() -> HashMap<String,String>` | `container system property list` 실행, **실패 시 빈 맵**(`unwrap_or_default`) — 서비스 정지/CLI 부재 흡수 | properties.rs:25-30 |
| `get(key)` | `list()` 후 dotted key 조회, 미존재 시 빈 문자열 | properties.rs:33-35 |
| `parse()` | toml 크레이트 없이 줄 단위 수기 파싱: 빈 줄·`#` 주석 스킵, `[section]` → 현재 섹션, `key = value` → `"section.key"` dotted 키, 값의 양끝 `"` 제거. 배열/중첩 테이블 미지원(출력이 2단계 flat이라 충분 — ponytail 주석에 승격 경로 명시) | properties.rs:39-64 |
| 테스트/픽스처 | `flattens_sections_into_dotted_keys` (properties.rs:88-100), 픽스처 const `LIST` (properties.rs:71-86) — **실제 1.0.0 `system property list` 출력**: `[build]` cpus=2/image=ghcr.io builder-shim 0.12.0/memory="2048mb"/rosetta=true, `[container]` cpus=4/memory="1gb", `[dns]`(빈 섹션), `[registry]` domain="docker.io". 빈 섹션은 키 미기여, 따옴표 제거 검증 |
| Swift 대응 | 정규 TOML 파서 불필요 — 동일한 줄 파서 20줄이면 충분. 키는 `container.cpus`, `container.memory`, `build.cpus`, `build.memory`, `registry.domain` 등이 실사용 |

## 5. Swift 이관 시 핵심 결정 사항 요약

1. **에러 분류 신설 필요** — 현재는 무분류 `String` 전파. 최소한 "서비스 정지(플러그인 미가용)" vs "실행 실패" vs "파싱 실패" 구분을 Swift 에러 타입으로 설계할 것. 현행 동작 보존이 목표라면 stderr 문자열 그대로 노출 + 호출부별 삼킴 패턴 복제.
2. **타임아웃 신설 필요** — 현행 무한 대기. `Process` + structured concurrency로 타임아웃 도입 권장.
3. **pre-1.0 호환 레이어 유지 여부** — untagged/flatten/alias는 전부 pre-1.0 폴백용. 1.0.0만 지원하기로 하면 Codable이 대폭 단순해진다(`ContainerStatusField` enum, `VolumeListEntry.legacy` flatten, alias 3종 모두 제거 가능).
4. **바이너리 해석** — 후보 3경로 존재 검사 + PATH 확장은 그대로 이식(macOS 앱 번들의 최소 PATH 문제는 Swift 앱도 동일). LazyLock의 1회 캐싱 동작을 유지할지 매 호출 재해석할지 결정.