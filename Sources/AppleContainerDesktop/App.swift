import SwiftUI
import ContainerKit

/// 창을 닫아도 앱이 살아남게 한다 — Tauri 버전과 동일한 트레이 상주 정책
/// (lib.rs의 `CloseRequested` → hide + prevent_close). 종료는 트레이 Quit으로만.
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ app: NSApplication) -> Bool { false }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // --smoke-close-window: 스모크 검증용. 창을 닫아도 앱이 살아남는지(트레이 상주)
        // 확인하려면 창을 실제로 닫아야 하는데, UI 자동화는 접근성 권한이 필요하다.
        guard CommandLine.arguments.contains("--smoke-close-window") else { return }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(3))
            NSApp.windows.first { $0.canBecomeMain }?.performClose(nil)
        }
    }
}

@main
struct AppleContainerDesktopApp: App {
    static let mainWindowID = "main"

    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup(id: Self.mainWindowID) {
            RootView()
                .frame(minWidth: 1024, minHeight: 640) // §10.4 최소 크기
                // 종료 시 `container logs -f` 등 팔로우 자식이 고아로 남지 않게 정리한다.
                .onReceive(NotificationCenter.default.publisher(
                    for: NSApplication.willTerminateNotification)) { _ in
                    LiveProcesses.shared.terminateAll()
                }
        }
        .windowStyle(.hiddenTitleBar) // §10.2 unified titlebar
        .defaultSize(width: 1200, height: 760)

        // §20.1 메뉴바 상주 — 창을 닫아도 주요 액션에 접근 가능.
        MenuBarExtra("Apple Container Desktop", systemImage: "shippingbox") {
            TrayMenuContent()
        }
    }
}

/// 온보딩 게이트 — app-settings.json 부재가 곧 "온보딩 필요"다(Tauri와 동일 규약).
/// 파일 IO는 블로킹이므로 메인 액터 밖에서 판정한다.
struct RootView: View {
    @State private var needsOnboarding: Bool?

    var body: some View {
        switch needsOnboarding {
        case nil:
            // 판정 전 한 프레임 — 온보딩과 본 화면이 번갈아 깜빡이지 않게 빈 화면을 둔다.
            Color.clear
                .task {
                    // --force-onboarding: 스모크 검증용. 온보딩은 설정 파일이 없을 때만
                    // 뜨므로, 파일이 있는 머신에서 이 화면을 확인할 방법이 필요하다.
                    if CommandLine.arguments.contains("--force-onboarding") {
                        needsOnboarding = true
                        return
                    }
                    needsOnboarding = await Task.detached { OnboardingService.isNeeded() }.value
                }
        case true:
            OnboardingView { needsOnboarding = false }
        case false:
            ContentView()
        }
    }
}

/// 사이드바 네비게이션 (기존 앱 Page 타입 대응, §22.1 3섹션 구조).
enum Page: String, CaseIterable, Identifiable {
    case projects = "Projects"
    case environment = "Environment"
    case containers = "Containers"
    case images = "Images"
    case volumes = "Volumes"
    case networks = "Networks"
    case domains = "Domains"
    case registries = "Registries"
    case settings = "Settings"

    var id: String { rawValue }

    /// §16.3 프로젝트 심볼 어휘.
    var symbol: String {
        switch self {
        case .projects: "folder"
        case .environment: "key"
        case .containers: "shippingbox"
        case .images: "square.stack.3d.down.right"
        case .volumes: "externaldrive"
        case .networks: "network"
        case .domains: "globe"
        case .registries: "tray.full"
        case .settings: "gearshape"
        }
    }

    static let workspace: [Page] = [.projects, .environment]
    static let objects: [Page] = [.containers, .images, .volumes, .networks]
    static let system: [Page] = [.settings, .domains, .registries]
}

/// 사이드바 카운트 뱃지 + 데몬 상태 (Sidebar 상시 폴링 대응).
/// ponytail: React Query는 3/5/10s 혼합이었지만 사이드바 집계는 5s 단일 주기로 통일.
@MainActor
@Observable
final class SidebarStore {
    private(set) var systemStatus = SystemStatus(running: false, version: "")
    private(set) var counts: [Page: Int] = [:]

    func run() async {
        while !Task.isCancelled {
            await refresh()
            try? await Task.sleep(for: .seconds(5))
        }
    }

    func refresh() async {
        let snapshot = await Task.detached { () -> (SystemStatus, [Page: Int]) in
            let status = ContainerSystem.status()
            var counts: [Page: Int] = [:]
            counts[.containers] = (try? Container.list().count) ?? 0
            counts[.projects] = (try? ProjectStore.load().count) ?? 0
            // 플러그인 서브커맨드는 서비스 정지 시 에러 → 0으로 표시
            counts[.images] = (try? Image.list().count) ?? 0
            counts[.volumes] = (try? Volume.list().count) ?? 0
            counts[.networks] = (try? Network.list().count) ?? 0
            return (status, counts)
        }.value
        systemStatus = snapshot.0
        counts = snapshot.1
    }
}

struct ContentView: View {
    @State private var selection: Page? = .containers
    @State private var sidebar = SidebarStore()
    /// SettingsView의 Appearance 섹션이 쓰는 키·값 계약("light"/"dark"/"system").
    @AppStorage("apple-container-desktop-theme") private var theme = "system"

    private var colorScheme: ColorScheme? {
        switch theme {
        case "light": .light
        case "dark": .dark
        default: nil // system
        }
    }

    var body: some View {
        splitView.preferredColorScheme(colorScheme)
    }

    private var splitView: some View {
        NavigationSplitView {
            List(selection: $selection) {
                sidebarSection("Workspace", pages: Page.workspace)
                sidebarSection("Objects", pages: Page.objects)
                sidebarSection("System", pages: Page.system)
            }
            .navigationSplitViewColumnWidth(min: 180, ideal: 220, max: 320)
            .safeAreaInset(edge: .bottom) { DaemonStatusPill(store: sidebar) }
            .task { await sidebar.run() }
        } detail: {
            detailView
                .navigationTitle(selection?.rawValue ?? "")
        }
    }

    @ViewBuilder
    private var detailView: some View {
        switch selection {
        case .projects:
            ProjectsView()
        case .environment:
            EnvironmentView()
        case .containers:
            ContainersView()
        case .images:
            ImagesView()
        case .volumes:
            VolumesView()
        case .networks:
            NetworksView()
        case .domains:
            DomainsView()
        case .registries:
            RegistriesView()
        case .settings:
            SettingsView()
        default:
            EmptyState(
                icon: selection?.symbol ?? "hammer",
                title: selection?.rawValue ?? "",
                message: "Swift 이관 진행 중")
        }
    }

    private func sidebarSection(_ title: String, pages: [Page]) -> some View {
        Section {
            ForEach(pages) { page in
                Label(page.rawValue, systemImage: page.symbol)
                    .font(.higBody)
                    .badge(sidebar.counts[page] ?? 0)
                    .tag(page)
            }
        } header: {
            Text(title.uppercased())
                .font(.higSectionHeader)
                .foregroundStyle(.secondary)
        }
    }
}

/// 사이드바 하단 데몬 상태 pill + start/restart (§20.1의 인앱 대응).
struct DaemonStatusPill: View {
    let store: SidebarStore
    @State private var busy = false
    @State private var errorMessage: String?

    var body: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(store.systemStatus.running ? Color.green : Color.secondary)
                .frame(width: 8, height: 8)
            VStack(alignment: .leading, spacing: 0) {
                Text(store.systemStatus.running ? "Running" : "Stopped")
                    .font(.higSubheadline)
                Text(store.systemStatus.version.isEmpty ? "Apple Container" : "v\(store.systemStatus.version)")
                    .font(.higFootnote)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if busy {
                ProgressView().controlSize(.small)
            } else if store.systemStatus.running {
                Button {
                    runSystemAction { try ContainerSystem.restart() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.borderless)
                .help("Restart container system") // 아이콘 전용 버튼 Tooltip 필수
                .accessibilityLabel("Restart container system")
            } else {
                Button {
                    runSystemAction { try ContainerSystem.start() }
                } label: {
                    Image(systemName: "play.fill")
                }
                .buttonStyle(.borderless)
                .help("Start container system")
                .accessibilityLabel("Start container system")
            }
        }
        .padding(10)
        .glassPanel(cornerRadius: 8)
        .padding(10)
        .alert("Container system", isPresented: .init(
            get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private func runSystemAction(_ work: @escaping @Sendable () throws -> Void) {
        busy = true
        runCLI(work, onError: { errorMessage = $0; busy = false }) {
            await store.refresh()
            busy = false
        }
    }
}
