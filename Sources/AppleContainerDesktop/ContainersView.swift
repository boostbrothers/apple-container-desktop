import AppKit
import SwiftUI
import ContainerKit

/// Containers 페이지 (기존 ContainerList 대응): 프로젝트별 그룹핑,
/// All/Running/Stopped 필터, 행 액션(start/stop/restart/delete), prune.
/// Inspect/Logs 서브뷰는 다음 이터레이션.
struct ContainersView: View {
    enum Filter: String, CaseIterable, Identifiable {
        case all = "All"
        case running = "Running"
        case stopped = "Stopped"
        var id: String { rawValue }
    }

    /// detail 컬럼 안에서 목록 → 상세/로그로 푸시하는 경로
    /// (기존 앱은 컴포넌트 통째 교체였고, SwiftUI에서는 NavigationStack이 대응물).
    enum Route: Hashable {
        case inspect(String)
        case logs(String)
    }

    @State private var store = PollingStore(interval: .seconds(3)) { try Container.list() }
    @State private var filter: Filter = .all
    @State private var confirmation: DestructiveConfirmation?
    @State private var actionError: String?
    @State private var path: [Route] = []

    private var containers: [Container] { store.value ?? [] }

    private var filtered: [Container] {
        switch filter {
        case .all: containers
        case .running: containers.filter { $0.state == "running" }
        case .stopped: containers.filter { $0.state != "running" }
        }
    }

    /// 프로젝트 라벨 그룹 + Standalone (기존 앱과 동일한 그룹핑).
    private var groups: [(name: String, containers: [Container])] {
        var byProject: [String: [Container]] = [:]
        for container in filtered {
            byProject[container.project, default: []].append(container)
        }
        let named = byProject
            .filter { !$0.key.isEmpty }
            .sorted { $0.key < $1.key }
            .map { (name: $0.key, containers: $0.value) }
        let standalone = byProject[""] ?? []
        return standalone.isEmpty ? named : named + [(name: "Standalone", containers: standalone)]
    }

    var body: some View {
        NavigationStack(path: $path) {
            listContent
                .navigationDestination(for: Route.self) { route in
                    switch route {
                    case .inspect(let id): ContainerInspectView(containerID: id)
                    case .logs(let id): ContainerLogsView(containerID: id)
                    }
                }
        }
    }

    private var listContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            PageHeader("Containers", subtitle: "\(containers.count) total") {
                Picker("Filter", selection: $filter) {
                    ForEach(Filter.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 240)
                .accessibilityLabel("컨테이너 필터")

                Menu {
                    Button("Prune stopped containers…", role: .destructive) {
                        confirmation = DestructiveConfirmation(
                            title: "Prune stopped containers?",
                            message: "This removes all stopped containers. This action cannot be undone.",
                            actionLabel: "Prune",
                            action: { _ = try Container.prune() })
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .menuStyle(.borderlessButton)
                .frame(width: 28)
                .help("More actions")
                .accessibilityLabel("More actions")
            }

            if let error = store.errorMessage {
                Text(error)
                    .font(.higCallout)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 20)
            }

            if filtered.isEmpty {
                EmptyState(
                    icon: "shippingbox",
                    title: "No containers",
                    message: filter == .all
                        ? "Run a container to see it here."
                        : "No \(filter.rawValue.lowercased()) containers.")
            } else {
                ScrollView {
                    VStack(spacing: 12) {
                        ForEach(groups, id: \.name) { group in
                            SectionCard {
                                HStack {
                                    Text(group.name).font(.higHeadline)
                                    Text("\(group.containers.count)")
                                        .font(.higSubheadline)
                                        .foregroundStyle(.secondary)
                                    Spacer()
                                }
                            } rows: {
                                ForEach(group.containers) { container in
                                    ContainerRow(
                                        container: container,
                                        onAction: { performAction($0, on: container) })
                                    if container != group.containers.last {
                                        Divider().padding(.leading, 14)
                                    }
                                }
                            }
                        }
                    }
                    .padding(.bottom, 16)
                }
            }
        }
        .task { await store.run() }
        .confirmationDialog(
            confirmation?.title ?? "",
            isPresented: .init(get: { confirmation != nil }, set: { if !$0 { confirmation = nil } }),
            titleVisibility: .visible
        ) {
            if let confirmation {
                Button(confirmation.actionLabel, role: .destructive) {
                    let action = confirmation.action
                    runCLI(action, onError: { actionError = $0 }) { await store.refresh() }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(confirmation?.message ?? "")
        }
        .alert("Container action failed", isPresented: .init(
            get: { actionError != nil }, set: { if !$0 { actionError = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(actionError ?? "")
        }
    }

    enum RowAction {
        case inspect, logs, terminal, start, stop, restart, copyID, delete
    }

    private func performAction(_ action: RowAction, on container: Container) {
        let id = container.id
        switch action {
        case .inspect:
            path.append(.inspect(id))
        case .logs:
            path.append(.logs(id))
        case .terminal:
            // 설정된 터미널 앱에서 `container exec -it <id> <shell>` 을 연다.
            runCLI({ try TerminalLauncher.openExec(containerID: id) },
                   onError: { actionError = $0 })
        case .start:
            runCLI({ try Container.start(id) }, onError: { actionError = $0 }) { await store.refresh() }
        case .stop:
            runCLI({ try Container.stop(id) }, onError: { actionError = $0 }) { await store.refresh() }
        case .restart:
            runCLI({ try Container.restart(id) }, onError: { actionError = $0 }) { await store.refresh() }
        case .copyID:
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(id, forType: .string)
        case .delete:
            confirmation = DestructiveConfirmation(
                title: "Delete “\(container.name)”?",
                message: "This action cannot be undone.",
                actionLabel: "Delete",
                action: { try Container.remove(id) })
        }
    }
}

/// 컨테이너 행 — StatusBadge + 메타 + 컨텍스트 메뉴/오버플로우 (§14.2 규칙).
struct ContainerRow: View {
    let container: Container
    let onAction: (ContainersView.RowAction) -> Void

    private var isRunning: Bool { container.state == "running" }

    private var meta: String {
        var parts = [container.image]
        if !container.ports.isEmpty { parts.append(container.ports) }
        if !container.hostname.isEmpty { parts.append(container.hostname) }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        ListRow(title: container.name, subtitle: meta) {
            Image(systemName: "shippingbox")
                .font(.system(size: 16))
                .foregroundStyle(isRunning ? Color.accentColor : .secondary)
        } badges: {
            StatusBadge(state: container.state)
        } actions: {
            Menu {
                actionItems
            } label: {
                Image(systemName: "ellipsis")
            }
            .menuStyle(.borderlessButton)
            .frame(width: 24)
            .help("Container actions")
            .accessibilityLabel("\(container.name) actions")
        }
        // macOS 관례: 더블클릭으로 항목 열기. 단일 클릭은 메뉴/선택을 방해하지 않는다.
        .onTapGesture(count: 2) { onAction(.inspect) }
        .contextMenu { actionItems }
    }

    @ViewBuilder
    private var actionItems: some View {
        Button("Inspect") { onAction(.inspect) }
        Button("Logs") { onAction(.logs) }
        Button("Open Terminal") { onAction(.terminal) }
            .disabled(!isRunning)
        Divider()
        if isRunning {
            Button("Stop") { onAction(.stop) }
            Button("Restart") { onAction(.restart) }
        } else {
            Button("Start") { onAction(.start) }
        }
        Divider()
        Button("Copy ID") { onAction(.copyID) }
        Divider()
        Button("Delete…", role: .destructive) { onAction(.delete) }
    }
}
