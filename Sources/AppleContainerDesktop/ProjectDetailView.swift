import SwiftUI
import ContainerKit

/// 프로젝트 상세 (기존 ProjectDetail.tsx 대응) — 서비스 목록 · 프로젝트 설정 ·
/// 공유 네트워크/볼륨.
///
/// **폴링은 상태만** 3초 주기로 돈다. 프로젝트 파일은 진입 시 1회 + 명시적 Refresh /
/// 저장 후에만 다시 읽는다 — 폴링이 편집 중인 폼을 덮어쓰면 입력이 사라진다.
///
/// ponytail: compose import/export는 이 화면 범위 밖 — 버튼을 두지 않는다.
struct ProjectDetailView: View {
    let projectId: String

    /// 진입 스냅샷. `ProjectStore.load()`는 파일 IO, `DNSService.list()`는 CLI라
    /// 둘 다 메인 액터 밖(detached)에서만 읽는다.
    struct Snapshot: Sendable {
        let project: Project
        let dnsDomains: [String]
        let defaultDNSDomain: String

        static func load(projectId: String) throws -> Snapshot {
            let project = try ProjectStore.find(projectId, in: ProjectStore.load())
            let dns = DNSService.list()
            return Snapshot(
                project: project,
                dnsDomains: dns.domains,
                defaultDNSDomain: dns.defaultDomain)
        }
    }

    /// 시트는 하나만 뜬다 — `.sheet(isPresented:)`를 겹치면 SwiftUI가 마지막 것만
    /// 표시하므로 enum + `.sheet(item:)`으로 단일화한다 (EnvironmentView와 동일).
    private enum ActiveSheet: Identifiable {
        case addService
        case editService(Service)
        case console

        var id: String {
            switch self {
            case .addService: "add-service"
            case .editService(let service): "edit-service-\(service.id)"
            case .console: "console"
            }
        }
    }

    /// dnsDomain Picker의 "직접 입력" 센티널. `DNSService.isValidDomain`이 통과시키지
    /// 못하는 문자열이라 실제 도메인과 충돌하지 않는다.
    private static let customDomainTag = "\u{0}custom"

    @State private var statusStore: PollingStore<ProjectStatus>
    @State private var console = ProjectConsole()

    @State private var snapshot: Snapshot?
    @State private var loadError: String?
    /// 최초 로드에서 폼을 채웠는지 — 이후 로드는 저장 직후(reseed)에만 폼을 다시 채운다.
    @State private var seeded = false
    @State private var busy = false

    @State private var activeSheet: ActiveSheet?
    @State private var confirmation: DestructiveConfirmation?
    @State private var actionError: String?

    // Project Settings 폼
    @State private var name = ""
    @State private var workingDir = ""
    @State private var startupCommand = ""
    @State private var cpus = ""
    @State private var memory = ""
    @State private var network = ""
    @State private var dnsDomainSelection = ""
    @State private var dnsDomainCustom = ""
    @State private var dnsHostname = ""
    @State private var initCommands: [Draft<String>] = []

    // 공유 네트워크/볼륨 추가 입력 (추가·삭제는 즉시 저장 — 폼 dirty 상태를 만들지 않는다)
    @State private var newNetworkName = ""
    @State private var newVolumeName = ""

    init(projectId: String) {
        self.projectId = projectId
        _statusStore = State(initialValue: PollingStore(interval: .seconds(3)) {
            ProjectStatusService.status(
                of: try ProjectStore.find(projectId, in: ProjectStore.load()))
        })
    }

    private var project: Project? { snapshot?.project }
    private var overallStatus: String { statusStore.value?.status ?? "" }
    private var isRunning: Bool { overallStatus == "running" }
    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        content
            .task { await load(reseed: false) }
            .task { await statusStore.run() }
            .sheet(item: $activeSheet) { sheet in
                sheetContent(sheet)
            }
            .confirmationDialog(
                confirmation?.title ?? "",
                isPresented: .init(
                    get: { confirmation != nil }, set: { if !$0 { confirmation = nil } }),
                titleVisibility: .visible
            ) {
                if let confirmation {
                    Button(confirmation.actionLabel, role: .destructive) {
                        let action = confirmation.action
                        busy = true
                        runCLI(action, onError: { busy = false; actionError = $0 }) {
                            busy = false
                            await load(reseed: false)
                        }
                    }
                }
                Button("Cancel", role: .cancel) {}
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

    @ViewBuilder
    private var content: some View {
        if let project {
            VStack(alignment: .leading, spacing: 12) {
                header(project)
                // 상태 폴링 실패를 삼키면 뱃지가 옛 상태로 얼어붙는다 (VolumesView와 동일 패턴).
                if let error = statusStore.errorMessage {
                    Text(error)
                        .font(.higCallout)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 20)
                }
                ScrollView {
                    VStack(spacing: 12) {
                        servicesCard(project)
                        settingsCard
                        sharedCard(project)
                    }
                    .padding(.bottom, 16)
                }
            }
        } else if let loadError {
            EmptyState(
                icon: "questionmark.folder",
                title: "Project not available",
                message: loadError)
        } else {
            ProgressView()
                .controlSize(.small)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    // MARK: - 헤더

    private func header(_ project: Project) -> some View {
        PageHeader(project.name, subtitle: project.workspacePath) {
            StatusBadge(state: overallStatus)

            if console.isRunning {
                ProgressView().controlSize(.small)
            }

            Button("Up") { runUp(project) }
                .disabled(busy || console.isRunning || isRunning)
                .help("Build images if needed and start every service")
            Button("Stop") { runStop(project) }
                .disabled(busy || console.isRunning || !isRunning)
                .help("Stop the containers — networks and volumes are kept")
            Button("Rebuild") { runRebuild(project) }
                .disabled(busy || console.isRunning)
                .help("Stop, rebuild images, then start again")

            Menu {
                Button("Refresh") {
                    Task {
                        await load(reseed: false)
                        await statusStore.refresh()
                    }
                }
                if console.isRunning || !console.lines.isEmpty {
                    Button(console.isRunning ? "Show Log…" : "Last Log…") {
                        activeSheet = .console
                    }
                }
                Divider()
                Button("Import docker-compose.yml…") { importCompose(project) }
                    .disabled(busy || console.isRunning)
                Button("Export docker-compose.yml…") { exportCompose(project) }
                    .disabled(busy || console.isRunning)
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
            .frame(width: 28)
            .help("More actions")
            .accessibilityLabel("More actions")
        }
    }

    // MARK: - Services

    private func servicesCard(_ project: Project) -> some View {
        SectionCard {
            HStack {
                Text("Services").font(.higHeadline)
                Text("\(project.services.count)")
                    .font(.higSubheadline)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Add Service…") { activeSheet = .addService }
                    .disabled(busy)
            }
        } rows: {
            if project.services.isEmpty {
                Text("This project has no services. Add one to describe how it runs.")
                    .font(.higFootnote)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
            } else {
                ForEach(project.services) { service in
                    serviceRow(service)
                    if service != project.services.last {
                        Divider().padding(.leading, 14)
                    }
                }
            }
        }
    }

    private func serviceRow(_ service: Service) -> some View {
        let status = statusStore.value?.serviceStatuses
            .first { $0.serviceId == service.id }?.status ?? ""

        return ListRow(title: service.name, subtitle: serviceMeta(service)) {
            Image(systemName: "shippingbox")
                .font(.system(size: 16))
                .foregroundStyle(status == "running" ? Color.accentColor : .secondary)
        } badges: {
            StatusBadge(state: status)
        } actions: {
            Menu {
                serviceMenuItems(service)
            } label: {
                Image(systemName: "ellipsis")
            }
            .menuStyle(.borderlessButton)
            .frame(width: 24)
            .help("Service actions")
            .accessibilityLabel("\(service.name) actions")
        }
        .contextMenu { serviceMenuItems(service) }
    }

    @ViewBuilder
    private func serviceMenuItems(_ service: Service) -> some View {
        Button("Edit…") { activeSheet = .editService(service) }
            .disabled(busy)
        Divider()
        Button("Delete…", role: .destructive) { confirmDelete(service) }
            // 기본 서비스는 프로젝트의 앵커라 CRUD가 삭제를 거부한다 — 버튼에서 막아
            // 피할 수 있는 에러 알림을 띄우지 않는다.
            .disabled(busy || service.isDefault)
    }

    private func serviceMeta(_ service: Service) -> String {
        let source = service.image ?? "Dockerfile: \(service.dockerfile ?? "Dockerfile")"
        let ports = service.ports.isEmpty ? nil : service.ports.joined(separator: ", ")
        return [source, ports].compactMap { $0 }.joined(separator: " · ")
    }

    private func confirmDelete(_ service: Service) {
        let pid = projectId
        let serviceId = service.id
        let serviceName = service.name
        confirmation = DestructiveConfirmation(
            title: "Delete service “\(serviceName)”?",
            message: "Its container is stopped and deleted. This action cannot be undone.",
            actionLabel: "Delete",
            action: {
                // 컨테이너 정리는 best-effort (없을 수도 있다) — 스토어 제거 실패만 알린다.
                try? Container.remove(serviceName)
                _ = try ProjectCRUD.removeService(projectId: pid, serviceId: serviceId)
            })
    }

    // MARK: - Project Settings

    private var settingsCard: some View {
        SectionCard {
            HStack {
                Text("Project Settings").font(.higHeadline)
                Spacer()
                if busy {
                    ProgressView().controlSize(.small)
                }
                Button("Save") { saveSettings() }
                    .disabled(!isDirty || trimmedName.isEmpty || busy)
                    .help("Write these settings to the project file")
            }
        } rows: {
            VStack(alignment: .leading, spacing: 10) {
                labeled("Name") {
                    TextField("Project name", text: $name)
                        .textFieldStyle(.roundedBorder)
                        .font(.higBody)
                        .disabled(busy)
                }

                labeled("Working directory") {
                    TextField("e.g. /app (empty = image default)", text: $workingDir)
                        .textFieldStyle(.roundedBorder)
                        .font(.higBody)
                        .monospaced()
                        .disabled(busy)
                }

                labeled("Startup command") {
                    TextField("Override CMD", text: $startupCommand)
                        .textFieldStyle(.roundedBorder)
                        .font(.higBody)
                        .monospaced()
                        .disabled(busy)
                }

                HStack(spacing: 10) {
                    labeled("CPUs") {
                        TextField("e.g. 2", text: $cpus)
                            .textFieldStyle(.roundedBorder)
                            .font(.higBody)
                            .monospaced()
                            .disabled(busy)
                    }
                    labeled("Memory") {
                        TextField("e.g. 2g", text: $memory)
                            .textFieldStyle(.roundedBorder)
                            .font(.higBody)
                            .monospaced()
                            .disabled(busy)
                    }
                }

                labeled("Network") {
                    TextField("Network name (empty = default)", text: $network)
                        .textFieldStyle(.roundedBorder)
                        .font(.higBody)
                        .monospaced()
                        .disabled(busy)
                }

                dnsFields

                initCommandFields
            }
            .padding(14)
        }
    }

    @ViewBuilder
    private var dnsFields: some View {
        labeled("DNS domain") {
            Picker("DNS domain", selection: $dnsDomainSelection) {
                Text(defaultDomainLabel).tag("")
                ForEach(knownDomains, id: \.self) { domain in
                    Text(domain).tag(domain)
                }
                Text("Custom…").tag(Self.customDomainTag)
            }
            .labelsHidden()
            .font(.higBody)
            .disabled(busy)

            if dnsDomainSelection == Self.customDomainTag {
                TextField("e.g. container.local", text: $dnsDomainCustom)
                    .textFieldStyle(.roundedBorder)
                    .font(.higBody)
                    .monospaced()
                    .disabled(busy)
            }
        }

        labeled("DNS hostname") {
            TextField("e.g. my-app", text: $dnsHostname)
                .textFieldStyle(.roundedBorder)
                .font(.higBody)
                .monospaced()
                .disabled(busy)

            Text(dnsPreview ?? "Set a hostname to reach this project over DNS.")
                .font(.higFootnote)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var initCommandFields: some View {
        HStack {
            Text("Initialize commands").font(.higCallout).foregroundStyle(.secondary)
            Spacer()
            Button("Add Command") { initCommands.append(Draft(item: "")) }
                .disabled(busy)
        }
        if initCommands.isEmpty {
            Text("No init commands.").font(.higFootnote).foregroundStyle(.secondary)
        }
        ForEach($initCommands) { $command in
            HStack(spacing: 6) {
                TextField("e.g. npm install", text: $command.item)
                    .textFieldStyle(.roundedBorder)
                    .font(.higBody)
                    .monospaced()
                    .disabled(busy)
                removeButton("command") { initCommands.removeAll { $0.id == command.id } }
            }
        }
        Text("Run on the host, in order, before the containers start. Blank lines are dropped.")
            .font(.higFootnote)
            .foregroundStyle(.secondary)
    }

    private var knownDomains: [String] {
        guard let snapshot else { return [] }
        return snapshot.dnsDomains.filter { $0 != snapshot.defaultDNSDomain }
    }

    private var defaultDomainLabel: String {
        let fallback = snapshot?.defaultDNSDomain ?? ""
        return fallback.isEmpty ? "Default" : "Default (\(fallback))"
    }

    /// 폼이 저장할 dnsDomain 값 (nil = 기본 도메인 사용).
    private var dnsDomainValue: String? {
        nilIfEmpty(dnsDomainSelection == Self.customDomainTag ? dnsDomainCustom : dnsDomainSelection)
    }

    private var dnsPreview: String? {
        guard let host = nilIfEmpty(dnsHostname) else { return nil }
        let domain = dnsDomainValue
            ?? nilIfEmpty(snapshot?.defaultDNSDomain ?? "")
            ?? "container.local"
        return "Reachable at http://\(host).\(domain)"
    }

    private var initCommandsValue: [String] {
        initCommands
            .map { $0.item.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    private var isDirty: Bool {
        guard let project else { return false }
        return trimmedName != project.name
            || nilIfEmpty(workingDir) != project.workingDir
            || nilIfEmpty(startupCommand) != project.startupCommand
            || nilIfEmpty(cpus) != project.cpus
            || nilIfEmpty(memory) != project.memory
            || nilIfEmpty(network) != project.network
            || dnsDomainValue != project.dnsDomain
            || nilIfEmpty(dnsHostname) != project.dnsHostname
            || initCommandsValue != project.initCommands
    }

    private func saveSettings() {
        let newName = trimmedName
        guard !newName.isEmpty else { return }
        let newWorkingDir = nilIfEmpty(workingDir)
        let newStartupCommand = nilIfEmpty(startupCommand)
        let newCPUs = nilIfEmpty(cpus)
        let newMemory = nilIfEmpty(memory)
        let newNetwork = nilIfEmpty(network)
        let newDomain = dnsDomainValue
        let newHostname = nilIfEmpty(dnsHostname)
        let newInitCommands = initCommandsValue

        mutateProject(reseed: true) { project in
            project.name = newName
            project.workingDir = newWorkingDir
            project.startupCommand = newStartupCommand
            project.cpus = newCPUs
            project.memory = newMemory
            project.network = newNetwork
            project.dnsDomain = newDomain
            project.dnsHostname = newHostname
            project.initCommands = newInitCommands
        }
    }

    // MARK: - Networks & Volumes

    private func sharedCard(_ project: Project) -> some View {
        SectionCard {
            HStack {
                Text("Networks & Volumes").font(.higHeadline)
                Spacer()
            }
        } rows: {
            VStack(alignment: .leading, spacing: 10) {
                Text("Recorded in the project file only. Each one is created on the "
                    + "container runtime when you run Up.")
                    .font(.higFootnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                Text("Shared networks").font(.higCallout).foregroundStyle(.secondary)
                if project.projectNetworks.isEmpty {
                    Text("No shared networks.").font(.higFootnote).foregroundStyle(.secondary)
                }
                ForEach(Array(project.projectNetworks.enumerated()), id: \.offset) { _, net in
                    entryRow(name: net.name, driver: net.driver, kind: "network") {
                        confirmRemoveNetwork(net.name)
                    }
                }
                addRow(
                    placeholder: "New network name", text: $newNetworkName,
                    label: "network", add: addNetwork)

                Divider()

                Text("Named volumes").font(.higCallout).foregroundStyle(.secondary)
                if project.namedVolumes.isEmpty {
                    Text("No named volumes.").font(.higFootnote).foregroundStyle(.secondary)
                }
                ForEach(Array(project.namedVolumes.enumerated()), id: \.offset) { _, vol in
                    entryRow(name: vol.name, driver: vol.driver, kind: "volume") {
                        confirmRemoveVolume(vol.name)
                    }
                }
                addRow(
                    placeholder: "New volume name", text: $newVolumeName,
                    label: "volume", add: addVolume)
            }
            .padding(14)
        }
    }

    private func entryRow(
        name: String, driver: String?, kind: String, remove: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 6) {
            Image(systemName: kind == "network" ? "network" : "externaldrive")
                .font(.higBody)
                .foregroundStyle(.secondary)
            Text(name.isEmpty ? "(unnamed)" : name)
                .font(.higBody)
                .monospaced()
                .lineLimit(1)
            if let driver, !driver.isEmpty {
                Text(driver).font(.higSubheadline).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            removeButton(kind, action: remove)
        }
    }

    private func addRow(
        placeholder: String, text: Binding<String>, label: String, add: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 6) {
            TextField(placeholder, text: text)
                .textFieldStyle(.roundedBorder)
                .font(.higBody)
                .monospaced()
                .disabled(busy)
            Button("Add") { add() }
                .disabled(busy || text.wrappedValue.trimmingCharacters(
                    in: .whitespacesAndNewlines).isEmpty)
                .help("Add this \(label) to the project file")
        }
    }

    private func addNetwork() {
        guard let entry = nilIfEmpty(newNetworkName) else { return }
        newNetworkName = ""
        mutateProject { project in
            guard !project.projectNetworks.contains(where: { $0.name == entry }) else { return }
            project.projectNetworks.append(ProjectNetwork(name: entry))
        }
    }

    private func addVolume() {
        guard let entry = nilIfEmpty(newVolumeName) else { return }
        newVolumeName = ""
        mutateProject { project in
            guard !project.namedVolumes.contains(where: { $0.name == entry }) else { return }
            project.namedVolumes.append(NamedVolume(name: entry))
        }
    }

    /// 삭제는 이름으로 매칭한다 — 확인 다이얼로그를 띄우는 사이 디스크가 바뀌었을 때
    /// 인덱스로는 엉뚱한 항목을 지운다.
    private func confirmRemoveNetwork(_ entry: String) {
        let pid = projectId
        confirmation = DestructiveConfirmation(
            title: "Remove shared network “\(entry)”?",
            message: "The entry is removed from the project file. "
                + "An already-created network is not deleted.",
            actionLabel: "Remove",
            action: {
                var project = try ProjectStore.find(pid, in: ProjectStore.load())
                project.projectNetworks.removeAll { $0.name == entry }
                try ProjectCRUD.updateProject(project)
            })
    }

    private func confirmRemoveVolume(_ entry: String) {
        let pid = projectId
        confirmation = DestructiveConfirmation(
            title: "Remove named volume “\(entry)”?",
            message: "The entry is removed from the project file. "
                + "An already-created volume and its data are kept.",
            actionLabel: "Remove",
            action: {
                var project = try ProjectStore.find(pid, in: ProjectStore.load())
                project.namedVolumes.removeAll { $0.name == entry }
                try ProjectCRUD.updateProject(project)
            })
    }

    // MARK: - Up / Stop / Rebuild

    private func runUp(_ project: Project) {
        let id = project.id
        console.run(title: "Up · \(project.name)") { emit in
            try await ProjectOrchestrator.shared.up(projectId: id, emit: emit)
        } then: {
            await statusStore.refresh()
        }
        activeSheet = .console
    }

    private func runStop(_ project: Project) {
        let id = project.id
        // stop(projectId:)은 emit을 받지 않는다 — 실패를 보이게 하려고 콘솔 라인을 직접 쓴다.
        console.run(title: "Stop · \(project.name)") { emit in
            emit("Stopping containers…")
            try await ProjectOrchestrator.shared.stop(projectId: id)
            emit("Stopped.")
            emit("[done]")
        } then: {
            await statusStore.refresh()
        }
        activeSheet = .console
    }

    private func runRebuild(_ project: Project) {
        let id = project.id
        console.run(title: "Rebuild · \(project.name)") { emit in
            try await ProjectOrchestrator.shared.rebuild(projectId: id, emit: emit)
        } then: {
            await statusStore.refresh()
        }
        activeSheet = .console
    }

    // MARK: - 로드 · 저장

    /// `reseed`가 true면 폼을 디스크 값으로 되돌린다. 폴링은 이 경로를 타지 않는다 —
    /// 편집 중인 값이 사라지기 때문이다.
    private func load(reseed: Bool) async {
        let pid = projectId
        do {
            let loaded = try await Task.detached { try Snapshot.load(projectId: pid) }.value
            snapshot = loaded
            loadError = nil
            if reseed || !seeded {
                seed(from: loaded)
                seeded = true
            }
        } catch {
            // 최초 로드 실패는 EmptyState로 안내한다. 이미 스냅샷이 있으면 화면을
            // 비우지 않고 알림만 띄운다.
            if snapshot == nil {
                loadError = String(describing: error)
            } else {
                actionError = String(describing: error)
            }
        }
    }

    private func seed(from snapshot: Snapshot) {
        let project = snapshot.project
        name = project.name
        workingDir = project.workingDir ?? ""
        startupCommand = project.startupCommand ?? ""
        cpus = project.cpus ?? ""
        memory = project.memory ?? ""
        network = project.network ?? ""
        dnsHostname = project.dnsHostname ?? ""
        initCommands = project.initCommands.map { Draft(item: $0) }

        // 저장된 도메인이 목록에 없으면(도메인 삭제·서비스 정지) 값을 잃지 않도록
        // "직접 입력"으로 되살린다.
        let stored = project.dnsDomain ?? ""
        if stored.isEmpty {
            dnsDomainSelection = ""
            dnsDomainCustom = ""
        } else if stored != snapshot.defaultDNSDomain, snapshot.dnsDomains.contains(stored) {
            dnsDomainSelection = stored
            dnsDomainCustom = ""
        } else {
            dnsDomainSelection = Self.customDomainTag
            dnsDomainCustom = stored
        }
    }

    /// 저장은 디스크에서 프로젝트를 **다시 읽어** 이 화면이 소유한 필드만 덮어쓴다.
    /// 스냅샷 전체를 저장하면 그 사이 시트가 바꾼 서비스가 조용히 되돌아가고,
    /// 마스킹된 시크릿이 실려 나갈 위험이 생긴다.
    private func mutateProject(
        reseed: Bool = false, _ change: @escaping @Sendable (inout Project) -> Void
    ) {
        let pid = projectId
        busy = true
        runCLI({
            var project = try ProjectStore.find(pid, in: ProjectStore.load())
            change(&project)
            try ProjectCRUD.updateProject(project)
        }, onError: {
            busy = false
            actionError = $0
        }) {
            busy = false
            await load(reseed: reseed)
        }
    }

    // MARK: - compose 가져오기 / 내보내기

    /// compose 파일의 services·networks·volumes로 이 프로젝트의 해당 부분을 **교체**한다
    /// (Rust import_compose와 동일). 되돌릴 수 없으므로 확인 다이얼로그를 거친다.
    private func importCompose(_ project: Project) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.yaml]
        panel.allowsOtherFileTypes = true // compose 파일은 확장자가 .yml인 경우가 많다
        panel.message = "Select a docker-compose file to import"
        panel.directoryURL = URL(fileURLWithPath: project.workspacePath)
        guard panel.runModal() == .OK, let url = panel.url else { return }

        let name = project.name
        let workspace = project.workspacePath
        confirmation = DestructiveConfirmation(
            title: "Import from “\(url.lastPathComponent)”?",
            message: "The services, networks, and volumes of this project are replaced "
                + "by the ones in the compose file. This cannot be undone.",
            actionLabel: "Import",
            action: {
                let parsed = try ComposeIO.importFile(
                    path: url.path, name: name, workspacePath: workspace)
                var project = try ProjectStore.find(projectId, in: ProjectStore.load())
                project.services = parsed.services
                project.projectNetworks = parsed.projectNetworks
                project.namedVolumes = parsed.namedVolumes
                try ProjectCRUD.updateProject(project)
            })
    }

    private func exportCompose(_ project: Project) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.yaml]
        panel.nameFieldStringValue = "docker-compose.yml"
        panel.directoryURL = URL(fileURLWithPath: project.workspacePath)
        guard panel.runModal() == .OK, let url = panel.url else { return }

        let pid = projectId
        busy = true
        runCLI({
            let project = try ProjectStore.find(pid, in: ProjectStore.load())
            try ComposeIO.exportFile(project: project, path: url.path)
        }, onError: {
            busy = false
            actionError = $0
        }) {
            busy = false
        }
    }

    // MARK: - 시트

    @ViewBuilder
    private func sheetContent(_ sheet: ActiveSheet) -> some View {
        switch sheet {
        case .addService:
            ServiceEditSheet(service: nil, projectId: projectId) {
                await load(reseed: false)
            }
        case .editService(let service):
            ServiceEditSheet(service: service, projectId: projectId) {
                await load(reseed: false)
            }
        case .console:
            ProjectConsoleSheet(console: console)
        }
    }

    // MARK: - 폼 보조

    private func nilIfEmpty(_ value: String) -> String? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// 라벨 + 컨트롤 (§18.1 — 라벨과 컨트롤 사이 4pt 세로 간격).
    @ViewBuilder
    private func labeled<Content: View>(
        _ label: String, @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.higCallout).foregroundStyle(.secondary)
            content()
        }
    }

    private func removeButton(_ what: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: "trash")
        }
        .buttonStyle(.borderless)
        .disabled(busy)
        .help("Remove this \(what)")
        .accessibilityLabel("Remove this \(what)")
    }
}

/// 편집 행 래퍼 — 배열 원소를 값으로 식별하면 같은 값(빈 커맨드 두 줄, 빈 포트 두 줄)이
/// 한 행으로 합쳐지므로 안정된 id를 붙인다. `ServiceEditSheet`의 폼 행도 이걸 쓴다.
struct Draft<Item>: Identifiable {
    let id = UUID()
    var item: Item
}
