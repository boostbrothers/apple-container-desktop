# CLAUDE.md

## Project Overview

Apple Container Desktop — [Apple Container](https://github.com/apple/container)(macOS 네이티브 Linux 컨테이너 런타임)를 위한 네이티브 데스크톱 GUI 앱.

## Tech Stack

- **Desktop Framework**: Tauri 2 (Rust backend)
- **Frontend**: React 19 + TypeScript + Vite 7
- **UI**: shadcn/ui + Base UI + Tailwind CSS 4
- **State**: TanStack React Query
- **Icons**: Lucide React
- **Theme**: tauri-plugin-liquid-glass (macOS Liquid Glass / vibrancy)
- **Encryption**: AES-GCM (Rust) for secret storage
- **Container Runtime**: Apple Container CLI (`/usr/local/bin/container`)

## Project Structure

```
src/                    # React frontend
├── components/
│   ├── containers/     # Container list, rows, logs, project management
│   ├── images/         # Image list, rows, pull dialog
│   ├── volumes/        # Volume list, rows, create dialog
│   ├── networks/       # Network list, rows, create dialog
│   ├── environment/    # Global env profiles, env var table, Infisical config
│   ├── env/            # Project-level env management
│   ├── settings/       # Resource, registry, domain, terminal, appearance, update
│   ├── onboarding/     # Guided setup flow
│   ├── layout/         # Sidebar, main layout
│   └── ui/             # shadcn/ui primitives
├── hooks/              # React Query hooks
├── lib/                # Tauri API wrapper, utilities
└── types/              # TypeScript type definitions

src-tauri/              # Rust backend
├── src/
│   ├── cli/            # CLI executor (Apple Container commands)
│   ├── commands/       # Tauri IPC command handlers
│   │   ├── system.rs           # Container service status/start/stop/restart
│   │   ├── container.rs        # Container ops + stats + log streaming
│   │   ├── image.rs            # Image ops
│   │   ├── volume.rs           # Volume ops
│   │   ├── network.rs          # Network ops
│   │   ├── resource_settings.rs # Default container/builder resource settings
│   │   ├── registry_settings.rs # Registry login/logout/config
│   │   ├── project.rs          # Project management (Dockerfile)
│   │   ├── env_secrets.rs      # Project env + Infisical integration
│   │   ├── env_store.rs        # Global env store + encryption
│   │   ├── proxy.rs            # Domain DNS commands
│   │   ├── app_settings.rs     # App settings (terminal, shell)
│   │   ├── update.rs           # Version info
│   │   └── onboarding.rs       # Onboarding state
│   ├── proxy/          # Domain DNS configuration
│   │   └── config.rs           # Domain config management
│   ├── crypto.rs       # AES-GCM encryption for secrets
│   ├── tray.rs         # System tray menu
│   └── lib.rs          # App setup + plugin registration
└── tauri.conf.json     # Tauri configuration
```

## Development Commands

```bash
npm run tauri dev       # Development mode with hot reload
npm run tauri build     # Production build
npm run build           # Frontend-only build (tsc + vite)
```

## Architecture Notes

- App communicates with Apple Container via CLI subprocess execution (`container_cmd()`가 `/opt/homebrew/bin` → `/usr/local/bin` → `/usr/bin` 순으로 해석)
- Apple Container uses per-container lightweight VM architecture with XPC-based daemon communication (no Docker socket)
- Rust backend runs `container system status`, `container list`, `container run`, etc. and returns structured JSON via Tauri IPC
- Auto-updater configured via `tauri-plugin-updater` with GitHub Releases endpoint (stable + beta channels)
- **Liquid Glass UI는 반드시 항상 적용**: `tauri-plugin-liquid-glass` (macOS 26+ native, vibrancy fallback on older macOS, CSS gradient fallback on unsupported platforms). 프론트엔드 디자인/UI 수정 시 liquid glass 효과가 유지되는지 반드시 확인할 것
- **Container Domains**: Apple Container 내장 DNS(`container system dns create/delete/list`)를 통한 컨테이너 도메인 라우팅. 커스텀 도메인 접미사 지원
- **Environment Management**: 글로벌/프로젝트별 환경변수 프로파일, Infisical 연동, AES-GCM 암호화
- **Project Types**: Dockerfile 프로젝트 타입 지원 (자동 감지)
- **Resource Settings**: `container system property list`(TOML) 파싱으로 기본 컨테이너/빌더 CPU/메모리 **읽기 전용** 표시. Apple Container 1.0.0이 `property get/set`을 제거해 앱에서 값을 변경할 수 없음
- **Registry Management**: `container registry login/logout/list`로 레지스트리 관리
- CI/CD: GitHub Actions with `tauri-action` for macOS builds (aarch64)

## Apple Container CLI Reference

기준 버전: **Apple Container 1.0.0**. 바이너리는 `/opt/homebrew/bin/container` 또는 `/usr/local/bin/container`에서 해석된다 (`cli::executor::container_cmd()`).

```bash
# System management
container system start/stop/status/version
container system property list          # 1.0.0에서 get/set 제거됨 (list만 남음)
container system dns create/delete/list
container system df/kernel/logs

# Container management
container run/create/list/start/stop/kill/delete/inspect/logs/stats/exec/prune
container cp/export

# Image management
container image list/pull/push/delete/tag/save/load/prune/inspect
container build

# Volume management
container volume list/create/delete/inspect/prune

# Network management (macOS 26+)
container network list/create/delete/inspect/prune

# Registry
container registry login/logout/list

# Builder
container builder start/stop/delete/status

# Container machines (1.0.0 신규, 앱 미대응)
container machine create/delete/list/inspect/logs/run/set
```

### 1.0.0 주의사항

- `image` / `volume` / `network` / `registry` / `system property` / `system dns`는 **플러그인**이다. 서비스가 정지된 상태에서 호출하면 `Error: Plugins are unavailable. Start the container system services and retry`를 반환한다
- 이들 플러그인 서브커맨드는 `--help`가 동작하지 않는다(플러그인 조회 오류). 실제 커맨드는 정상 동작
- `--format json` 스키마가 0.x에서 크게 바뀌었다. 파서 수정 시 `src-tauri/src/cli/types.rs`의 테스트(실제 1.0.0 출력 픽스처)를 기준으로 삼을 것
  - `container list`: `status`가 문자열 → 객체(`{state, startedDate, networks}`), `startedDate`는 CFAbsoluteTime → ISO-8601, `publishedPorts[].protocol` → `proto`
  - `image list`: 필드가 `configuration` 아래로 이동, `fullSize` 제거(→ `variants[].size` 합산)
  - `volume list`: 필드가 `configuration` 아래로 이동, `createdAt` → `creationDate`(ISO)
  - `network list`: `config` → `configuration`, `pluginInfo{plugin}` → `plugin`(문자열), `state` 제거(→ `status.ipv4Subnet`)
- `container logs`의 tail 옵션은 `-n`이다. `--tail`은 존재하지 않는다

## Frontend Design Guidelines

- **DESIGN.md( @DESIGN.md ) 참고 필수**: UI 컴포넌트 디자인, 색상, 타이포그래피, 레이아웃 등 모든 프론트엔드 디자인 관련 작업 시 반드시 `DESIGN.md`를 참조할 것
- **Liquid Glass 우선**: 모든 UI 요소는 `tauri-plugin-liquid-glass`의 glass 효과와 조화를 이루도록 구현. `body`는 `transparent`를 유지하고, 컴포넌트는 반투명 배경 + `backdrop-filter`를 사용
- **Glass 클래스 활용**: `glass-panel`, `glass-card`, `glass-sidebar`, `glass-group`, `glass-section`, `glass-overlay`, `glass-hud` 등 `App.css`에 정의된 glass utility 클래스 사용
- **Fixed 모달/다이얼로그**: `backdrop-filter`를 사용하는 부모 안에서 `position: fixed` 모달이 클리핑되므로, 반드시 `createPortal(... , document.body)`로 렌더링할 것

## 공통 컴포넌트 사용 규칙 (HIG 정렬)

`src/components/ui/` 아래의 프리미티브는 **DESIGN.md의 HIG 규칙을 코드로 고정한 것**이다. 새 화면·기능을 만들 때 반드시 먼저 이 라이브러리에서 맞는 컴포넌트를 찾고, 없는 경우에만 새로 만든다. 도메인 폴더에서 `<div className="glass-card ...">` 같은 수기 레이아웃을 새로 쓰지 말 것.

### Chrome (전역 레이아웃)

| 컴포넌트 | import | 용도 |
|---|---|---|
| `AppToolbar` | `@/components/layout/AppToolbar` | 52pt 통합 툴바. `title`/`subtitle`/`leading`/`actions` 슬롯. 트래픽 라이트 영역(78pt) 자동 확보 |
| `Sidebar` | `@/components/layout/Sidebar` | 220pt 사이드바. Workspace / Objects / System 3-section 구조. 새 페이지 추가 시 `Page` 타입에 값 추가 + `NavItemSpec` 엔트리 추가 |
| `MainLayout` | `@/components/layout/MainLayout` | `Page` → 콘텐츠 라우팅. 새 페이지 추가 시 `PAGE_TITLES`/`PAGE_SECTIONS` + 스위치 분기 추가 |

### Page & List (모든 도메인 공용)

| 컴포넌트 | import | 용도 |
|---|---|---|
| `PageHeader` | `@/components/ui/page-header` | 페이지 상단 타이틀 (hig-title-1) + subtitle + actions. 각 페이지 첫 줄은 이걸로 시작 |
| `ListRow` | `@/components/ui/list-row` | 리스트의 행(컨테이너/이미지/볼륨/네트워크/프로젝트 공용). `leading`/`title`/`badges`/`meta`/`actions`/`footer` 슬롯 + `compact` (SectionCard 내부용) |
| `SectionCard` | `@/components/ui/section-card` | 헤더 + 구분된 행들을 담는 그룹 카드. `title`/`titleIcon`/`onTitleClick`/`badge`/`actions` |
| `EmptyState` | `@/components/ui/empty-state` | 데이터 없음. `icon`/`title`/`description`/`action` |

### Form (설정·환경변수·생성 마법사)

| 컴포넌트 | import | 용도 |
|---|---|---|
| `FormSection` | `@/components/ui/form-section` | 설정 그룹(타이틀 + 캡션 + glass-panel 카드). 여러 `FormRow`를 안에 넣는다 |
| `FormRow` | `@/components/ui/form-row` | `label` + control + `description`. `layout="stack"`(기본, 세로)과 `"inline"`(토글/즉시적용 스위치) |

### Controls

| 컴포넌트 | import | 용도 |
|---|---|---|
| `SegmentedControl` | `@/components/ui/segmented-control` | 28pt 세그먼트 탭 (All/Running/Stopped 등). `value`/`onChange`/`options`/`ariaLabel` |
| `OverflowMenu` | `@/components/ui/overflow-menu` | `…` 오버플로우 메뉴. `items: OverflowMenuItem[]` (label/icon/onSelect/disabled/destructive/separator/shortcut). Portal 자동, ESC/스크롤 자동 닫힘 |
| `Tooltip` | `@/components/ui/tooltip` | 아이콘 전용 버튼에 **필수**. 500ms delay 후 hover. 자식 컴포넌트를 래핑 |
| `StatusBadge` | `@/components/ui/status-badge` | running/stopped/paused/info 상태 뱃지. 색상 + 아이콘 동시 제공(색 의존 금지 규칙 충족) |
| `StatusDot` | `@/components/ui/status-dot` | 2pt 상태 점. glow 옵션 |

### Overlays

| 컴포넌트 | import | 용도 |
|---|---|---|
| `Sheet` | `@/components/ui/sheet` | 모달 시트 (run options, volume create, registry login). `createPortal(document.body)` 자동. ESC 닫기 |
| `AlertDialog` | `@/components/ui/alert-dialog` | NSAlert 스타일 확인 대화상자. `destructive` 플래그로 삭제 확인창. Enter=확인 / Esc=취소 |
| `Inspector` | `@/components/ui/inspector` | 탭 인스펙터 shell. `tabs`/`activeTab`/`onTabChange` |

### 타이포그래피 · 포커스 · 레이아웃 토큰

**모든 텍스트는 HIG Dynamic Type 클래스로.** 수기 `text-[12.5px]` 같은 픽셀 지정 금지 — 아래 유틸만 사용:

- `.hig-large-title`, `.hig-title-1/2/3`, `.hig-headline`, `.hig-body`, `.hig-callout`, `.hig-subheadline`, `.hig-footnote`
- `.hig-section-header` (Sidebar / FormSection 헤더 — 11pt uppercase)

기타:

- `.hig-focus-ring` — 모든 커스텀 인터랙티브 요소의 `:focus-visible`에 부여 (2pt accent + 3pt halo)
- `.hig-hover-transition` — 120ms ease-out 호버 트랜지션 (DESIGN.md §17.2)
- `.hig-sheet-transition` — 300ms springy ease-out (Sheet / AlertDialog 내부에서 자동)
- `.glass-overlay` / `.glass-hud` — 메뉴 · 팝오버 · HUD용 반투명 surface
- Chrome 지표: `var(--toolbar-height)` (52px), `var(--sidebar-width)` (220px), `var(--traffic-light-zone)` (78px)

### 반드시 지킬 규칙

1. **수기 반복 금지** — `<div className="glass-card flex items-center gap-3 px-4 py-3">` 같은 행 마크업은 `ListRow`로 대체
2. **커스텀 드롭다운 금지** — 포털+클릭-외부 로직은 `OverflowMenu` 하나만 사용
3. **세그먼트 필터 금지** — `SegmentedControl` 일관 사용
4. **아이콘 전용 버튼엔 Tooltip 필수** — 스크린리더용 `aria-label`도 함께
5. **삭제/Prune 등 파괴적 액션** — `destructive: true`로 빨간 틴트 + 확인 다이얼로그(`AlertDialog`) 경유
6. **포커스 링을 끄지 말 것** — `outline: none` 금지. 커스텀 컨트롤엔 `.hig-focus-ring` 적용
7. **새 페이지 추가 시 3곳 동기화** — `Page` 타입 / `PAGE_TITLES` · `PAGE_SECTIONS` / MainLayout 스위치 / Sidebar navItem
8. **컴포넌트 확장은 slot 추가로** — 기존 컴포넌트를 직접 수정하기보다 새 prop(슬롯)을 추가해 기존 사용처에 영향 없게 할 것

## Release Process

1. Tag: `git tag v0.x.x && git push origin v0.x.x`
2. GitHub Actions builds macOS (aarch64)
3. Draft release is created, assets uploaded, then published automatically
4. `latest.json` is generated for auto-updater
5. Pre-release tags (`-alpha`, `-beta`, `-rc`) update beta channel

## Signing Keys

- Updater public key is in `tauri.conf.json` → `plugins.updater.pubkey`
- Private key must be set as GitHub Secret: `TAURI_SIGNING_PRIVATE_KEY`
