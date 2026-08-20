# Apple Container Desktop

[한국어](./README.ko.md)

A lightweight desktop GUI for [Apple Container](https://github.com/apple/container) — manage your Linux containers, images, volumes, and networks from a native macOS app.

Built with **Swift 6** + **SwiftUI**.

## Features

- **Container Management** — View, start, stop, restart, and remove containers, with filtering by state, prune, "Open Terminal" (`container exec` in your configured terminal and shell), and copy ID
- **Container Inspect** — Five tabs (Overview / Environment / Mounts / Network / Raw) with live stats on the Overview tab (CPU, memory, network and block I/O, PIDs)
- **Logs** — Live log streaming with Follow / Pause, text filter, clear, copy, and export to file
- **Project Management** — Multi-service projects (image or Dockerfile per service) with Up / Stop / Rebuild, dependency ordering, host init commands, env bindings, and `docker-compose.yml` import / export
- **Image Management** — List, pull (with streamed pull output), remove, and prune OCI images
- **Volume Management** — List, create, remove, and prune volumes
- **Network Management** — List, create, remove, and prune networks (macOS 26+)
- **Container Domains** — Apple Container built-in DNS integration for automatic `{name}.{domain}` routing. The default domain is shown read-only — Apple Container 1.0.0 removed `system property set`
- **Environment Management** — Global environment variable profiles with `.env` import / export, Infisical secret manager integration, and AES-GCM encryption for secret values (key stored in the macOS Keychain)
- **Resource Settings** — Default container and builder CPU/memory read from `container system property list`, shown alongside host capacity. Read-only for the same 1.0.0 reason
- **Registry Management** — Registry sign-in / sign-out, plus the configured default registry (read-only)
- **Menu Bar Extra** — Container service Start / Stop / Restart, the container list with per-container Start / Stop / Restart / Remove, and Show Window. Closing the window keeps the app running in the menu bar
- **Live Status** — Container service status and object counts in the sidebar, refreshed every 5 seconds
- **Onboarding** — Three-step guided setup (Welcome → Apple Container check → Ready) with a sidebar guide
- **Liquid Glass Surfaces** — Panel backgrounds use the native `.glassEffect()` on macOS 26, `.ultraThinMaterial` vibrancy on older versions, and a solid fill when Reduce Transparency is on. Glass is applied to panel surfaces today, not adopted as a full design language

## Screenshots

> Coming soon

## Installation

### Prerequisites

- macOS 15 or newer — macOS 26 recommended. On macOS 26 the panel surfaces render with native Liquid Glass and network management is available; on macOS 15 the surfaces fall back to vibrancy materials and the Networks screen has nothing to manage (Apple Container needs macOS 26 for networks)
- Apple Silicon Mac (arm64 only)
- [Apple Container](https://github.com/apple/container) **1.0.0 or newer** installed (resolved from `/opt/homebrew/bin`, `/usr/local/bin`, or `/usr/bin`)

### Quick Install (Recommended)

```bash
curl -fsSL https://raw.githubusercontent.com/boostbrothers/apple-container-desktop/main/install.sh | sh
```

To install the latest beta version:

```bash
curl -fsSL https://raw.githubusercontent.com/boostbrothers/apple-container-desktop/main/install.sh | sh -s -- --beta
```

The installer downloads the latest release from GitHub, mounts the DMG, installs the app to `/Applications`, and removes the quarantine attribute for you.

### Download from GitHub Releases

Alternatively, download the DMG from the [Releases](https://github.com/boostbrothers/apple-container-desktop/releases) page.

| Platform | File |
|----------|------|
| macOS (Apple Silicon) | `Apple.Container.Desktop_x.x.x_aarch64.dmg` |

**Gatekeeper**: the app is signed ad-hoc, not with a Developer ID, and it is not notarized. A manual install is therefore blocked on first launch with "cannot be opened because the developer cannot be verified." Remove the quarantine attribute after copying the app to `/Applications`:

```bash
xattr -rd com.apple.quarantine "/Applications/Apple Container Desktop.app"
```

The `install.sh` route does this automatically, which is why it is the recommended path.

### Upgrading from the previous Tauri build

Nothing to migrate. Projects, environment profiles, and app settings live in
`~/Library/Application Support/apple-container-desktop/`, and the encryption key stays in the Keychain — the Swift app uses the same files and Keychain entry unchanged.

## Development

```bash
# Clone the repository
git clone https://github.com/boostbrothers/apple-container-desktop.git
cd apple-container-desktop

make            # list every available target

make open       # build a .app bundle and launch it (recommended)
make run        # run attached to the terminal (Ctrl-C to quit)
make check      # logic checks — no process or file IO
make check-live # checks plus real container CLI calls and your own projects.json
make dmg        # build Apple.Container.Desktop_<VERSION>_aarch64.dmg
make smoke      # onboarding screen and close-window-keeps-running policy
```

Verification runs as an executable (`make check` → `swift run ContainerKitChecks`) instead of `swift test`, because Command Line Tools ships no XCTest module.

### Development Prerequisites

- Swift 6 toolchain — Xcode Command Line Tools is enough (`xcode-select --install`); no `.xcodeproj` and no `xcodebuild`
- macOS 26 SDK **only if you want to build the native Liquid Glass path**. `.glassEffect()` needs that SDK to compile at all, so the source checks the SDK generation at compile time and falls back on its own: with an older SDK `swift build` still succeeds and the glass surfaces compile down to `.ultraThinMaterial` — silently, no error. `.github/workflows/release-swift.yml` prints a `::warning::` when it builds that way, so check the log if a release build looks flat
- [Apple Container](https://github.com/apple/container) 1.0.0+ installed

## Tech Stack

| Layer | Technology |
|-------|-----------|
| Language | Swift 6 |
| UI | SwiftUI (deployment target macOS 15) |
| Build | Swift Package Manager + `make` |
| Dependencies | [Yams](https://github.com/jpsim/Yams) — the only one, for compose YAML |
| Theme | Panel surfaces via `.glassEffect()` (macOS 26 SDK + macOS 26 runtime), `.ultraThinMaterial` otherwise, solid under Reduce Transparency |
| Encryption | AES-GCM (CryptoKit) with the key in the macOS Keychain |
| Container Runtime | Apple Container CLI (`container`) |

## Architecture

```
Package.swift               # SwiftPM manifest (3 targets, Yams)
Makefile                    # run / build / check / dmg targets
VERSION                     # version used by the .app bundle and DMG name

Sources/ContainerKit/       # CLI execution, parsing, domain logic (UI-free)
├── ContainerCLI.swift          # container binary resolution + process execution
├── ContainerSystem.swift       # service status / start / stop / restart
├── ContainerList.swift         # container list, lifecycle actions
├── ContainerInspect.swift      # inspect payload
├── ContainerStatsInfo.swift    # container stats
├── ContainerLogStreamer.swift  # log follow + child process cleanup
├── ImageList.swift             # image list, remove, prune
├── VolumeList.swift            # volume operations
├── NetworkList.swift           # network operations
├── SystemProperties.swift      # container system property list (read-only)
├── SystemServices.swift        # DNS, registry, resources, app settings, onboarding
├── ProjectStore.swift          # projects.json persistence
├── ProjectModels.swift         # Project / Service / env binding models
├── ProjectCRUD.swift           # project and service editing
├── ProjectOrchestrator.swift   # up / stop / rebuild orchestration
├── ProjectRunner.swift         # per-service run + topological ordering
├── ProjectStatus.swift         # project container status aggregation
├── ComposeIO.swift             # docker-compose.yml import / export
├── EnvStore.swift              # global env profiles
├── EnvStoreCRUD.swift          # env editing, dotenv, Infisical
├── EnvCrypto.swift             # AES-GCM + Keychain
├── TerminalLauncher.swift      # open a terminal attached to a container
├── ProcessStream.swift         # child stdout/stderr line streaming
├── LineStream.swift            # line-buffered pipe reader
└── Format.swift                # byte and duration formatting

Sources/AppleContainerDesktop/  # SwiftUI app
├── App.swift                   # scenes, sidebar navigation, onboarding gate
├── DesignSystem.swift          # HIG fonts, glassPanel, PageHeader, EmptyState,
│                               # SectionCard, ListRow, StatusBadge, confirmations
├── PollingStore.swift          # polling store + runCLI helper
├── ProjectsView.swift          # project list, add project, run console
├── ProjectDetailView.swift     # services, settings, compose import/export
├── ServiceEditSheet.swift      # service editor
├── EnvironmentView.swift       # env profiles, dotenv, Infisical
├── ContainersView.swift        # container list and actions
├── ContainerInspectView.swift  # 5-tab inspector with live stats
├── ContainerLogsView.swift     # log streaming
├── ImagesView.swift            # images and pull sheet
├── VolumesView.swift           # volumes
├── NetworksView.swift          # networks
├── DomainsView.swift           # container DNS domains
├── RegistriesView.swift        # registry sign-in
├── SettingsView.swift          # resources, terminal, version, appearance
├── OnboardingView.swift        # 3-step setup
└── TrayMenu.swift              # menu bar extra

Sources/ContainerKitChecks/  # verification runner (used instead of swift test)
Resources/AppIcon.icns       # app icon
scripts/make-app.sh          # release build → .app bundle (ad-hoc signed)
scripts/make-dmg.sh          # .app → distribution DMG
```

The app talks to Apple Container through CLI subprocess execution: `ContainerKit`
runs commands like `container system status` or `container list --format json`,
parses the output into Swift models, and SwiftUI views render them — no IPC
bridge, no background daemon of our own. Apple Container itself uses a
per-container lightweight VM architecture with XPC-based communication.

Releases are built by `.github/workflows/release-swift.yml` on `v*` tags: release
build, logic checks, DMG, upload to the GitHub release.

## License

MIT
