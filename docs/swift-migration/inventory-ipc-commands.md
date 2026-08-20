> **역사 기록** — 이 문서는 Tauri(Rust+React) 구현을 Swift로 이관하기 위해
> 작성한 전수 인벤토리다. 참조하는 `src-tauri/`·`src/` 경로는 컷오버(`20a39fc`)에서
> 제거됐으므로 원본은 git 히스토리에서만 볼 수 있다. 이관 결과는 `MIGRATION.md` 참고.

# Tauri 커맨드 인벤토리 — `src-tauri/src/commands/` (16개 모듈, `#[tauri::command]` 총 89개)

기준: Apple Container CLI 1.0.0. 모든 커맨드의 반환 타입은 `Result<T, String>` 형태이며, 표에는 `T`만 표기한다. `app: AppHandle` 파라미터는 Tauri 런타임 주입값이므로 입력 파라미터에서 제외했다(이벤트 emit 컬럼이 그 사실을 대신 나타냄). `mod.rs`는 모듈 선언만 있는 파일로 커맨드가 없다.

## system.rs (4)

| 커맨드명 | 입력 파라미터(타입) | 반환 타입 | 실행하는 container CLI 커맨드 또는 로직 요약 | 이벤트 emit |
|---|---|---|---|---|
| `system_status` | 없음 | `SystemStatus` | `container system status` (비정상 종료 시 stopped 취급) + `container system version` 테이블 파싱으로 버전 추출 | 없음 |
| `system_start` | 없음 | `()` | `container system start` | 없음 |
| `system_stop` | 없음 | `()` | `container system stop` | 없음 |
| `system_restart` | 없음 | `()` | `container system stop` 후 `container system start` (CLI에 restart 없음, stop 실패 무시) | 없음 |

비커맨드 pub 헬퍼: `container_version()` — `system version` 출력에서 `container` 행의 VERSION 셀을 취함. `update.rs`에서 재사용.

## container.rs (11)

| 커맨드명 | 입력 파라미터(타입) | 반환 타입 | 실행하는 container CLI 커맨드 또는 로직 요약 | 이벤트 emit |
|---|---|---|---|---|
| `list_containers` | 없음 | `Vec<Container>` | `container list -a --format json` → `ContainerListEntry` 파싱 후 변환 | 없음 |
| `container_start` | `id: String` | `()` | `container start <id>` | 없음 |
| `container_stop` | `id: String` | `()` | `container stop <id>` | 없음 |
| `container_restart` | `id: String` | `()` | `container stop <id>` + `container start <id>` (CLI에 restart 없음) | 없음 |
| `container_remove` | `id: String` | `()` | `container delete -f <id>` | 없음 |
| `prune_containers` | 없음 | `String` | `container prune` (stdout 반환) | 없음 |
| `run_container` | `image: String`, `name: Option<String>`, `ports: Option<String>`(쉼표 구분), `env_vars: Option<Vec<String>>`, `cpus: Option<String>`, `memory: Option<String>` | `String` | `container run -d [--name] [--cpus] [--memory] [-p ...] [-e ...] <image>` | 없음 |
| `stream_container_logs` | `id: String` | `()` | `container logs -f -n 200 <id>` 프로세스 spawn (아래 비동기 문단 참조) | `container-log-{id}` (라인 단위) |
| `stop_container_logs` | `id: String` | `()` | `LOG_CHILDREN` 맵에서 Child 제거 → `kill_on_drop`으로 프로세스 종료 | 없음 |
| `container_inspect` | `id: String` | `ContainerDetail` | `container inspect <id>` → JSON 배열 첫 항목을 수동 파싱(1.0.0/0.x 스키마 양쪽 호환: `status` 객체/문자열, `proto`/`protocol`, `user.raw.userString` 등). `raw_json` 포함 | 없음 |
| `container_stats` | `id: String` | `ContainerStats` | `container stats <id> --no-stream --format json` 1회 스냅샷. `cpu_percent`는 `cpuUsageUsec/1e6`을 %로 표기한 근사치(코드 주석 명시) | 없음 |

## image.rs (4)

| 커맨드명 | 입력 파라미터(타입) | 반환 타입 | 실행하는 container CLI 커맨드 또는 로직 요약 | 이벤트 emit |
|---|---|---|---|---|
| `list_images` | 없음 | `Vec<Image>` | `container image list --format json` | 없음 |
| `pull_image` | `name: String` | `()` | `container image pull <name>` spawn, stdout 라인 스트리밍 | `image-pull-progress`(라인), 성공 시 `image-pull-complete`(이미지명) |
| `remove_image` | `id: String` | `()` | `container image delete <id>` | 없음 |
| `prune_images` | 없음 | `String` | `container image prune -a` | 없음 |

## volume.rs (4)

| 커맨드명 | 입력 파라미터(타입) | 반환 타입 | 실행하는 container CLI 커맨드 또는 로직 요약 | 이벤트 emit |
|---|---|---|---|---|
| `list_volumes` | 없음 | `Vec<Volume>` | `container volume list --format json` | 없음 |
| `create_volume` | `name: String`, `driver: Option<String>` | `String` | `container volume create [--driver <d>] <name>` (`local`이거나 빈 값이면 --driver 생략) | 없음 |
| `remove_volume` | `name: String` | `()` | `container volume delete <name>` | 없음 |
| `prune_volumes` | 없음 | `String` | `container volume prune` | 없음 |

## network.rs (4)

| 커맨드명 | 입력 파라미터(타입) | 반환 타입 | 실행하는 container CLI 커맨드 또는 로직 요약 | 이벤트 emit |
|---|---|---|---|---|
| `list_networks` | 없음 | `Vec<Network>` | `container network list --format json` (빈 출력 → 빈 배열) | 없음 |
| `create_network` | `name: String` | `String` | `container network create <name>` (--driver 미지원, 항상 vmnet) | 없음 |
| `remove_network` | `id: String` | `()` | `container network delete <id>` | 없음 |
| `prune_networks` | 없음 | `String` | `container network prune` | 없음 |

## project.rs (17)

| 커맨드명 | 입력 파라미터(타입) | 반환 타입 | 실행하는 container CLI 커맨드 또는 로직 요약 | 이벤트 emit |
|---|---|---|---|---|
| `detect_project_type` | `workspace_path: String` | `ProjectTypeDetection` | 파일시스템 스캔: Dockerfile 변형 4종 + `.env` 변형 4종 존재 여부 | 없음 |
| `list_projects` | 없음 | `Vec<ProjectWithStatus>` | `projects.json` 로드 + `container list -a --format json`으로 상태 산출(단일/멀티서비스), 시크릿 마스킹 | 없음 |
| `add_project` | `name: String`, `workspace_path: String`, `dockerfile: Option<String>` | `ProjectWithStatus` | 경로 검증·중복 검사 후 default 서비스 1개를 가진 프로젝트 생성, `projects.json` 저장 | 없음 |
| `update_project` | `project: Project` | `()` | 프로젝트 교체 저장. 단 `env_vars`는 디스크 값 보존(프론트가 마스킹된 값을 갖고 있으므로) | 없음 |
| `remove_project` | `id: String`, `stop_containers: bool` | `()` | (옵션) 컨테이너 정리 후 프로젝트 삭제. 정리는 `container rm -f <name>` — stop이 아닌 삭제이며, restart 모니터 등록 해제 선행 | 없음 |
| `project_up` | `id: String` | `()` | Infisical auto-sync → `network create`(project_networks) → `volume create`(named_volumes) → 단일: `dockerfile_up`, 멀티: `multi_service_up`. 상세는 아래 문단 | `docker-project-log-{id}` |
| `project_stop` | `id: String` | `()` | restart 모니터 해제 후 서비스별(또는 `acd-project-{8자}`) `container stop <name>` | 없음 |
| `project_logs` | `id: String` | `()` | `container logs -f -n 200 <cid>` 스트리밍. 컨테이너 탐색이 `get_dockerfile_status`(이름 `acd-project-{8자}` 접두) 고정이라, 서비스명으로 컨테이너를 만드는 멀티서비스 프로젝트에서는 컨테이너를 찾지 못해 "No running container found" 에러가 되는 것이 현재 동작 | `docker-project-log-{id}`, 종료 시 `[done]` |
| `load_dotenv_file` | `file_path: String` | `Vec<EnvVarEntry>` | .env 파일 파싱(주석/빈줄 스킵, 따옴표 제거). 저장 없음 | 없음 |
| `run_env_command` | `command: String`, `workspace_path: String` | `Vec<EnvVarEntry>` | `sh -c <command>` 실행 후 stdout을 KEY=VALUE로 파싱. 저장 없음 | 없음 |
| `project_rebuild` | `id: String` | `()` | `project_stop` 후 `dockerfile_up`/`multi_service_up` 재실행 | `docker-project-log-{id}` |
| `add_service` | `project_id: String`, `service: Service` | `ProjectWithStatus` | 이름 중복 검사 후 서비스 추가, 저장 | 없음 |
| `update_service` | `project_id: String`, `service: Service` | `ProjectWithStatus` | id로 서비스 교체, 저장 | 없음 |
| `remove_service` | `project_id: String`, `service_id: String` | `ProjectWithStatus` | default 서비스는 거부. `container rm -f <서비스명>` 후 서비스 제거 | 없음 |
| `import_compose` | `project_id: String`, `file_path: String` | `ProjectWithStatus` | docker-compose YAML 파싱(serde_yaml) → services/networks/volumes를 프로젝트로 치환. image/build.dockerfile/ports/volumes/environment/networks/command/restart/depends_on/deploy.resources.limits/working_dir 지원 | 없음 |
| `export_compose` | `project_id: String`, `file_path: String` | `()` | 프로젝트를 compose YAML로 직렬화하여 파일 저장 | 없음 |
| `open_terminal_exec` | `container_id: String` | `()` | 앱 설정의 터미널/셸로 `container exec -it <id> <shell>` 실행. macOS: 터미널 앱별 AppleScript(`osascript`) — iTerm/Warp(System Events keystroke)/기타 `do script`. Linux: 터미널 바이너리 직접 spawn | 없음 |

## env_secrets.rs (12) — 프로젝트 스코프 환경변수/Infisical

| 커맨드명 | 입력 파라미터(타입) | 반환 타입 | 실행하는 container CLI 커맨드 또는 로직 요약 | 이벤트 emit |
|---|---|---|---|---|
| `create_profile` | `project_id: String`, `profile_name: String` | `ProjectWithStatus` | 프로젝트 profiles에 이름 추가(소문자 정규화, 중복 거부) | 없음 |
| `delete_profile` | `project_id: String`, `profile_name: String` | `ProjectWithStatus` | 프로파일 + 해당 env_vars 제거, active면 default로 리셋. `default` 삭제 거부 | 없음 |
| `switch_profile` | `project_id: String`, `profile_name: String` | `ProjectWithStatus` | `active_profile` 변경 | 없음 |
| `set_env_var` | `project_id: String`, `entry: EnvVarEntry` | `ProjectWithStatus` | key+profile 기준 upsert, secret이면 AES-GCM 암호화 후 저장 | 없음 |
| `remove_env_var` | `project_id: String`, `key: String`, `profile: String` | `ProjectWithStatus` | key+profile 일치 항목 제거 | 없음 |
| `bulk_import_env` | `project_id: String`, `profile: String`, `entries: Vec<EnvVarEntry>` | `ProjectWithStatus` | 다건 upsert(secret 암호화 포함) | 없음 |
| `load_dotenv_for_profile` | `project_id: String`, `file_path: String`, `profile: String` | `ProjectWithStatus` | .env 파싱 → 해당 프로파일의 기존 `source=dotenv` 항목 교체 저장 | 없음 |
| `export_profile_to_dotenv` | `project_id: String`, `profile: String`, `file_path: String` | `()` | 프로파일 env를 KEY=VALUE 파일로 기록(secret은 복호화하여 평문 기록) | 없음 |
| `check_infisical_installed` | 없음 | `bool` | `infisical --version` 실행 성공 여부 | 없음 |
| `configure_infisical` | `project_id: String`, `config: InfisicalConfig` | `ProjectWithStatus` | 설정 저장. 토큰이 마스킹 플레이스홀더(`••••••••`)면 기존 암호문 유지, 새 값이면 암호화 | 없음 |
| `sync_infisical` | `project_id: String` | `Vec<EnvVarEntry>` | `infisical export --projectId --env --path --format=dotenv [--token]` 실행 → 결과를 `source=infisical`·secret=true(암호화)로 활성 프로파일에 교체 저장, 마스킹 반환 | 없음 |
| `test_infisical_connection` | `project_id: String` | `bool` | 동일한 `infisical export` 실행 성공 여부만 반환 | 없음 |

## env_store.rs (15) — 글로벌 환경변수 스토어

| 커맨드명 | 입력 파라미터(타입) | 반환 타입 | 실행하는 container CLI 커맨드 또는 로직 요약 | 이벤트 emit |
|---|---|---|---|---|
| `list_env_profiles` | 없음 | `Vec<EnvProfile>` | `env-store.json` 로드(없으면 default 프로파일 생성·저장), 마스킹 반환 | 없음 |
| `create_env_profile` | `name: String` | `EnvProfile` | 프로파일 추가(uuid, 소문자 정규화, 중복 거부) | 없음 |
| `delete_env_profile` | `profile_id: String` | `()` | 프로파일 삭제(`default` 거부) | 없음 |
| `rename_env_profile` | `profile_id: String`, `new_name: String` | `EnvProfile` | 이름 변경(`default` 거부, 중복 거부) | 없음 |
| `add_global_env_var` | `profile_id: String`, `entry: GlobalEnvVar` | `EnvProfile` | secret 암호화 후 추가. `manual` 소스는 upsert + 동일 key 활성 항목 있으면 `enabled=false`로 추가 | 없음 |
| `remove_global_env_var` | `profile_id: String`, `key: String`, `source: String` | `EnvProfile` | key+source 일치 항목 제거 | 없음 |
| `toggle_global_env_var` | `profile_id: String`, `key: String`, `source: String`, `enabled: bool` | `EnvProfile` | enable 시 같은 key의 다른 source를 비활성화(단일 활성 보장) | 없음 |
| `import_dotenv_to_profile` | `profile_id: String`, `file_path: String` | `EnvProfile` | .env 파싱 → 같은 source_file의 기존 dotenv 항목 교체, key 충돌 시 `enabled=false` | 없음 |
| `reimport_dotenv` | `profile_id: String`, `file_path: String` | `EnvProfile` | `import_dotenv_to_profile` 위임(동일 동작) | 없음 |
| `configure_profile_infisical` | `profile_id: String`, `config: InfisicalConfig` | `EnvProfile` | 프로파일 Infisical 설정 저장(마스킹 토큰 보존/신규 암호화) | 없음 |
| `sync_profile_infisical` | `profile_id: String` | `EnvProfile` | `infisical export ...` → `source=infisical` 항목 전체 교체(secret 암호화, key 충돌 시 비활성) | 없음 |
| `test_profile_infisical` | `profile_id: String` | `bool` | `infisical export` 성공 여부 | 없음 |
| `get_resolved_env_vars` | `profile_id: String` | `Vec<GlobalEnvVar>` | enabled 항목만 key 중복 제거(후순위 우선)하여 마스킹 반환 | 없음 |
| `decrypt_global_env_secret` | `profile_id: String`, `key: String` | `String` | 글로벌 secret 값 복호화 반환(UI 눈아이콘 reveal용) | 없음 |
| `decrypt_project_env_secret` | `project_id: String`, `key: String`, `profile: String` | `String` | 프로젝트 secret 값 복호화 반환 | 없음 |

비커맨드 pub 헬퍼: `load_and_resolve_profile(profile_id)` — CLI 실행용으로 **복호화된** 값을 반환. `project.rs`의 env 바인딩 해석이 이걸 사용.

## registry_settings.rs (4)

| 커맨드명 | 입력 파라미터(타입) | 반환 타입 | 실행하는 container CLI 커맨드 또는 로직 요약 | 이벤트 emit |
|---|---|---|---|---|
| `get_registry_settings` | 없음 | `RegistrySettings` | `container registry list` 테이블(헤더 스킵, 첫 컬럼) + `container system property list`에서 `registry.domain` | 없음 |
| `registry_login` | `registry: String`, `username: String`, `password: String` | `()` | `container registry login <registry> -u <user> --password-stdin` (비밀번호는 stdin 파이프) | 없음 |
| `registry_logout` | `registry: String` | `()` | `container registry logout <registry>` | 없음 |
| `set_default_registry` | `_domain: String` | `()` | 무조건 `Err(SET_UNSUPPORTED)` — 1.0.0이 `property set` 제거, 스텁 | 없음 |

## resource_settings.rs (3)

| 커맨드명 | 입력 파라미터(타입) | 반환 타입 | 실행하는 container CLI 커맨드 또는 로직 요약 | 이벤트 emit |
|---|---|---|---|---|
| `get_resource_settings` | 없음 | `ResourceSettings` | `container system property list`(TOML) 1회 호출로 `container.cpus/memory`, `build.cpus/memory` 읽기 (읽기 전용) | 없음 |
| `get_host_info` | 없음 | `HostInfo` | `sysctl -n hw.ncpu` + `sysctl -n hw.memsize` | 없음 |
| `apply_resource_settings` | `_container_cpus`, `_container_memory`, `_build_cpus`, `_build_memory` (모두 `String`) | `()` | 무조건 `Err(SET_UNSUPPORTED)` — 스텁 | 없음 |

## proxy.rs (4) — 컨테이너 도메인 DNS

| 커맨드명 | 입력 파라미터(타입) | 반환 타입 | 실행하는 container CLI 커맨드 또는 로직 요약 | 이벤트 emit |
|---|---|---|---|---|
| `dns_list` | 없음 | `DnsList` | `container system dns list`(헤더 스킵) + property `dns.domain` | 없음 |
| `dns_create` | `domain: String` | `()` | `osascript -e 'do shell script "container system dns create <domain>" with administrator privileges'` — 관리자 권한 프롬프트 필요 | 없음 |
| `dns_delete` | `domain: String` | `()` | 동일 패턴의 osascript로 `dns delete` | 없음 |
| `dns_set_default` | `_domain: String` | `()` | 무조건 `Err(SET_UNSUPPORTED)` — 스텁 | 없음 |

## app_settings.rs (2)

| 커맨드명 | 입력 파라미터(타입) | 반환 타입 | 실행하는 container CLI 커맨드 또는 로직 요약 | 이벤트 emit |
|---|---|---|---|---|
| `get_app_settings` | 없음 | `AppSettings` | `app-settings.json` 로드(없거나 파싱 실패 시 default) | 없음 |
| `save_app_settings` | `terminal: String`, `shell: String` | `()` | `app-settings.json` 저장 | 없음 |

## onboarding.rs (3)

| 커맨드명 | 입력 파라미터(타입) | 반환 타입 | 실행하는 container CLI 커맨드 또는 로직 요약 | 이벤트 emit |
|---|---|---|---|---|
| `check_container_installed` | 없음 | `ContainerInstallCheck` | PATH 탐색(`find_binary("container")`, `/opt/homebrew/bin` → `/usr/local/bin` → `/usr/bin`)으로 설치 여부/경로 | 없음 |
| `check_onboarding_needed` | 없음 | `bool` | `app-settings.json` 파일 부재 = 온보딩 필요 | 없음 |
| `complete_onboarding` | 없음 | `()` | `app-settings.json`에 `{}` 기록(온보딩 완료 마커) | 없음 |

## update.rs (1)

| 커맨드명 | 입력 파라미터(타입) | 반환 타입 | 실행하는 container CLI 커맨드 또는 로직 요약 | 이벤트 emit |
|---|---|---|---|---|
| `get_container_version` | 없음 | `ContainerVersion` | `system.rs::container_version()` 재사용 (`container system version`) | 없음 |

앱 자체 업데이트는 이 모듈이 아닌 `tauri-plugin-updater`(GitHub Releases)가 담당한다.

## log_export.rs (1)

| 커맨드명 | 입력 파라미터(타입) | 반환 타입 | 실행하는 container CLI 커맨드 또는 로직 요약 | 이벤트 emit |
|---|---|---|---|---|
| `write_log_file` | `path: String`, `content: String` | `()` | 확장자 `.log` 강제 + 부모 디렉토리 존재 검증 후 파일 쓰기 | 없음 |

## mod.rs (0)

15개 서브모듈 `pub mod` 선언만 있으며 커맨드 없음.

---

# 비동기 / 이벤트 기반 커맨드 동작 방식

## 컨테이너 로그 스트리밍 (`stream_container_logs` / `stop_container_logs`)

- `container logs -f -n 200 <id>`를 `tokio::process::Command`로 spawn (`kill_on_drop(true)`).
- stdout/stderr 각각 별도 tokio 태스크가 `BufReader::lines()`로 읽어 **라인 단위로** `container-log-{id}` 이벤트를 emit. 프론트는 컨테이너별 이벤트명을 구독.
- Child 핸들은 전역 `static LOG_CHILDREN: Mutex<HashMap<String, Child>>`에 보관. `stop_container_logs`는 맵에서 제거하는 것만으로 종료(drop → kill). `stream_container_logs` 재호출 시 기존 항목을 먼저 제거해 프로세스를 교체한다. Swift 이관 시 `Process` 수명 관리 + 컨테이너별 스트림 딕셔너리가 대응물이다.

## stats 폴링 (`container_stats`)

- Rust 쪽은 `--no-stream` 1회 스냅샷만 반환하는 순수 동기형 커맨드. 폴링은 프론트엔드 React Query가 담당: `useContainerDetail.ts`에서 `refetchInterval: 5000`(5초). 그 외 목록류도 프론트 폴링(containers/projects 3초, system/dns 5초, images/volumes/networks/resource/registry 10초). Swift에서는 Timer/AsyncStream 폴링으로 대체하면 된다.

## 이미지 pull (`pull_image`)

- `container image pull <name>` spawn 후 stdout 라인마다 `image-pull-progress` emit, 프로세스 성공 종료 시 `image-pull-complete`(payload: 이미지명) emit. 실패 시 Err 반환(완료 이벤트 없음).

## 프로젝트 로그/빌드 스트림 프로토콜 (`project_up` / `project_rebuild` / `project_logs`)

- 모든 프로젝트 관련 진행 상황·빌드/실행 출력은 단일 이벤트 채널 `docker-project-log-{projectId}`로 라인 emit된다.
- 종료 신호는 문자열 센티널 `"[done]"`, 오류는 `"[error] <메시지>"` 접두 라인. Swift 포팅 시 이 문자열 계약을 UI가 그대로 소비하므로 재현 필요.
- `project_up` 실행 순서: (1) Infisical `auto_sync`면 `sync_infisical` 호출 후 프로젝트 재로드 → (2) `project_networks` 각각 `container network create` → (3) `named_volumes` 각각 `container volume create` → (4) 서비스 없으면 `dockerfile_up`(빌드 `container build -t acd-project-<name> -f <Dockerfile> .` → `container rm -f` → `container run -d --name acd-project-{id 앞 8자} --label com.acd.project=<name> ...`), 서비스 있으면 `multi_service_up`.
- `multi_service_up`: `depends_on` 기준 위상 정렬(순환 시 에러) 후 서비스 순차 기동. 각 서비스는 자체 이미지/빌드, 볼륨, `-w`, `--cpus/--memory`, `--network`, env(서비스 env_vars + 서비스별 글로벌 프로파일 바인딩 — 복호화 실패는 경고 emit 후 해당 변수 스킵), 포트, 디버그 포트를 조합해 `container run -d --name <서비스명>` 실행.
- env 조합(`collect_env_args`, 단일 서비스 경로): dotenv 파일 → `env_command`(`sh -c`, stdout KEY=VALUE) → 프로젝트 env_vars(secret은 인메모리 복호화) 순으로 `-e` 인자 구성.

## 애플리케이션 레벨 restart 정책 (`spawn_restart_monitor`)

- Apple Container CLI에 `--restart`가 없어 앱이 에뮬레이션한다. `run_single_service`가 성공 기동 후 서비스의 `restart`가 `no`가 아니면 등록.
- 전역 `static restart_registry: Mutex<HashMap<컨테이너명, 정책>>` + 컨테이너별 백그라운드 tokio 태스크가 **5초마다** `container list -a --format json`을 폴링: running이면 계속, stopped면 정책(`always`/`unless-stopped`/`on-failure` — exit code 미구분으로 전부 재시작)에 따라 `container start`, 컨테이너가 사라지면 등록 해제 후 종료. `project_stop`/`remove_project`/`remove_service` 시 레지스트리에서 해제된다. Swift 이관 시 백그라운드 Task 기반 감시 루프가 필요한 부분.

---

# 상태 저장 (파일 경로·포맷)

모든 앱 상태는 `dirs::config_dir()/apple-container-desktop/` 하위 — macOS에서는 `~/Library/Application Support/apple-container-desktop/`.

| 파일 | 포맷 | 내용 | 쓰는 모듈 |
|---|---|---|---|
| `app-settings.json` | JSON (`AppSettings { terminal, shell }`) | 터미널/셸 설정. **파일 존재 자체가 온보딩 완료 마커**(`check_onboarding_needed`는 부재 여부만 검사) | app_settings.rs, onboarding.rs |
| `projects.json` | JSON (`ProjectsConfig { projects: Vec<Project> }`, pretty) | 프로젝트/서비스/프로파일/env_vars/Infisical 설정 전부. `load_projects()`가 읽을 때마다 레거시 마이그레이션(프로젝트 레벨 필드 → default 서비스 이관)을 수행하고 변경 시 즉시 재저장. 최초 실행 시 구 `~/.config/colima-desktop/`(정확히는 `config_dir()/colima-desktop/`)에서 파일 복사 마이그레이션 | project.rs, env_secrets.rs |
| `env-store.json` | JSON (`EnvStoreConfig { profiles: Vec<EnvProfile> }`, pretty) | 글로벌 env 프로파일. 최초 접근 시 default 프로파일 자동 생성 | env_store.rs |
| `.encryption-key` | 32바이트 raw (0o600) | **비-macOS 폴백 전용** 암호화 키 파일 | crypto.rs |

시크릿(`secret: true`인 env 값, Infisical 토큰)은 JSON 안에 AES-GCM 암호문으로 저장된다(`crate::crypto`). 암호화 키는 macOS에서 **Keychain generic password**(service `"apple-container-desktop"`, account `"env-encryption-key"`)에 보관되며 없으면 랜덤 생성 후 저장 — Swift 이관 시 동일 Keychain 항목을 읽으면 기존 스토어를 그대로 복호화할 수 있다. 프론트로 나가는 모든 secret 값은 `"••••••••"`로 마스킹되며, 프론트가 이 플레이스홀더를 되돌려보내면 기존 암호문을 보존하는 계약(`update_project`의 env_vars 보존, `configure_infisical`의 토큰 보존)이 있다.

# 이관 시 주의할 관측 동작

- `apply_resource_settings`, `dns_set_default`, `set_default_registry`는 무조건 에러를 반환하는 스텁이다(1.0.0의 `property set` 제거). UI는 읽기 전용 표시용.
- `dns_create`/`dns_delete`는 `osascript ... with administrator privileges`로 관리자 권한 상승을 수행한다. Swift에서는 AuthorizationServices나 SMJobBless 등 대체 필요.
- `open_terminal_exec`는 터미널 앱별 AppleScript 분기(iTerm `create window`, Warp는 `System Events` keystroke, 기타 `do script`)로 구현되어 있다.
- `container_restart`/`system_restart`는 stop+start 조합이다(CLI에 restart 부재).
- `stop_project_containers`(remove_project 경로)는 `container rm -f`를 실행한다 — 이름과 달리 정지가 아닌 삭제다.
- `project_logs`는 멀티서비스 프로젝트에서 컨테이너를 찾지 못하고 에러를 반환한다(단일 서비스 이름 규칙만 조회).
- CLI 바이너리 해석은 `container_cmd()`가 `/opt/homebrew/bin` → `/usr/local/bin` → `/usr/bin` 순으로 수행하며, spawn 시 `EXTENDED_PATH`를 `PATH`로 주입한다.