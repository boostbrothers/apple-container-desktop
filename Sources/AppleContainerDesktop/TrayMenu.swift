import AppKit
import ContainerKit
import Observation
import SwiftUI

/// 트레이 메뉴 데이터 (tray.rs의 `refresh_tray` 대응 — 5초 주기).
///
/// ponytail: MenuBarExtra(.menu)의 콘텐츠 뷰는 메뉴가 열릴 때 재생성될 수 있어
/// `@State`만으로는 닫을 때마다 상태가 날아간다. 프로세스 수명 싱글턴 하나로
/// 마지막 스냅샷을 유지해 메뉴를 열자마자 빈 목록이 보이지 않게 한다.
@MainActor
@Observable
final class TrayStore {
    static let shared = TrayStore()

    private(set) var status = SystemStatus(running: false, version: "")
    private(set) var containers: [Container] = []
    /// 폴링 실패 — 매 갱신마다 덮어쓴다.
    private(set) var pollError: String?
    /// 액션(start/stop/remove…) 실패 — 다음 액션 시작 전까지 유지한다.
    /// 메뉴는 클릭과 동시에 닫혀 alert를 띄울 자리가 없다. 폴링 에러와 분리하지
    /// 않으면 5초 뒤 성공한 폴링이 실패 메시지를 지워 사용자가 놓친다.
    private(set) var actionError: String?

    /// 표시할 마지막 에러 (액션 실패가 우선).
    var errorMessage: String? { actionError ?? pollError }

    /// 뷰의 .task에서 호출 — 메뉴 콘텐츠가 사라지면 함께 멈춘다.
    func run() async {
        while !Task.isCancelled {
            await refresh()
            try? await Task.sleep(for: .seconds(5))
        }
    }

    func refresh() async {
        let snapshot = await Task.detached { () -> (SystemStatus, [Container], String?) in
            let status = ContainerSystem.status()
            guard status.running else { return (status, [], nil) }
            do {
                return (status, try Container.list(), nil)
            } catch {
                return (status, [], String(describing: error))
            }
        }.value
        status = snapshot.0
        containers = snapshot.1
        pollError = snapshot.2
    }

    /// 블로킹 CLI 액션 실행 후 즉시 재조회 (tray.rs 메뉴 이벤트 핸들러 대응).
    func perform(_ work: @escaping @Sendable () throws -> Void) {
        actionError = nil
        runCLI(work, onError: { self.actionError = $0 }) {
            await self.refresh()
        }
    }
}

/// 시스템 트레이 (tray.rs → `MenuBarExtra`). 네이티브 메뉴 스타일이라
/// Button / Divider / Menu / 비활성 Text만 사용한다.
struct TrayMenuContent: View {
    @State private var store = TrayStore.shared
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        // (1) 상태 라인 — .task를 항상 존재하는 첫 항목에 붙여 폴링을 띄운다.
        Text(store.status.running ? "Container: Running" : "Container: Stopped")
            .task { await store.run() }
        if let message = store.errorMessage {
            Text("⚠ \(firstLine(message))")
        }
        Divider()

        // (2) 컨테이너 목록 (서비스 실행 중일 때만, 최대 15개)
        if store.status.running {
            containerSection
            Divider()
        }

        // (3) 시스템 제어
        if store.status.running {
            Button("Stop Container") { store.perform { try ContainerSystem.stop() } }
            Button("Restart Container") { store.perform { try ContainerSystem.restart() } }
        } else {
            Button("Start Container") { store.perform { try ContainerSystem.start() } }
        }
        Button("Show Window", action: showWindow)

        // (4) 종료
        Divider()
        Button("Quit Apple Container Desktop") { NSApplication.shared.terminate(nil) }
    }

    @ViewBuilder
    private var containerSection: some View {
        if store.containers.isEmpty {
            Text("No containers")
        } else {
            Text(header)
            ForEach(store.containers.prefix(TrayMenuContent.maxItems)) { container in
                Menu {
                    if container.state == "running" {
                        Button("Restart") { store.perform { try Container.restart(container.id) } }
                        Button("Stop") { store.perform { try Container.stop(container.id) } }
                    } else {
                        Button("Start") { store.perform { try Container.start(container.id) } }
                        Button("Remove") { store.perform { try Container.remove(container.id) } }
                    }
                } label: {
                    // tray.rs의 ●/○ 대신 SF Symbol (DESIGN.md §16.3, 색 의존 금지 충족).
                    Label(
                        "\(container.name) (\(container.image))",
                        systemImage: container.state == "running"
                            ? "play.circle.fill" : "stop.circle")
                }
            }
            if store.containers.count > TrayMenuContent.maxItems {
                Text("    ... and \(store.containers.count - TrayMenuContent.maxItems) more")
            }
        }
    }

    private static let maxItems = 15

    private var header: String {
        let running = store.containers.filter { $0.state == "running" }.count
        let stopped = store.containers.count - running
        return stopped > 0
            ? "Containers (\(running) running, \(stopped) stopped)"
            : "Containers (\(running) running)"
    }

    /// tray.rs의 "Show Window" 대응.
    /// ponytail: 사용자가 창을 닫아버린 뒤에는 order-front 할 창이 없다 —
    /// id 없는 WindowGroup은 여기서 다시 열 수 없다. 필요해지면 App.swift에
    /// `WindowGroup(id:)` + `@Environment(\.openWindow)`로 승격.
    /// 창을 닫아도 앱은 트레이에 남으므로(닫기 ≠ 종료), 재열기 경로가 필요하다.
    /// 살아있는 창이 있으면 앞으로 가져오고, 없으면 WindowGroup을 다시 띄운다.
    private func showWindow() {
        NSApp.activate()
        if let existing = NSApp.windows.first(where: { $0.canBecomeMain }) {
            existing.makeKeyAndOrderFront(nil)
        } else {
            openWindow(id: AppleContainerDesktopApp.mainWindowID)
        }
    }

    private func firstLine(_ message: String) -> String {
        let line = message.split(separator: "\n").first.map(String.init) ?? message
        return line.count > 80 ? line.prefix(80) + "…" : line
    }
}
