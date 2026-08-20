> **역사 기록** — 이 문서는 Tauri(Rust+React) 구현을 Swift로 이관하기 위해
> 작성한 전수 인벤토리다. 참조하는 `src-tauri/`·`src/` 경로는 컷오버(`20a39fc`)에서
> 제거됐으므로 원본은 git 히스토리에서만 볼 수 있다. 이관 결과는 `MIGRATION.md` 참고.

# 앱 셸 · 설정 · 암호화 · 트레이 · 업데이터 인벤토리 (Tauri → SwiftUI 이관)

기준: Apple Container CLI 1.0.0, 앱 버전 0.3.0 (`src-tauri/tauri.conf.json`, `src-tauri/Cargo.toml`)

## 1. 앱 설정/상태 저장

베이스 디렉토리는 전부 `dirs::config_dir()/apple-container-desktop` (macOS에서 `~/Library/Application Support/apple-container-desktop/`). 포맷은 전부 **pretty-printed JSON**.

| 파일 | 소스 | 내용 |
|---|---|---|
| `app-settings.json` | `commands/app_settings.rs` | `AppSettings { terminal, shell }` — 외부 터미널 앱/셸 선택. **파일 존재 여부 자체가 온보딩 완료 플래그** (`onboarding.rs::check_onboarding_needed`가 부재를 온보딩 필요로 판단, `complete_onboarding`은 `"{}"`를 기록) |
| `env-store.json` | `commands/env_store.rs` | 글로벌 환경변수 스토어 `EnvStoreConfig { profiles: [EnvProfile] }`. 각 프로파일: `id`(UUID v4), `name`(소문자 정규화, `default` 프로파일은 삭제/개명 불가), `env_vars: [GlobalEnvVar { key, value, source("manual"/"dotenv"/"infisical"), secret, source_file, enabled }]`, `infisical_config`(project_id, environment, secret_path, token). secret 값과 Infisical 토큰은 암호화 저장 |
| `projects.json` | `commands/project.rs` (`load_projects`/`save_projects`) | 프로젝트 목록 + **프로젝트별 env_vars**(profile 필드로 구분, secret은 암호화). `env_secrets.rs`는 별도 파일 없이 이 파일을 공유. 구버전 `colima-desktop` 디렉토리에서 자동 마이그레이션 로직 존재 (`projects.json` 부재 시 복사) |
| `.encryption-key` | `crypto.rs` (non-macOS 폴백) | 32바이트 raw key, `0600` 권한. macOS 빌드에서는 사용 안 함 |

프론트 표시는 항상 마스킹(`"••••••••"`) 후 반환하고, 원문은 `decrypt_global_env_secret`/`decrypt_project_env_secret` 커맨드로만 노출. CLI 실행 시에만 `load_and_resolve_profile`이 복호화된 값을 반환.

> **Swift 대응**: `app-settings.json` → `UserDefaults`(온보딩 플래그는 별도 Bool 키로 분리 권장), `env-store.json`/`projects.json` → `Codable` + `FileManager`(Application Support) 그대로 유지하면 기존 데이터 마이그레이션 없이 재사용 가능.

## 2. AES-GCM 암호화 (`crypto.rs`)

- **알고리즘**: AES-256-GCM (`aes-gcm` crate), 12바이트 랜덤 nonce, 32바이트 키.
- **저장 포맷**: `enc:v1:` + base64(`nonce || ciphertext`). `decrypt`는 접두사 없는 값을 **평문 passthrough**로 반환(암호화 도입 전 데이터 하위 호환). `ensure_encrypted`로 이중 암호화 방지.
- **키 관리 (macOS)**: `security-framework`로 **Keychain generic password** — service `"apple-container-desktop"`, account `"env-encryption-key"`. 없으면 `OsRng`로 32바이트 생성 후 저장 (`get_or_create_key`).
- **암호화 대상**: (a) `secret=true`인 글로벌/프로젝트 env var 값, (b) Infisical 서비스 토큰, (c) Infisical sync로 받아온 모든 값(`sync_profile_infisical`에서 강제 `secret=true` + 암호화).
- 단위 테스트 4개 포함(roundtrip, passthrough, is_encrypted, idempotent).

> **Swift 대응**: `CryptoKit`의 `AES.GCM.seal/open` + Security framework Keychain(`kSecClassGenericPassword`, 동일 service/account 사용 시 **기존 키·암호문 그대로 호환**). `enc:v1:` 포맷의 nonce||ciphertext 결합만 `AES.GCM.SealedBox(combined:)` 형태로 재조립하면 됨(GCM tag는 ciphertext 끝에 포함되어 있어 그대로 동작).

## 3. 시스템 트레이 (`tray.rs`)

- **아이콘**: `icons/tray-icon@2x.png`를 `icon_as_template(true)`로 등록(모노크롬 템플릿). 툴팁: `"Apple Container Desktop - Running\nN containers"` / `"- Stopped"`.
- **메뉴 구조** (5초 주기 + 초기 2초 지연으로 전체 재빌드):
  1. 상태 라인(비활성): `Container: Running` / `Container: Stopped`
  2. 서비스 실행 중일 때: `Containers (N running, M stopped)` 헤더 + 컨테이너별 서브메뉴 **최대 15개** (`● name (image)`). 실행 중 → `Restart`/`Stop`, 정지 → `Start`/`Remove`. 16개 이상이면 `... and N more`
  3. 시스템 제어: 실행 중 → `Stop Container`/`Restart Container`, 정지 → `Start Container`
  4. `Show Window` / `Quit Apple Container Desktop`
- **동작**: 메뉴 액션은 `commands::system`/`commands::container`의 동일 로직을 async spawn으로 호출 후 `system-status-changed` 이벤트를 프론트로 emit + 트레이 갱신. **트레이 아이콘 좌클릭 = 메인 윈도우 show + focus**.
- 데이터 소스: `container system status`, `container list -a --format json` 직접 실행 (Tauri 커맨드 계층 아님, CLI executor 직접).

> **Swift 대응**: `NSStatusItem` + `NSMenu`(template `NSImage`), 갱신은 `Timer`/`AsyncStream` 5초 폴링, 프론트 이벤트는 `NotificationCenter` 또는 SwiftUI `@Observable` 공유 상태로 대체.

## 4. 자동 업데이터

- **플러그인**: `tauri-plugin-updater` v2, `bundle.createUpdaterArtifacts: true`.
- **서명**: minisign 공개키가 `tauri.conf.json > plugins.updater.pubkey`에 내장. 개인키는 GitHub Secret `TAURI_SIGNING_PRIVATE_KEY`.
- **채널** (`.github/workflows/release.yml`):
  - **stable**: `https://github.com/boostbrothers/apple-container-desktop/releases/latest/download/latest.json` (기본 엔드포인트, tauri.conf.json에 하드코딩)
  - **beta**: 태그가 `-(alpha|beta|rc)`이면 CI가 빌드 전에 엔드포인트를 `releases/download/beta-latest/latest.json` → stable 순의 2개 배열로 교체 주입. `update-beta-updater` job이 `beta-latest` 태그 릴리스의 `latest.json`을 갱신.
- **주의**: 현재 프론트엔드에는 업데이트 체크 UI가 **없음** — `@tauri-apps/plugin-updater`가 package.json에 있으나 src에서 미사용, `UpdatePanel.tsx`는 컨테이너 런타임 버전(`get_container_version` → `container system version`)만 표시. Rust 쪽 플러그인 등록만 되어 있는 상태.

> **Swift 대응**: **Sparkle 2** (EdDSA 서명 + appcast.xml, 채널 기능 내장 — `latest.json`/minisign 체계는 재사용 불가, CI에서 appcast 생성으로 교체 필요).

## 5. Tauri 플러그인 전체 목록 (`Cargo.toml` + `lib.rs` + `capabilities/default.json`)

| 플러그인 | 역할 | Swift 대응 |
|---|---|---|
| `tauri-plugin-opener` | URL/파일을 기본 앱으로 열기 | `NSWorkspace.shared.open` |
| `tauri-plugin-updater` | 자동 업데이트 (§4) | Sparkle 2 |
| `tauri-plugin-dialog` | 파일 열기/저장 다이얼로그 (`dialog:allow-open`, `allow-save` — dotenv import, 로그 export) | `NSOpenPanel` / `NSSavePanel` |
| `tauri-plugin-clipboard-manager` | 클립보드 텍스트 쓰기 (`allow-write-text`) | `NSPasteboard.general` |
| `tauri-plugin-liquid-glass` | macOS 26+ Liquid Glass / 구버전 vibrancy. 프론트 `App.tsx`에서 `tauri-plugin-liquid-glass-api`로 적용 후 미지원 시 CSS 폴백 클래스 | 네이티브 SwiftUI: macOS 26 glass 머티리얼 / `NSVisualEffectView`(`.ultraThinMaterial` 등) — **플러그인 자체가 불필요해짐** |

capability는 `default.json` 단일 파일, `main` 윈도우 대상: `core:default`, `core:window:allow-set-theme`, opener/updater/dialog/clipboard/liquid-glass 권한.

기타 주요 crate(플러그인 아님): `security-framework`(Keychain), `aes-gcm`/`base64`/`rand`(암호화), `serde_yaml`(compose import/export), `jsonschema`, `image`(트레이 아이콘 PNG 디코딩), `uuid`, `dirs`, `tempfile`, `tokio`.

## 6. 창 설정 및 앱 수준 동작

- **윈도우** (`tauri.conf.json`): 단일 `main` 윈도우, title `"Apple Container Desktop"`, 800×600, `transparent: true`, `macOSPrivateApi: true`(투명 윈도우용 프라이빗 API), CSP `null`. **`titleBarStyle` 미지정** — CLAUDE.md/DESIGN.md는 overlay를 전제하나 설정 파일에는 없음(기본 타이틀바). identifier: `com.boostbrothers.apple-container-desktop`.
- **닫기 = 숨기기** (`lib.rs::on_window_event`): `CloseRequested` 시 `window.hide()` + `prevent_close()` — 앱은 트레이 상주형이며 종료는 트레이 `Quit`으로만.
- **단일 인스턴스**: `tauri-plugin-single-instance` **미사용**. (macOS .app은 LaunchServices가 기본 단일 인스턴스 보장하므로 Swift 이관 시 자연 해결.)
- **자동 시작(login item)**: `tauri-plugin-autostart` **미사용** — 해당 기능 없음.
- **이벤트 브릿지**: Rust → 프론트 이벤트는 `system-status-changed` 하나(트레이 액션 후 emit). 로그 스트리밍은 `container.rs`의 별도 이벤트 채널.
- **참고(권한 상승)**: `commands/proxy.rs`의 `dns_create/delete`는 `osascript ... with administrator privileges`로 sudo 프롬프트를 띄움 — Swift에서는 `AuthorizationServices`/`SMJobBless` 또는 동일 osascript 방식 검토 필요.

> **Swift 대응 요약**: 윈도우 투명/glass는 `NSWindow` + SwiftUI 네이티브(프라이빗 API 불필요), 닫기-숨기기는 `NSWindowDelegate.windowShouldClose`에서 `orderOut` + `applicationShouldTerminateAfterLastWindowClosedNSApplication = false`, 자동 시작 추가 시 `SMAppService.mainApp`.

**주요 파일 경로**
- `/Users/yoonho.go/workspace/apple-container-desktop/src-tauri/src/lib.rs`
- `/Users/yoonho.go/workspace/apple-container-desktop/src-tauri/src/tray.rs`
- `/Users/yoonho.go/workspace/apple-container-desktop/src-tauri/src/crypto.rs`
- `/Users/yoonho.go/workspace/apple-container-desktop/src-tauri/src/commands/{app_settings,env_store,onboarding,update}.rs`
- `/Users/yoonho.go/workspace/apple-container-desktop/src-tauri/tauri.conf.json`
- `/Users/yoonho.go/workspace/apple-container-desktop/src-tauri/Cargo.toml`
- `/Users/yoonho.go/workspace/apple-container-desktop/src-tauri/capabilities/default.json`
- `/Users/yoonho.go/workspace/apple-container-desktop/.github/workflows/release.yml`