import AppKit
import SwiftUI
import ContainerKit

// MARK: - 폴링 스냅샷

/// 프로젝트 + 라이브 상태 (기존 앱 ProjectWithStatus 대응).
struct ProjectEntry: Identifiable, Sendable {
    let project: Project
    let status: ProjectStatus
    var id: String { project.id }
}

/// 폴링 1회 스냅샷 — 블로킹 CLI/파일 IO는 전부 여기서 돈다 (PollingStore가 detached 실행).
///
/// ponytail: `ProjectStatusService.status(of:)`는 프로젝트마다 `container list`를 다시
/// 실행한다(N+1 서브프로세스 × 3초 주기). 목록 화면은 컨테이너를 **한 번만** 조회하고
/// 같은 서비스의 공개 파서를 재사용한다 — 카드 간 상태도 한 스냅샷으로 일관된다.
private func loadProjectEntries() throws -> [ProjectEntry] {
    let projects = try ProjectStore.load()
    guard !projects.isEmpty else { return [] }
    let containers = ProjectStatusService.listAllContainers()

    return projects.map { project in
        if project.services.isEmpty {
            let (status, ids) = ProjectStatusService.parseDockerfileStatus(
                containers: containers,
                namePrefix: ProjectOrchestrator.singleContainerName(projectId: project.id))
            return ProjectEntry(
                project: project,
                status: ProjectStatus(status: status, containerIds: ids, serviceStatuses: []))
        }
        let (status, ids, serviceStatuses) = ProjectStatusService.parseMultiServiceStatus(
            containers: containers, services: project.services)
        return ProjectEntry(
            project: project,
            status: ProjectStatus(
                status: status, containerIds: ids, serviceStatuses: serviceStatuses))
    }
}

// MARK: - 오케스트레이션 로그 콘솔

/// 오케스트레이터가 실패 라인에 붙이는 접두 (project.rs 계약 그대로).
/// 파일 스코프 — producer 클로저(메인 액터 밖)와 콘솔이 함께 쓴다.
private let projectErrorPrefix = "[error] "

/// Up / Stop / Rebuild 진행 로그. ProjectOrchestrator의 `emit` 라인을 AsyncStream **하나로**
/// 받아 순차 소비한다 (라인당 Task 생성 금지 → 순서 보장).
///
/// 한 번에 한 작업만 돌린다: 두 작업이 한 콘솔에 섞이면 순서 보장이 무의미해진다.
/// 진행 중에는 모든 카드의 액션 버튼이 잠긴다.
@MainActor
@Observable
final class ProjectConsole {
    struct Line: Identifiable {
        let id: Int
        let text: String
        let isError: Bool
    }

    private static let maxLines = 2000

    private(set) var title = ""
    private(set) var lines: [Line] = []
    private(set) var isRunning = false
    /// 마지막 `[error] …` 라인 원문 (문구는 오케스트레이터가 준 그대로 노출한다).
    private(set) var errorText: String?
    var isPresented = false

    private var nextID = 0

    var joinedText: String { lines.map(\.text).joined(separator: "\n") }

    /// `operation`은 emit 클로저를 받아 오케스트레이션을 수행한다.
    /// 스트림이 끝나면 `completion`으로 목록을 갱신한다.
    func run(
        title: String,
        operation: @escaping @Sendable (@escaping @Sendable (String) -> Void) async throws -> Void,
        then completion: @escaping @MainActor () async -> Void
    ) {
        guard !isRunning else { return }
        self.title = title
        lines = []
        nextID = 0
        errorText = nil
        isRunning = true
        isPresented = true

        Task {
            let (stream, continuation) = AsyncStream<String>.makeStream()
            // 블로킹 CLI를 메인 액터 밖에서 실행한다. 일부러 취소하지 않는다 —
            // 빌드/기동 중간에 끊는 쪽이 컨테이너를 어중간한 상태로 남긴다.
            Task.detached {
                do {
                    try await operation { continuation.yield($0) }
                } catch {
                    // 오케스트레이터가 emit 없이 throw하는 경로(예: projects.json 로드 실패)를
                    // 사용자에게 드러낸다. 이미 emit한 경우는 append에서 중복 제거된다.
                    continuation.yield("\(projectErrorPrefix)\(error)")
                }
                continuation.finish()
            }

            for await line in stream { append(line) }

            isRunning = false
            await completion()
        }
    }

    private func append(_ raw: String) {
        // `[done]`은 완료 센티널 — 렌더하지 않는다. isRunning은 스트림 종료로 내린다:
        // 실패 경로는 `[done]` → `[error] …` → `[done]` 순서로 오기 때문에
        // 첫 `[done]`에서 끝내면 뒤따르는 에러 라인을 놓친다.
        if raw == "[done]" { return }

        var isError = false
        if raw.hasPrefix(projectErrorPrefix) {
            // ponytail: 오케스트레이터가 emit한 에러를 producer의 catch가 같은 문구로 한 번 더
            // yield한다(같은 에러를 rethrow하므로 문자열이 동일). 저장된 것과 같으면 버린다.
            if raw == errorText { return }
            errorText = raw
            isError = true
        }

        lines.append(Line(id: nextID, text: stripANSI(raw), isError: isError))
        nextID += 1
        if lines.count > Self.maxLines {
            lines.removeFirst(lines.count - Self.maxLines)
        }
    }
}

/// 콘솔 시트 — 모노스페이스 렌더 + 자동 스크롤 (§22.4).
struct ProjectConsoleSheet: View {
    let console: ProjectConsole

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text(console.title).font(.higTitle3).lineLimit(1)
                if console.isRunning {
                    ProgressView().controlSize(.small)
                }
                Spacer(minLength: 8)
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(console.joinedText, forType: .string)
                } label: {
                    Image(systemName: "doc.on.doc")
                }
                .buttonStyle(.borderless)
                .disabled(console.lines.isEmpty)
                .help("Copy log")
                .accessibilityLabel("Copy log")
            }

            logBody

            HStack {
                if console.errorText != nil {
                    Label("Failed", systemImage: "exclamationmark.triangle.fill")
                        .font(.higCallout)
                        .foregroundStyle(.red)
                } else if console.isRunning {
                    Text("Running…").font(.higCallout).foregroundStyle(.secondary)
                } else {
                    Text("Finished").font(.higCallout).foregroundStyle(.secondary)
                }
                Spacer()
                Button("Close") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(20)
        .frame(width: 620, height: 440)
    }

    private var logBody: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(console.lines) { line in
                        Text(line.text)
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(line.isError ? Color.red : Color.primary)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 1)
                            .id(line.id)
                    }
                }
                .padding(10)
            }
            // §11.2 텍스트 아래 솔리드 잉크 레이어
            .background(
                Color(nsColor: .textBackgroundColor),
                in: RoundedRectangle(cornerRadius: 12))
            .onChange(of: console.lines.last?.id, initial: true) { _, id in
                guard let id else { return }
                proxy.scrollTo(id, anchor: .bottom)
            }
        }
    }
}

// MARK: - Projects 페이지

/// Projects 페이지 (기존 ProjectsTab / ProjectCard / AddProjectWizard 대응):
/// 3초 폴링 목록, 카드별 Up/Stop/Rebuild + 진행 로그 콘솔, 폴더 추가 시트, 프로젝트 삭제.
/// 프로젝트 상세/서비스 편집은 다음 이터레이션.
struct ProjectsView: View {
    enum CardAction {
        case open, up, stop, rebuild, reveal, copyPath, delete
    }

    @State private var path: [String] = [] // 푸시된 프로젝트 id
    @State private var store = PollingStore(interval: .seconds(3), fetch: loadProjectEntries)
    @State private var console = ProjectConsole()
    @State private var confirmation: DestructiveConfirmation?
    /// Delete 확인 시 스토어 제거 **전에** 컨테이너까지 치울 프로젝트.
    /// `DestructiveConfirmation.action`은 동기 클로저라 actor 메서드
    /// (`ProjectOrchestrator.removeContainers`)를 담을 수 없어 따로 들고 간다.
    @State private var pendingContainerCleanup: Project?
    @State private var actionError: String?
    @State private var showAdd = false

    private var entries: [ProjectEntry] { store.value ?? [] }

    private var subtitle: String {
        guard !entries.isEmpty else { return "No projects yet" }
        let running = entries.filter { $0.status.status == "running" }.count
        return "\(entries.count) total · \(running) running"
    }

    var body: some View {
        NavigationStack(path: $path) {
            listContent
                // 푸시마다 새 뷰 인스턴스가 만들어져 projectId가 섞이지 않는다.
                .navigationDestination(for: String.self) { id in
                    ProjectDetailView(projectId: id)
                }
        }
    }

    private var listContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            PageHeader("Projects", subtitle: subtitle) {
                if console.isRunning {
                    ProgressView().controlSize(.small)
                }
                if !console.lines.isEmpty {
                    Button(console.isRunning ? "Show Log…" : "Last Log…") {
                        console.isPresented = true
                    }
                }
                Button("Add Project…") { showAdd = true }
            }

            if let error = store.errorMessage {
                Text(error)
                    .font(.higCallout)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 20)
            }

            if entries.isEmpty {
                EmptyState(
                    icon: "folder",
                    title: "No projects",
                    message: "Add a project folder to get started.")
            } else {
                ScrollView {
                    VStack(spacing: 12) {
                        ForEach(entries) { entry in
                            ProjectCard(
                                entry: entry,
                                busy: console.isRunning,
                                onAction: { perform($0, on: entry) })
                        }
                    }
                    .padding(.bottom, 16)
                }
            }
        }
        .task { await store.run() }
        .sheet(isPresented: $showAdd) {
            AddProjectSheet(onAdded: { await store.refresh() })
        }
        .sheet(isPresented: $console.isPresented) {
            ProjectConsoleSheet(console: console)
        }
        .confirmationDialog(
            confirmation?.title ?? "",
            isPresented: .init(get: { confirmation != nil }, set: { if !$0 { confirmation = nil } }),
            titleVisibility: .visible
        ) {
            if let confirmation {
                Button(confirmation.actionLabel, role: .destructive) {
                    let action = confirmation.action
                    let cleanup = pendingContainerCleanup
                    pendingContainerCleanup = nil
                    Task {
                        // 컨테이너 정리 → 스토어 제거 순서. 정리는 ContainerKit 쪽에서
                        // 전부 `try?`라 실패를 알리지 않는다(설계상). 스토어 제거 실패는
                        // runCLI가 alert로 노출한다.
                        if let cleanup {
                            await ProjectOrchestrator.shared.removeContainers(for: cleanup)
                        }
                        runCLI(action, onError: { actionError = $0 }) { await store.refresh() }
                    }
                }
            }
            Button("Cancel", role: .cancel) { pendingContainerCleanup = nil }
        } message: {
            Text(confirmation?.message ?? "")
        }
        .alert("Project action failed", isPresented: .init(
            get: { actionError != nil }, set: { if !$0 { actionError = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(actionError ?? "")
        }
    }

    private func perform(_ action: CardAction, on entry: ProjectEntry) {
        let project = entry.project
        switch action {
        case .up:
            console.run(title: "Up · \(project.name)") { emit in
                try await ProjectOrchestrator.shared.up(projectId: project.id, emit: emit)
            } then: {
                await store.refresh()
            }

        case .stop:
            // stop(projectId:)은 emit을 받지 않는다 — 실패를 보이게 하려고 콘솔 라인을 직접 쓴다.
            console.run(title: "Stop · \(project.name)") { emit in
                emit("Stopping containers…")
                try await ProjectOrchestrator.shared.stop(projectId: project.id)
                emit("Stopped.")
                emit("[done]")
            } then: {
                await store.refresh()
            }

        case .rebuild:
            console.run(title: "Rebuild · \(project.name)") { emit in
                try await ProjectOrchestrator.shared.rebuild(projectId: project.id, emit: emit)
            } then: {
                await store.refresh()
            }

        case .open:
            path.append(project.id)

        case .reveal:
            NSWorkspace.shared.selectFile(
                project.workspacePath, inFileViewerRootedAtPath: "")

        case .copyPath:
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(project.workspacePath, forType: .string)

        case .delete:
            pendingContainerCleanup = project
            confirmation = DestructiveConfirmation(
                title: "Delete project “\(project.name)”?",
                message: "The containers this project created are stopped and deleted. "
                    + "Files in \(project.workspacePath) are kept.",
                actionLabel: "Delete",
                action: { try ProjectCRUD.removeProject(id: project.id) })
        }
    }
}

/// 프로젝트 카드 — 헤더에 이름 + 상태 + Up/Stop/Rebuild, 행에 서비스별 상태.
struct ProjectCard: View {
    let entry: ProjectEntry
    /// 콘솔이 다른 작업을 돌리는 중 — 모든 액션을 잠근다.
    let busy: Bool
    let onAction: (ProjectsView.CardAction) -> Void

    private var isRunning: Bool { entry.status.status == "running" }

    var body: some View {
        SectionCard {
            header
        } rows: {
            rows
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.project.name).font(.higHeadline).lineLimit(1)
                Text(entry.project.workspacePath)
                    .font(.higSubheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            StatusBadge(state: entry.status.status)

            Spacer(minLength: 8)

            Button("Up") { onAction(.up) }
                .disabled(busy || isRunning)
                .help("Build images if needed and start every service")
            Button("Stop") { onAction(.stop) }
                .disabled(busy || !isRunning)
                .help("Stop the containers — networks and volumes are kept")
            Button("Rebuild") { onAction(.rebuild) }
                .disabled(busy)
                .help("Stop, rebuild images, then start again")

            Menu {
                menuItems
            } label: {
                Image(systemName: "ellipsis")
            }
            .menuStyle(.borderlessButton)
            .frame(width: 24)
            .help("Project actions")
            .accessibilityLabel("\(entry.project.name) actions")
        }
        // macOS 관례: 더블클릭으로 상세 열기 (버튼·메뉴 클릭과 충돌하지 않는다).
        .onTapGesture(count: 2) { onAction(.open) }
        .contextMenu { menuItems }
    }

    @ViewBuilder
    private var menuItems: some View {
        Button("Open") { onAction(.open) }
        Divider()
        Button("Reveal in Finder") { onAction(.reveal) }
        Button("Copy path") { onAction(.copyPath) }
        Divider()
        Button("Delete project…", role: .destructive) { onAction(.delete) }
            .disabled(busy)
    }

    @ViewBuilder
    private var rows: some View {
        if entry.status.serviceStatuses.isEmpty {
            // 서비스가 없는 프로젝트 — 프로젝트 id로 만든 단일 컨테이너로 돈다.
            ListRow(title: "Single container", subtitle: singleContainerMeta) {
                Image(systemName: "shippingbox")
                    .font(.system(size: 16))
                    .foregroundStyle(isRunning ? Color.accentColor : .secondary)
            } badges: {
                StatusBadge(state: entry.status.status)
            } actions: {
            }
        } else {
            ForEach(entry.status.serviceStatuses, id: \.serviceId) { service in
                ListRow(title: service.serviceName, subtitle: service.containerId) {
                    Image(systemName: "shippingbox")
                        .font(.system(size: 16))
                        .foregroundStyle(
                            service.status == "running" ? Color.accentColor : .secondary)
                } badges: {
                    StatusBadge(state: service.status)
                } actions: {
                }
                if service != entry.status.serviceStatuses.last {
                    Divider().padding(.leading, 14)
                }
            }
        }
    }

    private var singleContainerMeta: String {
        let name = ProjectOrchestrator.singleContainerName(projectId: entry.project.id)
        let source = entry.project.image ?? entry.project.dockerfile ?? "Dockerfile"
        return "\(name) · \(source)"
    }
}

// MARK: - 프로젝트 추가 시트

/// 폴더 선택 → Dockerfile 감지 → 이름 확인 → 등록 (기존 AddProjectWizard 대응).
struct AddProjectSheet: View {
    let onAdded: () async -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var workspacePath = ""
    @State private var detection: ProjectTypeDetection?
    @State private var name = ""
    @State private var dockerfile = ""
    @State private var detecting = false
    @State private var error: String?

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Add Project").font(.higTitle3)

            Button {
                chooseFolder()
            } label: {
                Label(
                    workspacePath.isEmpty ? "Choose Folder…" : workspacePath,
                    systemImage: "folder")
                    .font(.higBody)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .disabled(detecting)

            if detecting {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.small)
                    Text("Inspecting folder…").font(.higCallout).foregroundStyle(.secondary)
                }
            }

            if let detection {
                summary(detection)

                TextField("Project name", text: $name)
                    .textFieldStyle(.roundedBorder)
                    .font(.higBody)

                if detection.dockerfiles.count > 1 {
                    Picker("Dockerfile", selection: $dockerfile) {
                        ForEach(detection.dockerfiles, id: \.self) { Text($0).tag($0) }
                    }
                    .font(.higBody)
                }
            }

            if let error {
                Text(error)
                    .font(.higCallout)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Add Project") { add() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(detection == nil || detecting || trimmedName.isEmpty)
            }
        }
        .padding(20)
        .frame(width: 460)
    }

    /// 감지 결과 안내 — Dockerfile이 없어도 등록은 막지 않는다 (빈 default 서비스).
    private func summary(_ detection: ProjectTypeDetection) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(
                detection.hasDockerfile
                    ? "Dockerfile detected: \(detection.dockerfiles.joined(separator: ", "))"
                    : "No Dockerfile in this folder",
                systemImage: detection.hasDockerfile
                    ? "checkmark.circle" : "exclamationmark.triangle")
                .font(.higCallout)
                .foregroundStyle(detection.hasDockerfile ? Color.secondary : Color.orange)

            if !detection.dotenvFiles.isEmpty {
                Text("Detected .env files: \(detection.dotenvFiles.joined(separator: ", "))")
                    .font(.higSubheadline)
                    .foregroundStyle(.secondary)
            }

            Text(detection.hasDockerfile
                ? "A default service is created from the selected Dockerfile."
                : "A default service is created with no image source — set one later in project settings.")
                .font(.higSubheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .glassPanel(cornerRadius: 8)
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Choose"
        guard panel.runModal() == .OK, let url = panel.url else { return }

        let chosen = url.path
        workspacePath = chosen
        name = url.lastPathComponent
        detection = nil
        dockerfile = ""
        error = nil
        detecting = true

        Task {
            do {
                // 파일 IO는 메인 액터 밖에서.
                let result = try await Task.detached {
                    try ProjectCRUD.detectProjectType(workspacePath: chosen)
                }.value
                detection = result
                dockerfile = result.dockerfiles.first ?? ""
            } catch let failure {
                error = "Could not inspect this folder: \(failure)"
            }
            detecting = false
        }
    }

    private func add() {
        let projectName = trimmedName
        let path = workspacePath
        let selected = dockerfile.isEmpty ? nil : dockerfile
        error = nil
        runCLI({
            _ = try ProjectCRUD.addProject(
                name: projectName, workspacePath: path, dockerfile: selected)
        }, onError: { error = $0 }) {
            dismiss()
            await onAdded()
        }
    }
}
