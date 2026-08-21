# CLAUDE.md

## Project Overview

Apple Container Desktop — [Apple Container](https://github.com/apple/container)(macOS 네이티브 Linux 컨테이너 런타임)를 위한 네이티브 데스크톱 GUI 앱. 저장소는 **SwiftPM 패키지 하나**다.

## Tech Stack

- **Language**: Swift 6 (strict concurrency)
- **UI**: SwiftUI (AppKit 보조 — `NSApplicationDelegate`, `MenuBarExtra`, `osascript`)
- **Build**: SwiftPM (`Package.swift`, `swift-tools-version: 6.0`), 배포 타깃 `.macOS(.v15)`
- **Toolchain(실측)**: macOS SDK **26.5** / Swift **6.3.3** / full Xcode 없이 Command Line Tools만. `.macOS(.v26)`을 선언하려면 `swift-tools-version: 6.2` 이상이 필요하다 — tools 6.0에서는 `'v26' is unavailable` 에러다
- **배포 타깃 v15 유지는 미결 사항이다.** v15면 macOS 26 전용 Liquid Glass API를 쓸 때마다 SDK + 런타임 이중 게이트가 필요하고, v26 + tools 6.2로 올리면 게이트 없이 쓸 수 있지만 macOS 15 사용자를 버린다. **임의로 올리지 말 것**
- **Dependencies**: **Yams 하나**. compose YAML(사용자가 쓴 앵커·블록 스칼라·중첩)을 직접 파싱하지 않기 위한 것
- **Encryption**: CryptoKit AES-256-GCM + Keychain (시크릿 저장)
- **Container Runtime**: Apple Container CLI (`/opt/homebrew/bin/container` 또는 `/usr/local/bin/container`)
- **Testing**: `ContainerKitChecks` 실행 파일. 이 환경은 **full Xcode 없이 Command Line Tools만** 있어 XCTest/Testing 모듈이 없다 → `swift test`도 `.xcodeproj`/`xcodebuild`도 쓰지 않는다

## Project Structure

```
Package.swift            # 타깃 3개 + Yams
Package.resolved
VERSION                  # .app/DMG 버전의 단일 출처
Makefile                 # 실행·검증 커맨드 (`make`만 치면 목록)
Resources/AppIcon.icns   # + generate_icon.py, icon-design-philosophy.md
scripts/make-app.sh      # 릴리스 빌드 → .app 번들 (Info.plist·아이콘·ad-hoc 서명)
scripts/make-dmg.sh      # .app → Apple.Container.Desktop_<version>_aarch64.dmg
install.sh               # GitHub Releases에서 DMG 설치 + quarantine 제거
docs/                    # 사용자 문서 + docs/swift-migration/ 인벤토리

Sources/ContainerKit/            # CLI 실행·파싱·도메인 로직 (UI 무관, SwiftUI import 없음)
├── ContainerCLI.swift           # container 바이너리 해석·실행·JSON 디코딩 + ContainerCLIError
├── ProcessStream.swift          # CLIProcess — 자식 프로세스 stdout/stderr 라인 스트리밍, sh -c
├── LineStream.swift             # lineStream(FileHandle) — GCD readabilityHandler 기반 줄 스트림
├── ContainerList.swift          # container list 파싱 + Container (UI 모델)
├── ContainerInspect.swift       # container inspect 파싱 + PortBinding/MountInfo/NetworkInfo
├── ContainerStatsInfo.swift     # container stats --no-stream 파싱
├── ContainerLogStreamer.swift   # logs -f 스트리밍 actor + LiveProcesses(고아 프로세스 추적)
├── ContainerSystem.swift        # system status/start/stop/restart + SystemStatus
├── ImageList.swift              # image list 파싱 + Image
├── VolumeList.swift             # volume list 파싱 + Volume
├── NetworkList.swift            # network list 파싱 + Network
├── SystemProperties.swift       # system property list(TOML) → dotted key 맵 (읽기 전용)
├── SystemServices.swift         # DNS·Registry·ResourceSettings·AppSettingsStore·OnboardingService
├── TerminalLauncher.swift       # container exec -it 를 사용자 터미널 앱에서 열기 (osascript)
├── ProjectModels.swift          # projects.json 스키마 (Project/Service/VolumeMount/EnvVarEntry/BuildArg…)
├── ProjectStore.swift           # projects.json 로드·저장
├── ProjectCRUD.swift            # 프로젝트/서비스 CRUD + 프로젝트 타입 감지
├── ProjectRunner.swift          # run·build 인자 조립 + 의존성 위상 정렬 (순수 로직)
├── ProjectOrchestrator.swift    # up/stop/rebuild 오케스트레이션 actor (진행 로그 emit 클로저)
├── ProjectStatus.swift          # 프로젝트별 컨테이너 상태 집계
├── ComposeIO.swift              # docker-compose.yml ↔ Project 변환 (Yams)
├── EnvStore.swift               # env-store.json 스키마 (EnvProfile/GlobalEnvVar/InfisicalConfig)
├── EnvStoreCRUD.swift           # 글로벌 환경변수·프로파일·Infisical CRUD
├── EnvCrypto.swift              # AES-256-GCM `enc:v1:` 시크릿 암복호 + Keychain 키
└── Format.swift                 # 바이트 포맷 헬퍼

Sources/AppleContainerDesktop/   # SwiftUI 앱
├── App.swift                    # @main, AppDelegate(창 닫아도 상주), Page enum, 사이드바, MenuBarExtra
├── DesignSystem.swift           # HIG 프리미티브 — glassPanel·PageHeader·ListRow·SectionCard 등
├── PollingStore.swift           # PollingStore<Value> 폴링 + runCLI 헬퍼
├── TrayMenu.swift               # 메뉴바 메뉴 콘텐츠 + TrayStore(5초 폴링 스냅샷)
├── OnboardingView.swift         # Welcome → Container Check → Ready 3단계
├── ProjectsView.swift           # 프로젝트 목록·카드 + ProjectConsole(up/stop 진행 로그 시트)
├── ProjectDetailView.swift      # 프로젝트 상세 — 서비스 목록·설정·공유 네트워크/볼륨
├── ServiceEditSheet.swift       # 서비스 추가·편집 폼 (General/Runtime/Ports·Volumes/Environment)
├── EnvironmentView.swift        # 글로벌 환경변수 프로파일·변수 테이블·dotenv 임포트·Infisical
├── ContainersView.swift         # 컨테이너 목록(프로젝트 그룹핑, All/Running/Stopped, prune)
├── ContainerInspectView.swift   # Overview/Environment/Mounts/Network/Raw 5탭 인스펙터
├── ContainerLogsView.swift      # logs -f 스트림 → 링버퍼 렌더 + ANSI CSI 제거
├── ImagesView.swift             # 이미지 목록 + Pull 시트 + delete/prune
├── VolumesView.swift            # 볼륨 목록 + 생성 시트 + delete/prune
├── NetworksView.swift           # 네트워크 목록 + 생성 시트 + delete/prune
├── DomainsView.swift            # 내장 DNS 도메인 목록·추가·삭제
├── RegistriesView.swift         # 로그인된 레지스트리 목록 + 로그인/사인아웃
└── SettingsView.swift           # Resource(읽기 전용)·Terminal·Appearance·버전 섹션

Sources/ContainerKitChecks/main.swift   # 검증 러너 — 픽스처 파싱·암복호·정렬 등 체크
```

## Development Commands

```bash
make            # 사용 가능한 커맨드 목록
make open       # .app 번들 생성 + 실행 (권장 — 실제 배포 형태와 동일)
make run        # 개발용 실행 (터미널에 붙어서 뜬다, Ctrl-C 종료)
make build      # 디버그 빌드 (경고 0이 기준)
make check      # 순수 로직 체크 (프로세스·파일 IO 없음)
make check-live # 실제 container CLI 호출 + 이 머신의 projects.json 디코딩까지
make smoke      # 온보딩 화면·창 닫기 상주 정책 스모크
make dmg        # 배포용 DMG
make clean
```

`swift test`는 쓰지 않는다(위 Tech Stack 참고). 검증은 `make check` / `make check-live`다.

## Architecture Notes

- **IPC 계층이 없다.** SwiftUI 뷰가 `ContainerKit`을 직접 호출하고, `ContainerKit`이 `container` 서브프로세스를 실행한다. 이전 Tauri 구현의 `commands/*.rs` ↔ `invoke()` 왕복은 전부 사라졌다
- `ContainerCLI.binaryPath`가 `/opt/homebrew/bin` → `/usr/local/bin` → `/usr/bin` 순으로 바이너리를 해석한다. `ContainerCLI.extendedPATH`는 .app 번들이 받는 최소 PATH를 보강한다 — **"터미널에선 되는데 앱에선 안 된다"의 원인이 대부분 여기**이므로, 새 외부 프로세스를 띄울 때도 이 PATH를 쓸 것
- Apple Container는 컨테이너별 경량 VM + XPC 데몬 구조다 (Docker 소켓 없음)
- **폴링**: `PollingStore<Value>`가 블로킹 CLI 호출을 `Task.detached`로 돌려 메인 액터에 게시한다. 뷰의 `.task { await store.run() }`로 시작하고 뷰가 사라지면 취소로 멈춘다. mutation 후에는 `refresh()`로 즉시 재조회. 단발 mutation은 `runCLI`로 감싸 에러를 UI에 띄운다
- **편집 화면에서는 상태만 폴링한다.** `ProjectDetailView`가 그 예 — 프로젝트 파일까지 폴링하면 편집 중인 폼을 덮어써 입력이 사라진다. 파일은 진입 시 1회 + 명시적 Refresh/저장 후에만 다시 읽는다
- **줄 스트리밍은 `lineStream`(GCD `readabilityHandler`)만 쓴다.** `FileHandle.bytes.lines`는 현재 실행자에서 블로킹 읽기를 해, actor의 직렬 실행자에서 stdout/stderr를 동시에 읽으면 데이터가 안 오는 쪽(보통 stderr)이 실행자를 붙잡아 다른 쪽을 굶긴다 — `container logs -f`가 줄을 쏟는데 0줄로 관측되던 원인. `CLIProcess.runStreaming`이 이 방식으로 두 파이프를 태스크 그룹에서 읽는다
- **팔로우 프로세스 정리**: `logs -f` 같은 자식은 `LiveProcesses.shared`가 추적한다. Foundation `Process`에는 tokio의 `kill_on_drop`이 없으므로, 앱 종료 시점에 `LiveProcesses.shared.terminateAll()`을 반드시 부른다(`AppDelegate`)
- **Liquid Glass는 항상 적용**: `DesignSystem.swift`의 `glassPanel()` — macOS 26 SDK가 있으면 네이티브 `.glassEffect()`, 없으면 `.ultraThinMaterial`, Reduce Transparency면 솔리드. SDK 세대 판정은 `#if canImport(FoundationModels)`(macOS 26 SDK에서 처음 등장). 컴파일러 버전으로 판정하면 swift.org 툴체인 + 구버전 SDK 조합에서 틀린다. 디자인 언어 정본은 **DESIGN.md §11**이고, 아래는 코드로 지켜야 하는 규칙만이다
  - **현재 채택 수준**: glass 표면은 `glassPanel()` 경유 `.glassEffect(in: .rect(cornerRadius:))` **하나뿐**이고, 여기에 클러스터링(`GlassEffectContainer`)이 **한 곳** 붙어 있다(`ServiceEditSheet`의 FormGroup 4개 — `glassCluster` 경유). `glassEffectID`/`Union`/`Transition`·`.interactive()`·`.clear`·`.tint()`·`buttonStyle(.glass/.glassProminent)`·`ConcentricRectangle`·`backgroundExtensionEffect`·`scrollEdgeEffect*`는 **하나도 쓰지 않는다** — 아래 규칙은 그걸 넘어설 때 지켜야 하는 것들이다
  - **glass는 콘텐츠 위에 떠 있는 인터페이스 레이어용이다.** 카드·시트·HUD 툴바처럼 콘텐츠 위에 뜨는 표면에만 쓴다. **콘텐츠 자체(로그 본문·테이블 행·코드 블록)와 큰 배경 면에는 쓰지 않는다** — 윈도우/사이드바 배경은 `NavigationSplitView`·시스템 머티리얼이 이미 처리한다
  - **glass on glass 금지.** glassPanel을 중첩하지 말 것. `SectionCard`는 이미 `glassPanel()`을 내장하므로 그 안의 행을 다시 감싸면 두 겹이 된다
  - **인접한 glass가 둘 이상이면 `GlassEffectContainer`로 묶는다.** 안 묶으면 각 glass가 따로 렌더돼 블렌딩·모핑이 의도대로 나오지 않는다. 직접 `#if`를 쓰지 말고 `DesignSystem.swift`의 **`glassCluster(spacing:)`** 를 쓸 것 — SDK/런타임 이중 게이트가 들어 있고 폴백은 자식을 그대로 반환한다. 현재 채택은 `ServiceEditSheet`의 FormGroup 4개 한 곳뿐이다(페이지 레벨 `SectionCard` 스택은 헤더·20pt 여백으로 분리돼 있어 대상이 아니다)
  - **중첩된 둥근 모서리는 동심(concentric)이어야 한다** — 안쪽 반경 = 바깥 반경 − 안쪽 여백. 손으로 계산하지 말고 `.rect(corners: .concentric)` / `ConcentricRectangle` / `.containerShape(.rect(cornerRadius:))`를 쓴다
  - **탭 가능한 glass에는 `.interactive()`를 준다.** 반대로 정적인 패널에 붙이지 말 것
  - **`.regular`가 기본, `.clear`는 뒤 콘텐츠가 강하게 비쳐야 할 때만** 쓰고 그 경우 텍스트 가독성 보조 레이어를 함께 깐다. `tint`는 장식이 아니라 의미·강조에만 — 남용하면 DESIGN.md의 단일 액센트 색 예산이 무너진다
  - **접근성은 선택이 아니다.** Reduce Transparency 솔리드 폴백은 `GlassPanel`이 이미 처리한다. 모핑(`glassEffectID`/`glassEffectTransition`)을 도입하면 Reduce Motion에서 크로스페이드로 내려가는 분기를 **같은 커밋에** 넣을 것
  - **v15 타깃에서 macOS 26 API를 쓰려면 이중 게이트가 필요하다** — 바깥은 SDK 판정 `#if canImport(FoundationModels)`, 안쪽은 런타임 `#available(macOS 26.0, *)`, 그리고 두 갈래 모두에 폴백 뷰. `#available`만으로는 SDK가 없을 때 **컴파일 자체가 안 된다**. 패턴 원본은 `GlassPanel`이니 새로 쓰지 말고 그대로 복사할 것. CI는 SDK < 26이면 `::warning::`을 내고 폴백으로 빌드된다
- **창을 닫아도 앱이 살아있다**: `AppDelegate`가 종료를 막고 `MenuBarExtra`로 상주한다. 종료는 트레이 Quit만. `make smoke`가 이 정책을 검증한다
- **Container Domains**: 내장 DNS(`container system dns create/delete/list`) 기반 도메인 라우팅. 기본 도메인 지정은 1.0.0에서 불가(아래 Resource Settings와 같은 이유)
- **Environment Management**: 글로벌/프로젝트별 환경변수 프로파일, Infisical 연동, `enc:v1:` AES-GCM 암호화
- **Build Arguments**: 서비스별 `build_args` → `container build --build-arg K=V`. 시크릿은 env_vars와 **같은 `enc:v1:` 포맷**으로 저장되고, compose 익스포트에서는 값이 빠진 채 파일 상단 주석으로만 알린다. compose에서 가져온 값은 secret 정보가 없으므로 **항상 secret=false**다
- **서비스 시크릿은 저장 시점에 암호화된다** — `ProjectCRUD.reconcileServiceSecrets`가 `addService`/`updateService` 양쪽에서 ① 마스크(`••••••••`)로 돌아온 값을 디스크 값으로 복원하고 ② 새로 입력된 평문을 `ensureEncrypted`로 암호화한다. **새 시크릿 필드를 추가하면 이 함수에도 넣을 것** — 실행 경로는 `isEncrypted` 조건부 복호화라 평문이어도 그냥 동작해서 유출이 조용히 지나간다
- **Resource Settings**: `container system property list`(flat TOML) 파싱으로 기본 컨테이너/빌더 CPU/메모리 **읽기 전용** 표시. 1.0.0이 `property get/set`을 제거해 앱에서 값을 바꿀 수 없다 (`SystemProperties.setUnsupported`)
- **Registry Management**: `container registry login/logout/list`. login은 stdin 파이프가 필요해 `ContainerCLI.run`이 아닌 전용 실행기를 쓴다
- **전송 계층은 CLI 서브프로세스다. SDK/XPC로 바꾸지 말 것.** Apple이 `apple/container`의 `ContainerAPIClient`(XPC 직결)와 `apple/containerization`을 SwiftPM 패키지로 공개하고 있고, 우리 환경(CLT-only·ad-hoc 서명)에서 **실제로 빌드·연결되는 것도 실측 확인**됐다. 그럼에도 유지하는 근거와 결정을 뒤집어야 하는 **전환 신호 4개**, 그리고 전환 시의 하이브리드 설계는 **`docs/transport-decision.md`**에 있다. 전환을 검토하려면 그 문서의 신호가 켜졌는지 먼저 확인할 것
- **자동 업데이트는 없다.** 이전 Tauri 구현에도 사실상 없었다(업데이터 플러그인이 등록만 되고 호출되지 않았다). "복원"하지 말 것 — 새로 만드는 기능이다
- **사용자 데이터는 이전 Tauri 앱과 완전 호환**(마이그레이션 없음): `~/Library/Application Support/apple-container-desktop/`의 `projects.json`·`env-store.json`·`app-settings.json` + Keychain(`apple-container-desktop` / `env-encryption-key`). 그래서 **번들 ID `com.boostbrothers.apple-container-desktop`(make-app.sh), 위 디렉토리명, Keychain 서비스명, JSON 키의 snake_case를 바꾸지 말 것** — 바꾸는 순간 기존 사용자의 프로젝트와 시크릿이 사라진다
- CI/CD: GitHub Actions `.github/workflows/release-swift.yml` (macOS aarch64 전용)

## 검증 규칙

- **빌드 경고 0이 기준.** `swift build`가 경고를 뱉으면 고치고 진행한다
- 변경 후 **`make check`를 돌린다.** 로직(파서·정렬·암복호·인자 조립)을 건드렸으면 `Sources/ContainerKitChecks/main.swift`에 체크를 **추가**한다. 픽스처는 실제 CLI 출력을 그대로 붙인다
- CLI 호출 경로·스트리밍·저장 파일을 건드렸으면 가능하면 **`make check-live`**도 돌린다(실제 `container` 호출 + 이 머신의 실제 저장 파일 디코딩)
- 화면·상주 정책을 건드렸으면 `make open`으로 번들 실행까지 확인한다. 온보딩/창 닫기는 `make smoke`
- Swift 6 strict concurrency: `@unchecked Sendable`을 새로 도입할 때는 왜 안전한지 주석으로 남긴다(기존 `PendingBytes`·`LiveProcesses` 참고)

## Apple Container CLI Reference

기준 버전: **Apple Container 1.0.0 (최소 지원 버전)**. pre-1.0 호환 경로는 이관하지 않았다. 바이너리는 `/opt/homebrew/bin/container` 또는 `/usr/local/bin/container`에서 해석된다 (`ContainerCLI.binaryPath`).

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

- `image` / `volume` / `network` / `registry` / `system property` / `system dns`는 **플러그인**이다. 서비스가 정지된 상태에서 호출하면 `Error: Plugins are unavailable. Start the container system services and retry`를 반환한다 (→ `ContainerCLIError.pluginsUnavailable`)
- 이들 플러그인 서브커맨드는 `--help`가 동작하지 않는다(플러그인 조회 오류). 실제 커맨드는 정상 동작
- `--format json` 스키마가 0.x에서 크게 바뀌었다. 파서 수정 시 `Sources/ContainerKitChecks/main.swift`의 체크(실제 1.0.0 출력 픽스처)를 기준으로 삼을 것
  - `container list`: `status`가 문자열 → 객체(`{state, startedDate, networks}`), `startedDate`는 CFAbsoluteTime → ISO-8601, `publishedPorts[].protocol` → `proto`
  - `image list`: 필드가 `configuration` 아래로 이동, `fullSize` 제거(→ `variants[].size` 합산)
  - `volume list`: 필드가 `configuration` 아래로 이동, `createdAt` → `creationDate`(ISO)
  - `network list`: `config` → `configuration`, `pluginInfo{plugin}` → `plugin`(문자열), `state` 제거(→ `status.ipv4Subnet`)
- `container logs`의 tail 옵션은 `-n`이다. `--tail`은 존재하지 않는다

## Design Guidelines

- **DESIGN.md( @DESIGN.md ) 참고 필수**: UI 컴포넌트 디자인, 색상, 타이포그래피, 레이아웃 등 모든 UI 작업 시 반드시 `DESIGN.md`를 참조할 것
- **Liquid Glass 우선**: 카드·패널·시트 배경은 직접 `Material`을 붙이지 말고 `.glassPanel()`을 쓴다. Reduce Transparency 폴백과 macOS 26 SDK 분기가 그 안에 들어 있다
- **시스템 색만 쓴다**: `Color(nsColor: .windowBackgroundColor)`, `.secondary`, `.tint` 같은 시맨틱 색. 하드코딩 hex는 브랜드 모먼트(온보딩)에서만
- **텍스트는 `.hig*` 폰트로**: `.font(.system(size: 12.5))` 같은 수기 지정 금지

## 공통 컴포넌트 사용 규칙 (HIG 정렬)

`Sources/AppleContainerDesktop/DesignSystem.swift`의 프리미티브는 **DESIGN.md의 HIG 규칙을 코드로 고정한 것**이다. 새 화면·기능은 반드시 여기서 먼저 찾고, 없을 때만 추가한다. 화면 파일에서 `HStack { … }.padding(...).background(.ultraThinMaterial)` 같은 수기 레이아웃을 새로 쓰지 말 것.

### 타이포그래피 (§18.4 macOS Dynamic Type)

`Font` 확장: `.higLargeTitle`(26/semibold) · `.higTitle1`(22) · `.higTitle2`(17) · `.higTitle3`(15) · `.higHeadline`(13/semibold) · `.higBody`(13) · `.higCallout`(12) · `.higSubheadline`(11) · `.higFootnote`(10) · `.higSectionHeader`(11/semibold, 사이드바·섹션 헤더는 `.uppercased()`와 함께).

### 머티리얼 · 레이아웃 · 상태

| 프리미티브 | 형태 | 용도 |
|---|---|---|
| `glassPanel(cornerRadius:)` | `View` 확장 (`GlassPanel` modifier) | 모든 카드·패널 배경. macOS 26 네이티브 glass / `.ultraThinMaterial` / Reduce Transparency 솔리드 3분기 자동 |
| `PageHeader(_:subtitle:actions:)` | View (actions는 `@ViewBuilder`) | 페이지 최상단 타이틀(`.higTitle1`) + 서브타이틀 + 우측 액션. 각 페이지 첫 줄 |
| `SectionCard(header:rows:)` | View (헤더/행 슬롯) | 헤더 + Divider + 행들을 담는 그룹 카드. `glassPanel()` 내장 |
| `ListRow(title:subtitle:leading:badges:actions:)` | View (leading/badges/actions 슬롯) | 컨테이너·이미지·볼륨·네트워크·프로젝트 공용 행 |
| `EmptyState(icon:title:message:)` | View | 데이터 없음. 56pt hierarchical SF Symbol |
| `StatusBadge(state:)` | View | `running`/`stopped`/`paused`/`not_created` 뱃지. 색 + SF Symbol + VoiceOver 라벨 동시 제공(색 의존 금지 규칙 충족) |
| `DestructiveConfirmation` | `Identifiable` 값 (title/message/actionLabel/action) | 삭제·prune 확인. `@State var confirmation: DestructiveConfirmation?`에 담고 `.alert(_:isPresented:)` + `Button(role: .destructive)`로 띄운다. `action`은 `throws`이므로 `runCLI(action, onError:)`로 실행할 것 — 실패를 삼키면 삭제 실패가 성공처럼 보인다 |

### Liquid Glass API (SDK 26.5 컴파일 확인 목록)

`glassPanel()`은 **이 앱의 유일한 glass 진입점**이다. 새 glass 표면이 필요하면 화면 파일에서 `.background(.ultraThinMaterial)`이나 `.glassEffect()`를 직접 부르지 말고, `GlassPanel`(또는 `DesignSystem.swift`의 새 프리미티브)을 **확장**해서 쓴다 — 그래야 Reduce Transparency 폴백과 SDK 이중 게이트가 한 곳에 남는다. glass의 행동 규칙(레이어 전용·중첩 금지·컨테이너·동심 코너·접근성)은 위 **Architecture Notes**의 Liquid Glass 항목에 있다.

아래는 이 저장소 툴체인(SDK 26.5)에서 **컴파일을 직접 확인한 API 전부**다. **여기 없는 API는 없다고 간주할 것**(상상해서 쓰지 말 것). `.macOS(.v15)` 타깃이므로 이 중 무엇을 쓰든 이중 게이트가 필요하다.

| API | 용도 | 현재 사용 |
|---|---|---|
| `.glassEffect()` / `.glassEffect(.regular)` | 기본 glass | |
| `.glassEffect(.clear)` | 뒤 콘텐츠가 강하게 비치는 변형 (가독성 보조 레이어 필요) | |
| `.glassEffect(.identity)` | 효과 없음 — 조건부 분기용 | |
| `.glassEffect(.regular.tint(_:))` | 의미·강조 틴트 | |
| `.glassEffect(.regular.interactive())` | 탭 가능한 glass | |
| `.glassEffect(in: .capsule)` | pill 모양 glass | |
| `.glassEffect(in: .rect(cornerRadius:))` | 둥근 사각 glass | ✓ `GlassPanel` |
| `GlassEffectContainer(spacing:) { … }` | 인접 glass 묶기 (블렌딩·모핑의 전제) | ✓ `glassCluster` → `ServiceEditSheet` |
| `.glassEffectID(_:in:)` (+ `@Namespace`) | 모핑 대상 식별 | |
| `.glassEffectUnion(id:namespace:)` | 여러 glass를 한 덩어리로 병합 | |
| `.glassEffectTransition(.matchedGeometry)` | 모핑 트랜지션 (Reduce Motion 분기 필수) | |
| `.buttonStyle(.glass)` / `.buttonStyle(.glassProminent)` | glass 버튼 | |
| `ConcentricRectangle()` | 동심 코너 도형 | |
| `.glassEffect(in: .rect(corners: .concentric))` | 동심 코너 glass | |
| `.containerShape(.rect(cornerRadius:))` | 자식의 동심 계산 기준 제공 | |
| `.backgroundExtensionEffect()` | 배경을 가장자리 너머로 확장 | |
| `.scrollEdgeEffectStyle(.soft, for: .all)` / `.scrollEdgeEffectHidden(true, for: .all)` | 스크롤 가장자리 효과 | |
| `NSGlassEffectView` | AppKit 경로 | |

### 데이터 흐름 (`PollingStore.swift`)

| 프리미티브 | 용도 |
|---|---|
| `PollingStore<Value>` | 주기 폴링. `init(interval:fetch:)` → 뷰의 `.task { await store.run() }`. `store.value` / `store.errorMessage`를 렌더하고, mutation 후 `await store.refresh()` |
| `runCLI(_:onError:then:)` | 단발 블로킹 호출을 UI 스레드 밖에서 실행. 에러는 `onError`로 화면에 띄우고, 성공 시 `then`에서 `store.refresh()` |

`fetch`/`work` 클로저 안은 `Task.detached`에서 돌므로 **블로킹 CLI·파일 IO를 그대로 써도 된다.** 반대로 그 안에서 메인 액터 상태를 만지지 말 것.

### 의도적으로 없는 것 (직접 만들지 말 것)

시트·확인창·오버플로우 메뉴·툴팁·세그먼트 컨트롤 프리미티브는 **없다.** SwiftUI 기본이 HIG 그대로 동작하기 때문이다 — `.sheet`, `.alert`, `Menu`(+ `Button(role: .destructive)`), `.help("…")`, `Picker(.segmented)`, `NavigationSplitView`. 포커스 링·hover·Reduce Motion도 기본 컨트롤이 처리한다. 커스텀 드롭다운/시트를 새로 구현하는 것은 회귀다.

### 반드시 지킬 규칙

1. **수기 반복 금지** — 행 마크업은 `ListRow`, 그룹 카드는 `SectionCard`, 배경은 `glassPanel()`
2. **아이콘 전용 버튼엔 `.help()` + `.accessibilityLabel()` 필수**
3. **파괴적 액션(삭제·prune)은 항상 `DestructiveConfirmation` 경유** — 확인 없이 실행 금지, 에러는 삼키지 말고 표시
4. **폴링 주기는 현행 관례를 따를 것** — 라이브 상태(컨테이너·프로젝트 목록) 3초, 상세/DNS 5초, 이미지·볼륨·네트워크·레지스트리 10초, 파일 기반 설정·환경변수 60초. 새 주기를 임의로 만들지 말 것
5. **새 페이지 추가 시 `App.swift` 네 곳 동기화** — `Page` enum case + `symbol` + 섹션 배열(`workspace`/`objects`/`system`) + `detailView` 스위치. 카운트 뱃지가 필요하면 `SidebarStore.refresh()`에도 추가
6. **컴포넌트 확장은 슬롯 추가로** — 기존 프리미티브를 직접 고치기보다 `@ViewBuilder` 슬롯이나 기본값 있는 파라미터를 더해 기존 사용처에 영향 없게 할 것
7. **`ContainerKit`에 SwiftUI를 import하지 말 것** — 로직 계층은 UI 무관해야 `ContainerKitChecks`로 검증된다

## Release Process

1. `VERSION` 갱신 (`.app`/DMG 버전의 단일 출처)
2. 태그: `git tag v0.x.x && git push origin v0.x.x`
3. `.github/workflows/release-swift.yml`이 arm64 러너에서 `swift build -c release` → `swift run ContainerKitChecks` → `scripts/make-dmg.sh`로 `Apple.Container.Desktop_<version>_aarch64.dmg` 생성
4. 릴리스가 없으면 **draft**로 만들고 DMG를 업로드한다. **공개(publish)는 사람이 한다**
5. 워크플로는 `macos-latest`를 의도적으로 쓴다 — 러너를 구버전(예: `macos-15`)으로 고정하면 macOS 26 SDK가 없어 네이티브 Liquid Glass가 `.ultraThinMaterial` 폴백으로 조용히 내려간다(워크플로가 SDK < 26이면 경고를 띄운다)
6. `workflow_dispatch`의 `tag` 입력으로 수동 릴리스도 가능

배포는 **arm64(aarch64) 전용**이고, `latest.json` 같은 업데이터 산출물은 없다(자동 업데이트 미지원).

## Signing

- 서명은 **ad-hoc**(`codesign --sign -`, `scripts/make-app.sh`)이다. Developer ID 서명·notarization이 없어 Gatekeeper를 통과하지 못한다
- 그래서 `install.sh`가 설치 후 `xattr -rd com.apple.quarantine`으로 quarantine 속성을 제거한다. 이전 Tauri 배포도 동일했다
- 서명 관련 GitHub Secret은 필요 없다. 업데이터 서명 키(minisign)도 쓰지 않는다
