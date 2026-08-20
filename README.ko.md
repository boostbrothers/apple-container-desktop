# Apple Container Desktop

[English](./README.md)

[Apple Container](https://github.com/apple/container)를 위한 경량 데스크톱 GUI — Linux 컨테이너, 이미지, 볼륨, 네트워크를 네이티브 macOS 앱에서 관리할 수 있습니다.

**Swift 6** + **SwiftUI** 기반이며, SwiftPM 패키지 하나로 빌드됩니다.

## 주요 기능

- **컨테이너 관리** — 컨테이너 조회, 시작, 중지, 재시작, 삭제, 정리(prune)와 실시간 로그 스트리밍(팔로우/일시정지, 라인 필터, 복사, 파일로 내보내기), 터미널에서 `exec` 열기
- **컨테이너 Inspect** — Overview / Environment / Mounts / Network / Raw 5탭. 실행 중인 컨테이너의 CPU, 메모리, Net I/O, Block I/O, 프로세스 수를 5초 주기로 갱신
- **프로젝트 관리** — Dockerfile 기반 프로젝트. 단일 컨테이너 또는 멀티 서비스 구성, 의존성 순서 기동, 초기화 커맨드, 이미지 자동 빌드, Up / Stop / Rebuild, `docker-compose.yml` 가져오기·내보내기
- **이미지 관리** — OCI 이미지 목록 조회, Pull(진행 상태 표시), 삭제, 정리(prune)
- **볼륨 관리** — 볼륨 목록 조회, 생성, 삭제 및 정리(prune) 지원
- **네트워크 관리** — 네트워크 목록 조회, 생성(IPv6 옵션), 삭제 및 정리(prune) 지원 (macOS 26+)
- **컨테이너 도메인** — Apple Container 내장 DNS(`container system dns`) 연동으로 `{name}.{domain}` 자동 라우팅, 기본 도메인 지정
- **환경변수 관리** — 글로벌 및 프로젝트별 환경변수 프로파일, `.env` 가져오기/내보내기, Infisical 시크릿 매니저 연동(시작 시 자동 동기화), 시크릿 값은 Keychain에 보관된 키로 AES-GCM 암호화
- **리소스 설정** — 기본 컨테이너 및 빌더 CPU/메모리를 `container system property list`로 **읽기 전용** 표시 (Apple Container 1.0.0이 `property set`을 제거해 앱에서 변경할 수 없습니다)
- **레지스트리 관리** — 레지스트리 로그인/로그아웃, 기본 레지스트리 도메인 확인(읽기 전용)
- **메뉴바 상주** — 메뉴바에서 Container 서비스 Start / Stop / Restart와 컨테이너별 빠른 액션. 창을 닫아도 앱은 메뉴바에 남습니다
- **실시간 상태** — 사이드바의 데몬 상태 표시기와 항목 수 뱃지 (5초 주기 자동 갱신)
- **온보딩** — Apple Container CLI 설치 및 서비스 실행 여부를 확인하는 3단계 안내 플로우
- **Liquid Glass 표면** — 패널 배경 머티리얼에 적용됩니다. macOS 26에서는 네이티브 `.glassEffect()`, 그 이하에서는 vibrancy 기반 `.ultraThinMaterial` 폴백, "투명도 줄이기" 설정에서는 솔리드 배경으로 대체됩니다. 지금은 패널 표면에만 쓰고 있으며, 디자인 언어 전반으로 채택한 것은 아닙니다

## 스크린샷

> 준비 중

## 설치

### 사전 요구 사항

- macOS 15+ (macOS 26 권장) — macOS 26에서는 패널 표면이 네이티브 Liquid Glass로, 그 이하에서는 vibrancy 머티리얼 폴백으로 그려집니다
- Apple Silicon Mac (arm64 전용)
- [Apple Container](https://github.com/apple/container) 1.0.0 이상 설치 (`/opt/homebrew/bin` → `/usr/local/bin` → `/usr/bin` 순으로 바이너리를 찾습니다)
- 네트워크 관리 기능은 Apple Container가 macOS 26+에서만 지원합니다

### 빠른 설치 (권장)

```bash
curl -fsSL https://raw.githubusercontent.com/boostbrothers/apple-container-desktop/main/install.sh | sh
```

베타 버전을 설치하려면:

```bash
curl -fsSL https://raw.githubusercontent.com/boostbrothers/apple-container-desktop/main/install.sh | sh -s -- --beta
```

설치 스크립트가 GitHub에서 최신 릴리스를 자동으로 다운로드하고, DMG를 마운트하여 `/Applications`에 앱을 설치한 뒤 quarantine 속성까지 제거합니다.

### GitHub Releases에서 다운로드

또는 [Releases](https://github.com/boostbrothers/apple-container-desktop/releases) 페이지에서 빌드된 바이너리를 직접 다운로드할 수 있습니다.

| 플랫폼 | 파일 |
|--------|------|
| macOS (Apple Silicon) | `Apple.Container.Desktop_x.x.x_aarch64.dmg` |

#### Gatekeeper 차단 해결

배포 앱은 **ad-hoc 서명**이므로 Developer ID 서명과 notarization이 없습니다. DMG를 직접 내려받아 실행하면 Gatekeeper가 "‘Apple Container Desktop’이(가) 손상되었기 때문에 열 수 없습니다"라며 차단합니다. 우클릭 → 열기로는 우회되지 않고, quarantine 속성을 제거해야 실행됩니다.

```bash
xattr -rd com.apple.quarantine "/Applications/Apple Container Desktop.app"
```

`install.sh`는 이 작업을 자동으로 수행하므로 빠른 설치 경로를 권장합니다.

## 개발

```bash
# 저장소 클론
git clone https://github.com/boostbrothers/apple-container-desktop.git
cd apple-container-desktop

# 사용 가능한 커맨드 보기
make

# .app 번들을 만들어 실제 앱처럼 실행 (권장)
make open

# 개발용 실행 — 터미널에 붙어서 뜬다. Ctrl-C로 종료
make run

# 로직 체크 (프로세스·파일 IO 없음)
make check

# 실제 container CLI 호출 + 내 projects.json 디코딩까지 검증
make check-live

# 온보딩 화면·창 닫기 정책 스모크
make smoke

# 배포용 DMG 생성
make dmg
```

`swift test` 대신 `make check`를 씁니다. 이 프로젝트는 full Xcode 없이 **Command Line Tools만** 있는 환경을 기준으로 하며, CLT에는 XCTest가 없어 검증을 `ContainerKitChecks` 실행 파일로 돌립니다. 같은 이유로 `.xcodeproj`와 `xcodebuild`도 쓰지 않습니다.

### 개발 사전 요구 사항

- Swift 6 툴체인 — Command Line Tools만으로 충분합니다 (`xcode-select --install`). full Xcode는 필요 없습니다
- 네이티브 Liquid Glass로 빌드하려면 **macOS 26 SDK**가 필요합니다. `.glassEffect()`는 런타임 가드(`#available(macOS 26.0, *)`)만으로는 컴파일되지 않아 SDK 세대를 `#if canImport(FoundationModels)`로 먼저 판정합니다. SDK가 26 미만이면 **빌드가 실패하는 게 아니라 조용히** `.ultraThinMaterial` 폴백으로 넘어갑니다 (CI는 이때 `::warning::`을 남깁니다)
- [Apple Container](https://github.com/apple/container) 1.0.0 이상 설치

## 기술 스택

| 레이어 | 기술 |
|--------|------|
| 언어 | Swift 6 |
| UI | SwiftUI (배포 타깃 macOS 15+) |
| 패키지 관리 | SwiftPM |
| 의존성 | [Yams](https://github.com/jpsim/Yams) (compose YAML 파싱) — 유일한 외부 의존성 |
| 상태 관리 | `@Observable` + `PollingStore` (주기적 CLI 폴링) |
| 테마 | 패널 배경 머티리얼 — macOS 26 SDK + macOS 26 런타임에서 `.glassEffect()`, 그 외 `.ultraThinMaterial`, 투명도 줄이기에서는 솔리드 |
| 아이콘 | SF Symbols |
| 암호화 | CryptoKit AES-GCM + Keychain |
| 패키징 | `scripts/make-app.sh` (ad-hoc 서명 .app) · `scripts/make-dmg.sh` |
| CI/CD | GitHub Actions (`.github/workflows/release-swift.yml`, 태그 `v*`) |

## 아키텍처

```
Package.swift               # SwiftPM 매니페스트 (타깃 3개)
VERSION                     # .app / DMG 버전
Makefile                    # 실행·검증·패키징 커맨드

Sources/ContainerKit/       # CLI 실행·파싱·도메인 로직 (UI 무관)
├── ContainerCLI.swift          # container 바이너리 해석 + 서브프로세스 실행
├── ProcessStream.swift         # 스트리밍 실행, LineStream.swift  # 라인 분해
├── ContainerSystem.swift       # 서비스 상태/시작/중지/재시작
├── ContainerList.swift         # container list 파싱
├── ContainerInspect.swift      # inspect 파싱
├── ContainerStatsInfo.swift    # stats 파싱
├── ContainerLogStreamer.swift  # container logs -f 팔로우
├── ImageList.swift             # 이미지 목록/Pull/삭제/prune
├── VolumeList.swift            # 볼륨 관리
├── NetworkList.swift           # 네트워크 관리
├── SystemServices.swift        # DNS 도메인 · 레지스트리 · 리소스/앱 설정 · 온보딩 상태
├── SystemProperties.swift      # system property list(TOML) 파싱 — 읽기 전용
├── ProjectModels.swift         # projects.json 스키마
├── ProjectStore.swift          # 프로젝트 영속화, ProjectCRUD.swift  # 생성·수정·삭제
├── ProjectRunner.swift         # run 인자 조립 · 의존성 정렬
├── ProjectOrchestrator.swift   # 빌드 → Up / Stop / Rebuild
├── ProjectStatus.swift         # 프로젝트별 컨테이너 상태 집계
├── ComposeIO.swift             # docker-compose.yml ↔ Project 변환 (Yams)
├── EnvStore.swift              # 글로벌 환경변수 저장소, EnvStoreCRUD.swift
├── EnvCrypto.swift             # AES-GCM 암복호 + Keychain 키
├── TerminalLauncher.swift      # 터미널에서 exec 열기 (Terminal/iTerm/Warp)
└── Format.swift                # 바이트 크기 포맷

Sources/AppleContainerDesktop/  # SwiftUI 앱
├── App.swift                   # @main, 사이드바 3섹션, 온보딩 게이트, MenuBarExtra
├── DesignSystem.swift          # glassPanel · PageHeader · SectionCard · ListRow
│                               # · EmptyState · StatusBadge · DestructiveConfirmation · HIG 폰트
├── PollingStore.swift          # 주기 폴링 스토어 + runCLI 헬퍼
├── ContainersView.swift        # 컨테이너 목록 · 필터 · 액션
├── ContainerInspectView.swift  # Inspect 5탭 + stats
├── ContainerLogsView.swift     # 로그 스트리밍 뷰어
├── ProjectsView.swift          # 프로젝트 목록, ProjectDetailView.swift  # 상세 · compose IO
├── ServiceEditSheet.swift      # 서비스 편집 시트
├── ImagesView.swift / VolumesView.swift / NetworksView.swift
├── EnvironmentView.swift       # 환경변수 프로파일 · Infisical
├── DomainsView.swift           # 컨테이너 도메인
├── RegistriesView.swift        # 레지스트리 로그인/로그아웃
├── SettingsView.swift          # 리소스 · 터미널 · 버전 · 외관
├── OnboardingView.swift        # 3단계 안내 플로우
└── TrayMenu.swift              # 메뉴바 메뉴

Sources/ContainerKitChecks/   # 검증 러너 (make check / make check-live)
Resources/AppIcon.icns
scripts/make-app.sh, scripts/make-dmg.sh
```

앱은 단일 프로세스입니다. IPC 브릿지가 없고, SwiftUI 뷰가 `ContainerKit`을 직접 호출하면 `ContainerKit`이 `container system status`, `container list` 같은 CLI를 서브프로세스로 실행해 구조화된 값으로 파싱합니다. 화면 갱신은 `PollingStore`의 주기 폴링(사이드바·Inspect 5초)으로, 로그는 `container logs -f` 스트리밍으로 처리합니다. Apple Container는 컨테이너당 독립 경량 VM 아키텍처와 XPC 기반 통신을 사용합니다.

사용자 데이터는 `~/Library/Application Support/apple-container-desktop/`의 `projects.json` · `env-store.json` · `app-settings.json`과 Keychain 항목에 그대로 저장되며, 이전 Tauri 구현이 쓰던 파일·Keychain 항목과 호환되어 마이그레이션이 필요하지 않습니다.

## 라이선스

MIT
