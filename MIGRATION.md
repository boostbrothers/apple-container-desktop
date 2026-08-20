# Tauri → Swift 이관 계획 (swift-migration 브랜치)

Tauri 2(Rust + React) 앱을 SwiftUI 네이티브 macOS 앱으로 이관한다.
**Apple Container CLI 최소 지원 버전: 1.0.0** — pre-1.0 호환 경로(문자열 `status`,
top-level `networks`, `protocol`/`createdAt`/`config` alias, `fullSize` 폴백)는
Swift 쪽에 이관하지 않는다.

상세 인벤토리(전수 조사 원문): `docs/swift-migration/inventory-*.md`
(cli-layer / ipc-commands / frontend / infra 4종)

## 환경 제약

- 빌드 머신에 **full Xcode 없음(CLT만)** → `.xcodeproj` 불가, **SwiftPM 전용**.
- CLT에는 XCTest/Swift Testing 모듈이 없어 `swift test` 불가 →
  **`swift run ContainerKitChecks`** (assert 기반 체크 러너)로 검증.
  full Xcode 설치 시 `testTarget`으로 승격.
- SwiftUI 링크/빌드는 CLT로 가능함을 확인(스모크 테스트 완료).
- `.app` 번들 패키징(Info.plist, 아이콘, 서명)은 후속 이터레이션에서 스크립트로 조립.

## 타깃 아키텍처 (`swift/` SwiftPM 패키지)

| 타깃 | 역할 |
|---|---|
| `ContainerKit` (라이브러리) | CLI 실행기 + 1.0.0 JSON 파서 + 도메인 모델 + 서비스(프로젝트/env/암호화). UI 무관, 체크 러너로 검증 |
| `AppleContainerDesktop` (실행 파일) | SwiftUI 앱. `NavigationSplitView` 3섹션 사이드바(Workspace/Objects/System) |
| `ContainerKitChecks` (실행 파일) | types.rs 테스트의 실제 1.0.0 출력 픽스처를 그대로 포팅한 체크. exit 0/1 |

## 이관해야 하는 표면 (인벤토리 요약)

- **IPC 커맨드 89개** 중 프론트 미사용 6개(`set_default_registry`, `apply_resource_settings`,
  `project_logs`, `load_dotenv_file`, `run_env_command`, `bulk_import_env`)는 이관 제외.
  Swift에서는 IPC 계층 자체가 사라지고 ContainerKit 서비스 직접 호출로 대체.
- **이벤트 채널 2종**: `container-log-{id}`(로그 라인 스트림),
  `docker-project-log-{id}`(`[done]` / `[error] ` 센티널 프로토콜) →
  `AsyncStream<String>`으로 대체. 센티널 계약은 UI가 소비하므로 재현 필요.
- **화면 12개**: Projects(+상세/마법사), Environment, Containers(+inspect/logs),
  Images, Volumes, Networks, Domains, Registries, Settings 4종(resources 읽기 전용/
  terminal/update/appearance), Onboarding 게이트.
- **폴링 주기(React Query 기준)**: containers·projects 3s / system·dns·stats 5s /
  images·volumes·networks·registry·resources 10s.

## 기존 사용자 데이터 호환 (필수)

| 데이터 | 위치 | Swift 대응 |
|---|---|---|
| `app-settings.json`, `projects.json`, `env-store.json` | `~/Library/Application Support/apple-container-desktop/` | Codable로 **동일 파일 그대로** 읽기/쓰기 (마이그레이션 없음). `app-settings.json` 존재 = 온보딩 완료 마커 |
| 암호화 키 | Keychain generic password: service `apple-container-desktop`, account `env-encryption-key` | Security framework로 동일 항목 재사용 |
| secret 암호문 | `enc:v1:` + base64(nonce ‖ ciphertext ‖ tag), AES-256-GCM | CryptoKit `AES.GCM.SealedBox(combined:)` 로 그대로 복호화. 접두사 없는 값은 평문 passthrough |

## 페이즈 계획

- **Phase 0 — 스캐폴드** ✅ (이번 커밋): 패키지 3타깃, CLI 실행기, `container list`
  파서 + 픽스처 체크 13개 통과, 앱 셸(사이드바 + Containers 목록).
- **Phase 1 — ContainerKit 코어** ✅ (`container run`만 Phase 2로 이동):
  - [x] image/volume/network list 파서 (types.rs 픽스처 포팅)
  - [x] system status/version (`system status` non-zero = 정지 판정 유지)
  - [x] `system property list`(TOML) 읽기 전용 파서 + `setUnsupported` 문구
  - [x] container start/stop/restart(stop+start)/remove(-f)/prune,
        image delete/prune(-a), volume create/delete/prune, network create/delete/prune
  - [x] inspect — 실제 1.0.0 출력을 이 머신에서 채취해 픽스처화(정지 컨테이너).
        1.0.0은 `workingDirectory`·`user.raw.userString`을 사용, `cwd`/문자열 user는 미이관
  - [x] stats — 정지 컨테이너의 `[]` → emptyResult 에러 경로는 실제 출력으로 검증.
        happy-path 필드명(memoryUsageBytes 등)은 Rust 코드 기준 — **실행 중 컨테이너
        확보 시 실제 출력으로 재검증할 것** (체크는 포매터 규칙 검증)
  - 체크 러너 64개 통과
  - [→ Phase 2] `container run` (인자 조합이 프로젝트 실행과 얽힘)
- **Phase 2 — 서비스 계층** (진행 중):
  - [x] CryptoKit AES-256-GCM (`EnvCrypto`) — `enc:v1:` 포맷·평문 passthrough·이중
        암호화 방지. **Rust aes-gcm이 생성한 실제 암호문을 교차 복호화로 검증**
        (동일 키로 Rust 크레이트 픽스처 생성 → Swift 복호화 성공). Keychain 항목도
        동일 service/account 재사용
  - [x] env-store.json 모델 + load/save (`EnvStore`) — serde snake_case 레이아웃
        그대로, enabled 필터 + key 충돌 후순위 우선 해석, 시크릿 마스킹/복호화
  - [x] projects.json 모델 — `compose_networks`/`compose_volumes` alias 포함 전체
        스키마. **이 머신의 실제 projects.json(프로젝트 4·서비스 9)·env-store.json
        디코딩 성공** (`swift run ContainerKitChecks --real-store`)
  - [x] `container run` 인자 조립 (`ProjectRunner.runArguments` — run_single_service와
        동일 순서) + depends_on 위상 정렬(입력 순서 보존으로 결정적화) + env 바인딩 필터
  - [x] 프로젝트 up/stop/rebuild 오케스트레이션 (`ProjectOrchestrator` actor) —
        init commands, 이미지 빌드/재사용, rm -f 후 run, 이벤트 문구와
        `[done]`/`[error] ` 센티널 계약 유지. emit은 `@Sendable (String) -> Void` 클로저
  - [x] 프로세스 라인 스트리밍 (`CLIProcess.runStreaming` — stdout/stderr 병렬 태스크,
        실제 sh 실행으로 체크) + `runShell`(env_command용)
  - [x] restart 정책 에뮬레이션 (actor 레지스트리 + 5s Task 폴링, 정책 판정 체크)
  - [x] collect_env_args (dotenv → env_command → 프로젝트 env_vars 순, dockerfile
        경로는 복호화 실패 전파·서비스 경로는 경고 후 스킵 — Rust 동작 그대로)
  - [x] 프로젝트/서비스 status 집계 (`ProjectStatusService` — 순수 파싱 함수로 체크)
  - [x] 컨테이너 로그 스트리밍 (`ContainerLogStreamer` actor — `logs -f -n 200`,
        재호출 시 교체, 스트림 취소 시 프로세스 종료 = Rust LOG_CHILDREN/kill_on_drop)
  - [x] 빠른 실행 `run_container` 인자 조립 (`Container.quickRun`)
  - [ ] Infisical 연동 (auto-sync는 현재 경고만 emit), dotenv import UI 커맨드,
        compose import/export (serde_yaml 대응 — Yams 의존성 필요 여부 검토)
  - 미이관 노트: load_projects의 레거시 마이그레이션(colima-desktop 복사, 프로젝트
    필드→default 서비스 이관)은 0.3.0이 이미 수행하므로 생략 (project.rs:102-291)
- **Phase 3 — UI** (진행 중, DESIGN.md HIG 규칙 준수):
  - [x] **Liquid Glass 전략 확정**: 이 CLT SDK에서 `.glassEffect()`가
        `#available(macOS 26.0, *)` 가드 하에 컴파일됨(스모크 검증) → 네이티브 glass
        + `.ultraThinMaterial` 폴백 + Reduce Transparency 시 솔리드 (§11.4)
  - [x] 디자인 시스템 프리미티브 (`DesignSystem.swift`): §18.4 타입 스케일,
        GlassPanel, StatusBadge(색+아이콘), PageHeader, EmptyState, SectionCard,
        ListRow, 파괴적 확인 다이얼로그 패턴. 아이콘 버튼 `.help` 툴팁 의무 준수
  - [x] 크롬: hiddenTitleBar + NavigationSplitView(180–320pt 사이드바), 3섹션
        사이드바 + 카운트 뱃지 + 하단 데몬 상태 pill(start/restart), 최소 1024×640
  - [x] 폴링: 범용 `PollingStore`(@Observable, 백그라운드 fetch → 메인 게시).
        containers 3s, 사이드바 집계 5s 단일 주기(원래 3/5/10s 혼합의 단순화)
  - [x] Containers 목록: 프로젝트 그룹핑+Standalone, All/Running/Stopped 세그먼트,
        행 액션(start/stop/restart/copy ID/delete 확인)·컨텍스트 메뉴·prune, 빈 상태
  - [x] 실행 스모크: 빌드된 바이너리 3초 구동 확인 (크래시 없음)
  - [x] Images/Volumes/Networks 목록 (Containers를 본보기로 병렬 생성 후 라우팅 스티칭).
        Images는 Pull 시트(스트리밍 진행 로그), Volumes/Networks는 생성 시트.
        Networks의 `default`는 삭제 비활성 + IPv6 뱃지
  - [x] 파괴적 액션 에러 표시 수정: `DestructiveConfirmation.action`을 throwing으로
        바꿔 삭제/prune 실패가 조용히 삼켜지지 않고 alert로 노출되게 함(4화면 8곳)
  - [x] Container Inspect(탭 5종: Overview·Environment·Mounts·Network·Raw) +
        Logs 뷰(5000줄 링버퍼, Follow/Pause, 필터, Clear/Copy/Export).
        Containers 목록에서 NavigationStack으로 푸시(더블클릭 또는 메뉴)
  - [x] **파이프 읽기 근본 수정**: `FileHandle.bytes.lines`는 현재 실행자에서 블로킹
        읽기를 해, actor 직렬 실행자에서 stdout·stderr를 동시에 읽으면 데이터가 없는
        stderr가 stdout을 굶는다 → **로그 뷰에 라인이 한 줄도 안 나오는 결함**.
        GCD `readabilityHandler` 기반 공용 `lineStream`으로 교체(로그 스트리머 +
        프로젝트 빌드 출력 양쪽 동일 결함이었음). 라이브 스모크로 실측 검증
  - [x] `ContainerLogStreamer` 세대 토큰: 같은 id 재구독 시 이전 스트림의 늦은 stop이
        새 프로세스를 죽이던 버그 수정. `LiveProcesses` + 앱 종료 시 `terminateAll()`로
        `container logs -f` 고아 프로세스 방지(Rust `kill_on_drop` 대응물)
  - [x] Projects 화면(목록 카드 + 서비스별 상태 + Up/Stop/Rebuild + 진행 로그 콘솔 +
        프로젝트 추가 시트). **상세/서비스 편집은 미구현**
  - [x] Domains / Registries / Settings(Resources·Terminal·Version·Appearance) 화면
  - [x] ContainerKit: `ProjectCRUD`(프로젝트·서비스 CRUD, 시크릿 보존),
        `SystemServices`(DNS·Registry·ResourceSettings·AppSettings·Onboarding)
  - [x] Environment 화면(프로파일 CRUD·변수 테이블·시크릿 복호화·dotenv import/export
        ·Infisical 설정/sync/test) + `EnvStoreCRUD`
  - [x] Onboarding 게이트(3단계) — `app-settings.json` 부재로 판정, 루트에서 분기.
        `--force-onboarding` 인자로 스모크 검증 가능
  - [x] 프로젝트 상세/서비스 편집 — `ProjectDetailView`(서비스 목록·프로젝트 설정·
        네트워크/볼륨) + `ServiceEditSheet`(18개 필드, env 바인딩, 시크릿 보존).
        Projects 목록에서 더블클릭 또는 메뉴 Open으로 진입
  - [x] compose import/export — `ComposeIO`(Yams). 프로젝트 상세 오버플로우 메뉴에서
        가져오기(확인 다이얼로그 경유)·내보내기. import→export→재import 왕복 검증
  - **화면·기능 이관 완료**

### 이관 중 발견한 원본(Tauri) 결함

1. **root 셸 인젝션** — `commands/proxy.rs`의 `dns_create`/`dns_delete`는 사용자가 입력한
   도메인을 검증 없이 `osascript -e 'do shell script "container system dns create <도메인>"
   with administrator privileges'` 문자열에 보간한다. `"; rm -rf /` 류가 **root로 실행**될 수
   있다. Swift 포트는 `DNSService.isValidDomain`(`[A-Za-z0-9.-]+`)로 차단 + 체크 5건
2. **시크릿 파괴 가능성** — `update_project`가 Infisical 토큰과 서비스 시크릿을 무조건
   덮어써, 프론트가 마스킹 플레이스홀더(`••••••••`)를 되돌려보내면 암호문이 그 문자열로
   저장된다. Swift 포트는 `preservingSecrets`로 마스크 값을 기존 암호문으로 복원 + 체크 4건

원본 Tauri 앱에도 남아 있는 문제이므로, 이관 완료 전에 `main`에도 고칠지 결정 필요.

  검증 명령: `cd swift && swift build && swift run ContainerKitChecks --live --real-store`
  (`--live`는 실제 CLI 호출·스트림 정리까지 실측, `--real-store`는 사용자 JSON 디코딩)
- **Phase 4 — 인프라** (진행 중):
  - [x] `MenuBarExtra` 트레이 — 상태 라인, 컨테이너 15개 서브메뉴(start/stop/restart/
        remove), 시스템 제어, Quit. 5초 갱신. tray.rs가 삼켰던 에러를 메뉴에 노출
  - [x] `.app` 번들 패키징 — `swift/scripts/make-app.sh` (Info.plist·icns 재사용·
        ad-hoc 서명). **실제 생성·서명·실행 검증 완료** (4.9MB, arm64)
  - [x] DNS 관리자 권한 상승(osascript) — 도메인 검증 가드 포함
  - [x] 터미널 exec — `TerminalLauncher`(iTerm/Warp/기본 분기 재현 + 인젝션 방어).
        Containers 행 메뉴 "Open Terminal"
  - [x] 창 정책 — 창을 닫아도 앱은 트레이에 상주(`applicationShouldTerminateAfter
        LastWindowClosed = false`), 트레이 Show Window로 재열기.
        `--smoke-close-window` 인자로 실측 검증
  - [ ] Sparkle 2 업데이터 + CI appcast(기존 minisign/latest.json 재사용 불가)
  - SPM 원격 의존성 확보 가능 확인(Yams 프로브 성공) → compose(YAML)·Sparkle 도입 가능

### 이관 중 발견한 원본(Tauri) 결함 (계속)

3. **터미널 exec의 AppleScript 보간** — `open_terminal_exec`도 컨테이너 이름·셸 경로를
   검증 없이 AppleScript에 보간한다(#1과 같은 위협군, 단 root는 아님).
   Swift 포트는 허용 문자 집합 검증 + 이스케이프 + 체크 16건
4. **서비스 저장 시 마스킹 값 저장** — `add_service`/`update_service`가 마스킹된
   시크릿을 그대로 저장한다(`update_project`와 같은 문제, #2 참고).
   Swift 포트는 저장 직전 디스크 값으로 복원하고, 짝이 없으면 저장을 거부

### Swift 포트에서 고친 자체 버그

- `ProjectRunner.sortServicesByDependency`: 존재하지 않는 서비스를 가리키는
  `depends_on`(서비스 삭제·개명 후 발생)을 순환 의존성으로 **오보**했다 → 무시하도록 수정

### 남은 알려진 이슈

- 서비스 **개명이 형제의 `depends_on`에 전파되지 않는다**(이름 참조 스키마의 한계).
  id 참조로 바꾸는 스키마 변경이 필요
- 서비스 env 시크릿이 `projects.json`에 평문 저장된다(Rust 원본도 동일 — 회귀 아님).
  글로벌 env 스토어는 암호화되나 프로젝트 서비스 env는 아님
- `ServiceEditSheet.restoringServiceSecrets`가 앱 타깃에 있어 체크 하네스로 검증 불가.
  ContainerKit으로 옮기면 커버 가능(가장 위험한 경로)
  - 배포 제약: ad-hoc 서명은 로컬 실행 전용. 배포엔 Developer ID 서명 +
    hardened runtime + notarization 필요(미검증). universal 바이너리도 미지원(arm64만)
- **Phase 5 — 컷오버** ✅ **완료 (2026-08-20)**
  - Tauri 제거: `src/`(94파일)·`src-tauri/`(50파일 + 12GB 캐시)·npm/vite 자산·
    `release.yml` 삭제 — 31,632줄 감소
  - `swift/{Package.swift,Makefile,VERSION,Sources,Resources,scripts}` → 저장소 루트
    (git mv로 히스토리 보존). `swift/` 디렉토리 소멸
  - CI: `release-swift.yml`이 태그 `v*`를 인수. `install.sh`는 자산명·DMG 내부
    번들명이 유지되어 **수정 불필요**
  - 문서: CLAUDE.md(컴포넌트 규칙 전면 재작성)·README 2종(Gatekeeper 안내 신설)·
    DESIGN.md(웹/Tauri 구현 문장만 SwiftUI로 치환) 갱신
  - 검증: 루트 빌드 경고 0, `make check` 273개·`--live --real-store` 283개 통과,
    `make dmg`(2.4M)·`make open`·`make smoke` 정상

  **정정 (2026-08-20)**: 이전 판에 "Developer ID 서명·notarization이 선행 조건"이라고
  적었는데 **틀렸다**. 실제 v0.3.0 릴리스 산출물을 내려받아 검증한 결과:
  - `tauri.conf.json`에 `bundle.macOS` 키 자체가 없고, `release.yml`에 `APPLE_*`
    시크릿이 **워크플로 히스토리 전체에 단 한 번도** 등장하지 않는다
  - 배포된 `.app`은 `Signature=adhoc`, `TeamIdentifier=not set`, `_CodeSignature` 없음.
    `codesign --verify --deep --strict`·`spctl` 모두 실패 → Gatekeeper 미통과
  - `stapler validate` → 공증 티켓 없음
  - 동작하는 이유는 `install.sh:141`의 `xattr -rd com.apple.quarantine`
  - `TAURI_SIGNING_PRIVATE_KEY`는 minisign **업데이터 아티팩트 서명**이며 코드 서명과 무관

  즉 **서명은 Tauri와 Swift를 가르는 요인이 아니다**(양쪽 다 미서명). Sparkle이 컷오버에
  묶여 있다는 서술도 근거가 약하다 — `tauri-plugin-updater`는 `lib.rs:11`에 등록만 되어
  있고 프론트에서 `check()`를 호출하는 코드가 0건이라 **지금도 인앱 업데이트가 동작하지
  않는다**. 잃는 것은 동작하는 기능이 아니라 minisign+latest.json 인프라다.

  **실제 선행 조건 2개**:
  1. ~~`make-app.sh`의 `src-tauri/` 하드 의존(버전·아이콘)~~ → **해결됨**.
     버전은 `swift/VERSION`, 아이콘은 `swift/Resources/AppIcon.icns`로 자립
  2. Swift 릴리스 산출물·CI (DMG 생성 + 워크플로) — `install.sh:112`가 `*aarch64.dmg`를
     찾으므로 같은 이름 규칙을 유지하면 install.sh는 수정 불필요

  **기능 격차로 인한 블로커는 없다**(코드 대조로 확인). 미이관 IPC 커맨드 12개 중 10개는
  Tauri 앱에서도 도달 불가한 죽은 표면이다(`EnvironmentTab`이 `ProjectDetail.tsx:49`에서
  import만 되고 렌더되지 않는다). 실제 상실은 P1 2건(컨테이너 빠른 실행 폼 —
  `Container.quickRun`은 이미 있고 UI만 없음, Infisical 프로젝트 auto-sync)과
  P2 편의 기능들(로그 ANSI 색·⌘F 순회, 딥링크, inspect 헤더 버튼 등)뿐이다.

  **데이터 호환은 양방향 안전**: Project 29/29·Service 18/18 필드 일치, 경로·Keychain
  동일, Rust의 레거시 마이그레이션이 재발화하지 않음 → 되돌려도 데이터가 깨지지 않는다.

## 실행·검증 커맨드

`swift/Makefile`이 단일 진실 원천이다 (make는 CLT에 포함 — 새 도구 설치 불필요).
`swift/`가 루트로 승격될 때 그대로 따라간다.

```bash
make -C swift            # 사용 가능한 커맨드 목록
make -C swift open       # .app 번들 만들어 실행 (권장)
make -C swift run        # 개발용 — 터미널에 붙어서 실행, Ctrl-C로 종료
make -C swift check      # 순수 로직 체크
make -C swift check-live # 실제 CLI 호출 + 사용자 JSON 디코딩까지
make -C swift smoke      # 온보딩 화면·창 닫기 정책 스모크
make -C swift clean
```

npm 습관용 포워딩(Phase 5에서 package.json과 함께 사라진다):
`npm run app` / `npm run app:dev` / `npm run app:check`

## 이관하며 결정한 개선/변경

- 에러 분류: Rust 실행기는 평문 `Err(String)`뿐이었으나 Swift `ContainerCLIError`는
  `launchFailed` / `pluginsUnavailable`(1.0.0 플러그인 미가용) / `failed`로 분류.
- pre-1.0 호환 제거(위 원칙). types.rs의 `LIST_LEGACY` 픽스처는 미포팅.
- CLI 타임아웃: Rust에는 전무 — Phase 1에서 정책 결정(장시간 커맨드 spawn 계열 제외).

## 보류 (deferred)

- `.app` 번들/서명/배포, Sparkle 채널 구성 (Phase 4)
- Liquid Glass: macOS 26 네이티브 머티리얼로 자연 해소 예정이나 CLT SDK에서의
  glass API 가용성은 Phase 3에서 확인. 폴백은 `NSVisualEffectView`/`.ultraThinMaterial`
- XCTest 승격 (full Xcode 확보 시)
- 트레이 전용 모드에서 SwiftUI `WindowGroup` 수명 관리 (닫기=숨기기 구현 시)
