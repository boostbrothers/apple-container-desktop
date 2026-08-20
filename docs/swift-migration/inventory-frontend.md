> **역사 기록** — 이 문서는 Tauri(Rust+React) 구현을 Swift로 이관하기 위해
> 작성한 전수 인벤토리다. 참조하는 `src-tauri/`·`src/` 경로는 컷오버(`20a39fc`)에서
> 제거됐으므로 원본은 git 히스토리에서만 볼 수 있다. 이관 결과는 `MIGRATION.md` 참고.

# 프론트엔드(src/) 인벤토리 — Swift(SwiftUI) 이관용

기준: `src/components/layout/Sidebar.tsx`의 `Page` 타입, `MainLayout.tsx` 라우팅, `src/lib/tauri.ts`(Tauri IPC 래퍼 단일 진입점), `src/hooks/*`(React Query), `src/types/index.ts`.

## 1. 화면(페이지) 목록

라우터 없음. `MainLayout`이 `useState<Page>`로 스위칭하는 단일 윈도우 구조. 진입 전 게이트: `App.tsx`에서 `check_onboarding_needed`가 true면 `Onboarding`(Welcome → ContainerCheck → SidebarGuide 3단계)이 전체 화면을 대체.

`Page` 타입 (Sidebar 3섹션):

| 섹션 | Page 값 | 컴포넌트 | 기능 |
|---|---|---|---|
| Workspace | `projects` | `ProjectsPage` → `ProjectsTab`(목록) / `ProjectDetail`(상세, in-page 스왑) | Dockerfile 프로젝트 관리. 서비스(멀티 컨테이너) 편집, up/stop/rebuild, compose import/export, 프로젝트 로그(이벤트 스트림), DNS 도메인/호스트네임, init commands, 프로젝트 네트워크/볼륨 |
| Workspace | `environment` | `EnvironmentPage` | 글로벌 env 프로파일 CRUD, env var 테이블(secret 마스킹/복호화), dotenv import/재import, Infisical 연동(설정/sync/test) |
| Objects | `containers` | `ContainerList` → 서브뷰 `ContainerDetail`(inspect) / `ContainerLogs`(로그 스트림) | 프로젝트별 그룹핑 목록, All/Running/Stopped 필터, start/stop/restart/remove/prune, 빠른 run 폼(`ContainerRun`), 터미널 exec 열기 |
| Objects | `images` | `ImageList` + `ImagePull` + `ImageRow` | 이미지 목록, pull, 삭제, prune |
| Objects | `volumes` | `VolumeList` + `VolumeCreate` + `VolumeRow` | 볼륨 목록, 생성, 삭제, prune |
| Objects | `networks` | `NetworkList` + `NetworkCreate` + `NetworkRow` | 네트워크 목록, 생성, 삭제, prune |
| System | `domains` | `DnsDomains` | Container 내장 DNS 도메인 목록/추가/삭제/기본 도메인 지정(라디오) |
| System | `registries` | `RegistrySettingsPanel` | 레지스트리 목록, login/logout |
| System | `settings/resources` | `ResourceSettingsPanel` | 컨테이너/빌더 기본 CPU·메모리 **읽기 전용** 표시 (1.0.0에서 `property set` 제거, `inert` 처리) |
| System | `settings/terminal` | `TerminalSettings` | 기본 터미널 앱/셸 선택 저장 |
| System | `settings/update` | `UpdatePanel` | CLI 런타임 버전 표시 |
| System | `settings/appearance` | `AppearanceSettings` | Light/Dark/Auto 테마 (localStorage + Tauri window theme) |

사이드바 부가 요소: 각 항목 카운트 배지(containers/projects/images/volumes/networks 쿼리 재사용), 하단 데몬 상태 pill(`system_status` + start/restart 버튼), Settings 접기/펼치기 그룹.

크로스 네비게이션: 컨테이너 그룹 헤더/인스펙터 → `onNavigateToProject`로 `projects` 페이지 + `deepLinkProjectId` 딥링크.

## 2. 화면 → Tauri 커맨드 매핑

| 화면/컴포넌트 | 호출 커맨드 (Tauri IPC) | 비고 |
|---|---|---|
| App 게이트(Onboarding) | `check_onboarding_needed`, `complete_onboarding`, `check_container_installed` | ContainerCheckStep은 `api` 직접 호출 |
| App 초기화 | — (`tauri-plugin-liquid-glass-api`: `isGlassSupported`, `setLiquidGlassEffect`) | 플러그인 |
| Sidebar (상시) | `system_status`, `system_start`, `system_stop`, `system_restart`, `list_containers`, `list_projects`, `list_images`, `list_volumes`, `list_networks` | 카운트 배지 + 데몬 pill |
| Containers 목록 | `list_containers`, `container_start/stop/restart/remove` (행), `prune_containers`, `run_container`, `open_terminal_exec`, `project_up`/`project_stop`/`project_rebuild` (그룹 액션) | `get_host_info` (run 폼 슬라이더) |
| Container Inspect (`ContainerDetail`) | `container_inspect`, `container_stats`, `open_terminal_exec`, `container_start/stop/restart/remove` (헤더) | 탭: overview/environment/mounts/network/raw |
| Container Logs (`ContainerLogs`) | `stream_container_logs`, `stop_container_logs`, `write_log_file` (export, `lib/log-export.ts`에서 직접 invoke) | 이벤트 `container-log-{id}` 수신. 클립보드/저장 다이얼로그는 Tauri 플러그인 |
| Projects 목록 (`ProjectsTab`/`ProjectCard`) | `list_projects`, `project_up/stop/rebuild`, `remove_project`, `switch_profile`, `dns_list` | 이벤트 `docker-project-log-{id}` 수신(`[done]` 센티널), AlertDialog 삭제 확인 |
| Project 추가 (`AddProjectWizard`) | `detect_project_type`, `add_project` | Sheet + 폴더 선택 다이얼로그 |
| Project 상세 (`ProjectDetail`) | `update_project`, `add_service`, `update_service`, `remove_service`, `import_compose`, `export_compose`, `project_up/stop/rebuild`, `open_terminal_exec`, `create_network`, `list_networks`, `list_volumes`, `dns_list`, `get_host_info` | 이벤트 `docker-project-log-{id}` 수신 |
| Project env (`env/*`: ProfileSelector, EnvVarTable, InfisicalConfig, EnvironmentTab) | `create_profile`, `delete_profile`, `switch_profile`, `set_env_var`, `remove_env_var`, `load_dotenv_for_profile`, `export_profile_to_dotenv`, `check_infisical_installed`, `configure_infisical`, `sync_infisical`, `test_infisical_connection`, `decrypt_project_env_secret` | ProjectDetail 내부 탭 |
| Environment 페이지 (`environment/*`) | `list_env_profiles`, `create_env_profile`, `delete_env_profile`, `rename_env_profile`, `add_global_env_var`, `remove_global_env_var`, `toggle_global_env_var`, `import_dotenv_to_profile`, `reimport_dotenv`, `configure_profile_infisical`, `sync_profile_infisical`, `test_profile_infisical`, `decrypt_global_env_secret` | |
| Env 바인딩 (`EnvBindingSelector`, `ProjectEnvSelector`) | `list_env_profiles`, `get_resolved_env_vars`, `update_project` | 프로젝트↔글로벌 프로파일 연결 |
| Images | `list_images`, `pull_image`, `remove_image`, `prune_images` | |
| Volumes | `list_volumes`, `create_volume`, `remove_volume`, `prune_volumes` | |
| Networks | `list_networks`, `create_network`, `remove_network`, `prune_networks` | |
| Domains | `dns_list`, `dns_create`, `dns_delete`, `dns_set_default` | |
| Registries | `get_registry_settings`, `registry_login`, `registry_logout` | |
| Settings/Resources | `get_resource_settings`, `get_host_info`, `system_status` | 읽기 전용 |
| Settings/Terminal | `get_app_settings`, `save_app_settings` | |
| Settings/Update | `get_container_version` | |
| Settings/Appearance | — (localStorage + `getCurrentWindow().setTheme`) | |

**정의만 있고 UI 미사용 (래퍼/훅 존재, 컴포넌트 소비자 없음)**: `set_default_registry`, `apply_resource_settings`(useApplyResourceSettings), `project_logs`(useProjectLogs), `load_dotenv_file`(useLoadDotenvFile), `run_env_command`(useRunEnvCommand), `bulk_import_env`(useBulkImportEnv). 이관 시 제외 후보.

**Tauri 플러그인 의존**: `plugin-dialog`(open/save — 프로젝트 폴더·dotenv·compose·로그 export), `plugin-opener`(`revealItemInDir`, `openUrl` — 포트 URL 열기), `plugin-clipboard-manager`(`writeText` — 로그 복사), `api/window`(테마), `api/event`(`listen`).

## 3. 주요 UI 패턴

**리스트**: `PageHeader`(타이틀+subtitle+actions) → `SegmentedControl` 필터 → `SectionCard`(그룹) 안에 `ListRow`(행) + `OverflowMenu`(⋯), 빈 상태는 `EmptyState`. Containers는 프로젝트별 그룹핑(`project` 필드 또는 `container_ids` 매칭) + Standalone 그룹.

**상세/인스펙터**: 별도 윈도우·패널 없이 리스트 컴포넌트가 상세 컴포넌트로 통째로 교체되는 in-page 스택 (`ContainerList` → `ContainerDetail`/`ContainerLogs`, `ProjectsPage` → `ProjectDetail`). `Inspector` UI 프리미티브가 탭 셸 제공 (ContainerDetail: overview/environment/mounts/network/raw).

**오버레이**: `Sheet`(모달 시트, `createPortal(document.body)`) — 실사용처는 `AddProjectWizard` 하나. `AlertDialog`(NSAlert 스타일, destructive) — 실사용처는 `ProjectCard` 삭제 확인. 나머지 파괴 액션(prune 등)은 `OverflowMenu`의 destructive 항목.

**로그 뷰**: Tauri 이벤트 수신 → 링버퍼(`pushBounded`, 컨테이너 5000줄 / 프로젝트 500줄) → ANSI 파싱(`anser` + `AnsiLine`) → follow/pause 자동 스크롤 + "N new lines" 점프 버튼, ⌘F 검색(match 순회), 필터, wrap 토글, 복사/파일 export. 스트림 수명: mount 시 `stop`→`listen`→`stream`, unmount 시 unlisten+`stop`.

**시크릿 처리**: 값은 마스킹 표시(`lib/env-secret.ts` 휴리스틱: key 패턴 + URL 내 자격증명), 눈 아이콘 클릭 시 `decrypt_*` 커맨드로 온디맨드 복호화.

**상태 관리 (React Query)**: 전역 스토어 없음. 서버 상태는 전부 쿼리, 로컬 UI 상태는 `useState`. QueryClient 기본값 `retry: 1, refetchOnWindowFocus: true`. 모든 mutation은 성공 시 해당 키 `invalidateQueries` (낙관적 업데이트 없음).

| 쿼리 키 | 폴링 주기 |
|---|---|
| `["containers"]`, `["projects"]` | 3s |
| `["system-status"]`, `["dns-list"]`, `["container-stats", id]` | 5s |
| `["images"]`, `["volumes"]`, `["networks"]`, `["registry-settings"]`, `["resource-settings"]` | 10s |
| `["container-detail", id]`, `["env-profiles"]`, `["resolved-env-vars", id]`, `["detect-project-type", path]`, `["container-version"]` | 폴링 없음 (invalidate 기반) |
| `["host-info"]`, `["onboarding-needed"]` | `staleTime: Infinity` |
| `["app-settings"]`, `["infisical-installed"]` | `staleTime: 60s` |

**테마**: `useTheme` — `useSyncExternalStore` + localStorage(`apple-container-desktop-theme`) + `document.documentElement.classList.toggle("dark")` + Tauri `setTheme`. Liquid Glass는 앱 부팅 시 1회 적용.

## 4. SwiftUI 대응 제안 (간단)

| 현재 (Tauri/React) | SwiftUI 대응 |
|---|---|
| Sidebar + `Page` 스위치 + in-page 상세 스택 | `NavigationSplitView` (사이드바 `List(selection:)` 3섹션) + detail 컬럼 `NavigationStack` (Container inspect/logs, ProjectDetail을 push로) |
| React Query 폴링 + invalidate | `@Observable` 스토어 + `.task`의 `Timer`/`AsyncStream` 폴링, 또는 커맨드 실행 후 명시적 reload. CLI 직접 실행이므로 IPC 레이어 자체가 사라지고 `Process` 래퍼 서비스 하나로 대체 |
| `listen("container-log-{id}")` 이벤트 스트림 | `Process` stdout `FileHandle.bytes.lines` → `AsyncStream<String>` |
| `Inspector` 탭 셸 | `.inspector(isPresented:)` 또는 detail 내 `TabView`/`Picker` |
| `Sheet` (AddProjectWizard) | `.sheet(isPresented:)` |
| `AlertDialog` (destructive 확인) | `.confirmationDialog` / `.alert(role: .destructive)` |
| `SegmentedControl` | `Picker(.pickerStyle(.segmented))` |
| `OverflowMenu` | `Menu` + `contextMenu` |
| `StatusBadge`/`StatusDot` | `Label` + 커스텀 캡슐 뷰 (SF Symbols `play.circle.fill` 등) |
| plugin-dialog open/save | `NSOpenPanel`/`NSSavePanel` (`.fileImporter`/`.fileExporter`) |
| plugin-opener | `NSWorkspace.shared` (`open`, `activateFileViewerSelecting`) |
| plugin-clipboard | `NSPasteboard` |
| 테마(localStorage) + Liquid Glass | `@AppStorage` + `preferredColorScheme`; 글래스는 네이티브 머티리얼(`.ultraThinMaterial`/`NSVisualEffectView`)로 자연 해소 |
| AES-GCM 시크릿 저장(Rust crypto.rs) | Keychain Services (자체 암호화 불필요) |
| tray.rs | `MenuBarExtra` |
| tauri-plugin-updater | Sparkle |
| 온보딩 게이트 | `@AppStorage` 플래그 + 루트 분기 또는 `.sheet` |

핵심 이관 노트: 프론트가 소비하는 IPC 표면은 커맨드 약 80개 + 이벤트 채널 2종(`container-log-{id}`, `docker-project-log-{id}`, 후자는 `[done]` 센티널로 종료 신호)이며, 미사용 6개를 빼면 실제 필요 표면은 위 매핑 표가 전부다.