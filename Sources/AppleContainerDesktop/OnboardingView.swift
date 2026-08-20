import AppKit
import SwiftUI
import ContainerKit

/// 온보딩 (기존 components/onboarding 대응): Welcome → Container Check → Ready 3단계.
/// 루트에서 `OnboardingService.isNeeded()`로 분기해 띄운다 (라우팅은 호출부 책임).
///
/// ponytail: React 버전의 단계 전환 애니메이션(300ms enter/active/exit)과 dot
/// 인디케이터는 뺐다 — "Step n of 3" 텍스트가 VoiceOver로도 읽히고 색 의존이 없다.
struct OnboardingView: View {
    /// 온보딩 종료 신호. 성공/실패 무관하게 **정확히 한 번** 호출된다.
    let onComplete: () -> Void

    @State private var step = 0
    @State private var completing = false
    @State private var completeError: String?

    private static let lastStep = 2

    var body: some View {
        VStack(spacing: 24) {
            Spacer(minLength: 0)

            switch step {
            case 0: WelcomeStep()
            case 1: ContainerCheckStep()
            default: ReadyStep()
            }

            Spacer(minLength: 0)
            footer
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.vertical, 24)
        // complete() 실패 시에도 사용자를 온보딩에 가두지 않는다. 마커 파일이 없으니
        // `OnboardingService.isNeeded()`는 다음 실행에서 다시 true — onboarding.rs 규약대로다.
        .alert("Could not save setup state", isPresented: .init(
            get: { completeError != nil }, set: { if !$0 { completeError = nil } })
        ) {
            Button("Continue Anyway", role: .cancel) { onComplete() }
        } message: {
            Text(completeError ?? "")
        }
    }

    private var footer: some View {
        HStack(spacing: 12) {
            Button("Back") { step -= 1 }
                .disabled(step == 0 || completing)

            Spacer()
            Text("Step \(step + 1) of \(Self.lastStep + 1)")
                .font(.higSubheadline)
                .foregroundStyle(.secondary)
            Spacer()

            // 설치 여부로 Continue를 막지 않는다 — CLI가 없어도 앱은 열려야 한다.
            if step < Self.lastStep {
                Button("Continue") { step += 1 }
                    .keyboardShortcut(.defaultAction)
                    .controlSize(.large)
            } else {
                Button(completing ? "Finishing…" : "Get Started") { finish() }
                    .keyboardShortcut(.defaultAction)
                    .controlSize(.large)
                    .disabled(completing)
            }
        }
        .padding(.horizontal, 20)
    }

    private func finish() {
        completing = true
        runCLI(
            { try OnboardingService.complete() },
            onError: {
                completing = false
                completeError = $0 // alert의 Continue Anyway가 onComplete를 호출한다.
            }
        ) {
            onComplete()
        }
    }
}

// MARK: - Hero

/// §22.5 브랜드 모먼트 — 히어로 타입 스케일(.higLargeTitle)을 가진 프리미티브가
/// 없어 이 파일에만 둔다. 폰트는 기존 HIG 유틸 조합이고 수기 픽셀 지정은 없다.
/// 심볼 크기 56pt와 hierarchical 렌더링은 `EmptyState`와 동일 규칙(§16.2).
private struct OnboardingHero<Detail: View>: View {
    let icon: String
    let title: String
    let message: String
    @ViewBuilder var detail: Detail

    init(
        icon: String,
        title: String,
        message: String,
        @ViewBuilder detail: () -> Detail = { EmptyView() }
    ) {
        self.icon = icon
        self.title = title
        self.message = message
        self.detail = detail()
    }

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: icon)
                .font(.system(size: 56))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(.tertiary)
            VStack(spacing: 6) {
                Text(title)
                    .font(.higLargeTitle)
                    .multilineTextAlignment(.center)
                Text(message)
                    .font(.higBody)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: 460)
            detail
        }
        .padding(.horizontal, 20)
    }
}

/// 온보딩 카드 폭 — 히어로 텍스트와 균형을 맞춘 고정 상한.
private let onboardingCardWidth: CGFloat = 520

// MARK: - Step 1. Welcome

private struct WelcomeStep: View {
    var body: some View {
        OnboardingHero(
            icon: "shippingbox",
            title: "Welcome to Apple Container Desktop",
            message: "A native macOS app for the Apple Container runtime — "
                + "run containers, browse images, and manage volumes, networks, and domains.")
    }
}

// MARK: - Step 2. Container Check

/// 설치 여부 · 버전 · 서비스 상태 한 번에 담는 스냅샷.
private struct ContainerInstallState: Sendable {
    let installed: Bool
    let path: String
    let version: String
    let serviceRunning: Bool
}

/// 블로킹 파일 IO(FileManager) + CLI 호출 — PollingStore가 detached로 실행한다.
private func probeContainerInstall() -> ContainerInstallState {
    let install = OnboardingService.containerInstalled()
    guard install.installed else {
        return ContainerInstallState(installed: false, path: "", version: "", serviceRunning: false)
    }
    let status = ContainerSystem.status()
    // 서비스가 정지면 `system status`가 non-zero로 끝나 status.version이 비어 온다.
    // `system version`은 플러그인이 아니라 정지 상태에서도 동작하므로 폴백으로 쓴다.
    let version = status.version.isEmpty ? ContainerSystem.version() : status.version
    return ContainerInstallState(
        installed: true,
        path: install.path ?? "",
        version: version,
        serviceRunning: status.running)
}

/// ponytail: 형제 뷰들의 `store.errorMessage` 표시는 뺐다 — probe가 CLI 실패를
/// 전부 삼키고 스냅샷을 돌려주므로 절대 채워지지 않는 죽은 분기다.
private struct ContainerCheckStep: View {
    @State private var store = PollingStore(interval: .seconds(5)) { probeContainerInstall() }
    @State private var starting = false
    @State private var actionError: String?

    var body: some View {
        OnboardingHero(
            icon: "terminal",
            title: "Check Apple Container",
            message: "This app drives the Apple Container CLI. "
                + "Make sure it is installed and its services are running."
        ) {
            card
        }
        .task { await store.run() }
        .alert("Container system", isPresented: .init(
            get: { actionError != nil }, set: { if !$0 { actionError = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(actionError ?? "")
        }
    }

    @ViewBuilder
    private var card: some View {
        if let state = store.value {
            SectionCard {
                HStack {
                    Text(state.installed ? "Installed" : "Not installed").font(.higHeadline)
                    Spacer()
                    Button("Check Again") { Task { await store.refresh() } }
                }
            } rows: {
                if state.installed {
                    installedRows(state)
                } else {
                    missingRow
                }
            }
            .frame(maxWidth: onboardingCardWidth)
        } else {
            ProgressView().controlSize(.small)
        }
    }

    @ViewBuilder
    private func installedRows(_ state: ContainerInstallState) -> some View {
        ListRow(title: "Command-line tool", subtitle: state.path) {
            rowSymbol("terminal")
        } badges: {
            if !state.version.isEmpty {
                Text("v\(state.version)")
                    .font(.higSubheadline)
                    .foregroundStyle(.secondary)
            }
        } actions: {
            copyButton(state.path, label: "Copy path")
        }

        Divider().padding(.leading, 14)

        ListRow(
            title: "Container services",
            subtitle: state.serviceRunning ? "Ready" : "Start the services to manage containers"
        ) {
            rowSymbol("gearshape.2")
        } badges: {
            StatusBadge(state: state.serviceRunning ? "running" : "stopped")
        } actions: {
            if !state.serviceRunning {
                Button(starting ? "Starting…" : "Start") { start() }
                    .disabled(starting)
            }
        }
    }

    private var missingRow: some View {
        ListRow(
            title: "brew install container",
            subtitle: "Run this in Terminal, then choose Check Again."
        ) {
            rowSymbol("exclamationmark.triangle")
        } badges: {
        } actions: {
            copyButton("brew install container", label: "Copy command")
        }
    }

    private func rowSymbol(_ name: String) -> some View {
        Image(systemName: name)
            .font(.system(size: 16))
            .foregroundStyle(.secondary)
    }

    private func copyButton(_ text: String, label: String) -> some View {
        Button {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
        } label: {
            Image(systemName: "doc.on.doc")
        }
        .buttonStyle(.borderless)
        .help(label) // 아이콘 전용 버튼 Tooltip 필수
        .accessibilityLabel(label)
    }

    private func start() {
        starting = true
        runCLI(
            { try ContainerSystem.start() },
            onError: {
                starting = false
                actionError = $0
            }
        ) {
            await store.refresh()
            starting = false
        }
    }
}

// MARK: - Step 3. Ready

/// 사이드바 3섹션(§22.1) 안내 — 실제 라우팅 목록인 `Page`에서 이름을 뽑아
/// 페이지가 늘어도 문구가 어긋나지 않게 한다.
private struct SidebarSectionGuide: Identifiable {
    let id: String
    let icon: String
    let pages: [Page]

    var summary: String { pages.map(\.rawValue).joined(separator: " · ") }
}

private struct ReadyStep: View {
    private static let sections: [SidebarSectionGuide] = [
        SidebarSectionGuide(id: "Workspace", icon: "folder", pages: Page.workspace),
        SidebarSectionGuide(id: "Objects", icon: "shippingbox", pages: Page.objects),
        SidebarSectionGuide(id: "System", icon: "gearshape", pages: Page.system),
    ]

    var body: some View {
        OnboardingHero(
            icon: "sidebar.leading",
            title: "You’re ready",
            message: "Everything lives in the sidebar, grouped into three sections."
        ) {
            SectionCard {
                HStack {
                    Text("Sidebar").font(.higHeadline)
                    Spacer()
                }
            } rows: {
                ForEach(Self.sections) { section in
                    ListRow(title: section.id, subtitle: section.summary) {
                        Image(systemName: section.icon)
                            .font(.system(size: 16))
                            .foregroundStyle(.secondary)
                    } badges: {
                    } actions: {
                    }
                    if section.id != Self.sections.last?.id {
                        Divider().padding(.leading, 14)
                    }
                }
            }
            .frame(maxWidth: onboardingCardWidth)
        }
    }
}
