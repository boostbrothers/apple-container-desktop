import SwiftUI
import ContainerKit

/// 서비스 추가·편집 시트 (기존 ProjectDetail.tsx의 `ServiceTabContent` 폼 대응).
///
/// 필드가 많아 스크롤 폼으로 만들고 General / Runtime / Ports & Volumes / Environment
/// 네 그룹으로 묶는다. 저장은 `ProjectCRUD.addService` / `updateService`.
///
/// ponytail: 편집 대상이 아닌 필드(`network`, `isDefault`)는 원본 값을 그대로 실어 보낸다 —
/// 저장이 서비스 **전체**를 교체하므로 빠뜨리면 조용히 지워진다.
struct ServiceEditSheet: View {
    /// nil이면 신규 추가, 값이 있으면 편집
    let service: Service?
    let projectId: String
    let onSaved: () async -> Void

    /// 시트가 스스로 읽어야 하는 주변 정보 — 파일 IO라 메인 액터 밖에서만 읽는다.
    struct Context: Sendable {
        /// depends_on 후보 (자기 자신 제외).
        let siblings: [Service]
        /// **마스킹된** 글로벌 프로파일 — 여기서는 이름/키만 쓴다.
        let profiles: [EnvProfile]

        static func load(projectId: String, serviceId: String?) throws -> Context {
            let siblings = try ProjectStore.load()
                .first { $0.id == projectId }?
                .services.filter { $0.id != serviceId } ?? []
            return Context(
                siblings: siblings,
                profiles: try EnvStore.load().profiles.map(EnvStore.maskProfileSecrets))
        }
    }

    @Environment(\.dismiss) private var dismiss

    @State private var context: Context?
    @State private var loadError: String?
    @State private var busy = false
    @State private var error: String?

    // General
    @State private var name: String
    @State private var usesImage: Bool
    @State private var image: String
    @State private var dockerfile: String
    @State private var dependsOn: Set<String>

    // Build Arguments (Dockerfile 빌드일 때만 의미가 있다)
    @State private var buildArgs: [Draft<BuildArg>]

    // Runtime
    @State private var workingDir: String
    @State private var startupCommand: String
    @State private var restart: String
    @State private var cpus: String
    @State private var memory: String
    @State private var remoteDebug: Bool
    @State private var debugPort: String

    // Ports & Volumes
    @State private var ports: [Draft<String>]
    @State private var volumes: [Draft<VolumeMount>]

    // Environment
    @State private var envProfileID: String
    @State private var selectAll: Bool
    @State private var selectedKeys: Set<String>
    @State private var excludedKeys: Set<String>
    @State private var envVars: [Draft<EnvVarEntry>]

    init(service: Service?, projectId: String, onSaved: @escaping () async -> Void) {
        self.service = service
        self.projectId = projectId
        self.onSaved = onSaved

        _name = State(initialValue: service?.name ?? "")
        _usesImage = State(initialValue: !(service?.image ?? "").isEmpty)
        _image = State(initialValue: service?.image ?? "")
        _dockerfile = State(initialValue: service?.dockerfile ?? "")
        _dependsOn = State(initialValue: Set(service?.dependsOn ?? []))

        _workingDir = State(initialValue: service?.workingDir ?? "")
        _startupCommand = State(initialValue: service?.startupCommand ?? "")
        _restart = State(initialValue: service?.restart ?? "no")
        _cpus = State(initialValue: service?.cpus ?? "")
        _memory = State(initialValue: service?.memory ?? "")
        _remoteDebug = State(initialValue: service?.remoteDebug ?? false)
        _debugPort = State(initialValue: String(service?.debugPort ?? 9229))

        _ports = State(initialValue: (service?.ports ?? []).map(Draft.init))
        _volumes = State(initialValue: (service?.volumes ?? []).map(Draft.init))

        let binding = service?.envBinding ?? ProjectEnvBinding()
        _envProfileID = State(initialValue: binding.profileId ?? "")
        _selectAll = State(initialValue: binding.selectAll)
        _selectedKeys = State(initialValue: Set(binding.selectedKeys))
        _excludedKeys = State(initialValue: Set(binding.excludedKeys))
        // 시크릿은 화면에 평문(또는 암호문)을 싣지 않는다. 호출자가 마스킹하지 않은
        // 서비스를 넘겨도 여기서 한 번 더 마스킹하고, 저장 시 손대지 않은 항목은
        // 디스크 값으로 되돌린다 (`ProjectCRUD.reconcileServiceSecrets`).
        _envVars = State(initialValue: (service?.envVars ?? []).map { entry in
            var entry = entry
            if entry.secret { entry.value = secretMask }
            return Draft(item: entry)
        })
        _buildArgs = State(initialValue: (service?.buildArgs ?? []).map { arg in
            var arg = arg
            if arg.secret { arg.value = secretMask }
            return Draft(item: arg)
        })
    }

    private var isNew: Bool { service == nil }
    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var siblings: [Service] { context?.siblings ?? [] }
    private var profiles: [EnvProfile] { context?.profiles ?? [] }

    /// 선택된 프로파일의 활성 변수 (EnvStore 해석 규칙 그대로).
    private var profileVars: [GlobalEnvVar] {
        guard let profile = profiles.first(where: { $0.id == envProfileID }) else { return [] }
        return EnvStore.resolvedVars(of: profile)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(isNew ? "Add Service" : "Edit Service").font(.higTitle3)

            if let loadError {
                Text(loadError)
                    .font(.higCallout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            ScrollView {
                // FormGroup 4개는 한 덩어리로 읽히는 인접 glass다 → 컨테이너 필수 (§11.8).
                glassCluster(spacing: 16) {
                    VStack(alignment: .leading, spacing: 16) {
                        generalGroup
                        if !usesImage { buildArgumentsGroup }
                        runtimeGroup
                        portsAndVolumesGroup
                        environmentGroup
                    }
                }
                .padding(.trailing, 2)
            }

            if let error {
                Text(error)
                    .font(.higCallout)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 8) {
                if busy {
                    ProgressView().controlSize(.small)
                }
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(isNew ? "Add" : "Save") { save() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(trimmedName.isEmpty || busy || hasInvalidBuildArgKey)
                    .help(hasInvalidBuildArgKey
                          ? "Fix the highlighted build argument names first."
                          : "")
            }
        }
        .padding(20)
        .frame(width: 560, height: 640)
        .task { await loadContext() }
    }

    private func loadContext() async {
        let pid = projectId
        let sid = service?.id
        do {
            context = try await Task.detached { try Context.load(projectId: pid, serviceId: sid) }.value
            loadError = nil
        } catch {
            // 치명적이지 않다 — depends_on 후보와 프로파일 목록만 비어 보인다.
            loadError = "Could not read project details: \(error)"
        }
    }

    // MARK: - General

    @ViewBuilder
    private var generalGroup: some View {
        FormGroup("General") {
            labeled("Name") {
                TextField("service name", text: $name)
                    .textFieldStyle(.roundedBorder)
                    .font(.higBody)
                    .monospaced()
                    .disabled(busy)
            }

            labeled("Image source") {
                Picker("Image source", selection: $usesImage) {
                    Text("Dockerfile").tag(false)
                    Text("Image").tag(true)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .disabled(busy)

                if usesImage {
                    TextField("e.g. postgres:16, redis:7-alpine", text: $image)
                        .textFieldStyle(.roundedBorder)
                        .font(.higBody)
                        .monospaced()
                        .disabled(busy)
                } else {
                    TextField("Dockerfile (empty = inherit from project)", text: $dockerfile)
                        .textFieldStyle(.roundedBorder)
                        .font(.higBody)
                        .monospaced()
                        .disabled(busy)
                }
            }

            if !siblings.isEmpty {
                labeled("Depends on") {
                    ForEach(siblings) { sibling in
                        Toggle(sibling.name, isOn: .init(
                            get: { dependsOn.contains(sibling.name) },
                            set: { on in
                                if on { dependsOn.insert(sibling.name) }
                                else { dependsOn.remove(sibling.name) }
                            }))
                            .toggleStyle(.checkbox)
                            .font(.higBody)
                            .disabled(busy)
                    }
                    Text("These services start before this one.")
                        .font(.higFootnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    // MARK: - Build Arguments

    /// 비어 있지 않은데 규칙에 어긋나는 키가 하나라도 있는지 (저장 차단 조건).
    /// Image 모드에서는 섹션이 숨겨져 빨간 테두리를 볼 수 없으므로 차단하지 않는다 —
    /// 안 그러면 "왜 저장이 안 되는지 알 수 없는" 상태가 된다.
    private var hasInvalidBuildArgKey: Bool {
        !usesImage && buildArgs.contains {
            let key = $0.item.key.trimmingCharacters(in: .whitespaces)
            return !key.isEmpty && !BuildArg.isValidKey(key)
        }
    }

    @ViewBuilder
    private var buildArgumentsGroup: some View {
        FormGroup("Build Arguments") {
            HStack {
                Text("Passed as --build-arg").font(.higCallout).foregroundStyle(.secondary)
                Spacer()
                Button("Add Argument") {
                    buildArgs.append(Draft(item: BuildArg(key: "", value: "")))
                }
                .disabled(busy)
            }
            if buildArgs.isEmpty {
                Text("No build arguments.").font(.higFootnote).foregroundStyle(.secondary)
            }
            ForEach($buildArgs) { $arg in
                let key = arg.item.key.trimmingCharacters(in: .whitespaces)
                let invalid = !key.isEmpty && !BuildArg.isValidKey(key)
                HStack(spacing: 6) {
                    TextField("KEY", text: $arg.item.key)
                        .textFieldStyle(.roundedBorder)
                        .font(.higBody)
                        .monospaced()
                        .disabled(busy)
                        // 색만으로 알리지 않는다 (§19.1) — 툴팁·VoiceOver 값도 함께 준다.
                        .overlay(
                            RoundedRectangle(cornerRadius: 5)
                                .strokeBorder(invalid ? Color.red : .clear, lineWidth: 2))
                        .help(invalid
                              ? "Use letters, digits and _ only, and don't start with a digit."
                              : "Name of the Dockerfile ARG")
                        .accessibilityValue(invalid ? "Invalid build argument name" : "")

                    Group {
                        if arg.item.secret {
                            SecureField("value", text: $arg.item.value)
                        } else {
                            TextField("value", text: $arg.item.value)
                        }
                    }
                    .textFieldStyle(.roundedBorder)
                    .font(.higBody)
                    .monospaced()
                    .disabled(busy)

                    Toggle("Secret", isOn: secretBinding($arg))
                        .toggleStyle(.checkbox)
                        .font(.higBody)
                        .fixedSize()
                        .disabled(busy)

                    removeButton("build argument") { buildArgs.removeAll { $0.id == arg.id } }
                }
            }
            Text("Secret values are encrypted in the project file and left out of compose exports.")
                .font(.higFootnote)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Runtime

    @ViewBuilder
    private var runtimeGroup: some View {
        FormGroup("Runtime") {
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

            labeled("Restart policy") {
                Picker("Restart policy", selection: $restart) {
                    Text("no (default)").tag("no")
                    Text("always").tag("always")
                    Text("on-failure").tag("on-failure")
                    Text("unless-stopped").tag("unless-stopped")
                }
                .labelsHidden()
                .font(.higBody)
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

            Toggle("Remote debug", isOn: $remoteDebug)
                .toggleStyle(.checkbox)
                .font(.higBody)
                .disabled(busy)

            if remoteDebug {
                labeled("Debug port") {
                    TextField("9229", text: $debugPort)
                        .textFieldStyle(.roundedBorder)
                        .font(.higBody)
                        .monospaced()
                        .frame(width: 100)
                        .disabled(busy)
                }
            }
        }
    }

    // MARK: - Ports & Volumes

    @ViewBuilder
    private var portsAndVolumesGroup: some View {
        FormGroup("Ports & Volumes") {
            HStack {
                Text("Ports").font(.higHeadline)
                Spacer()
                Button("Add Port") { ports.append(Draft(item: "")) }
                    .disabled(busy)
            }
            if ports.isEmpty {
                Text("No published ports.").font(.higFootnote).foregroundStyle(.secondary)
            }
            ForEach($ports) { $port in
                HStack(spacing: 6) {
                    TextField("8080:8080", text: $port.item)
                        .textFieldStyle(.roundedBorder)
                        .font(.higBody)
                        .monospaced()
                        .disabled(busy)
                    removeButton("port") { ports.removeAll { $0.id == port.id } }
                }
            }
            Text("host:container — e.g. 3000:3000")
                .font(.higFootnote)
                .foregroundStyle(.secondary)

            Divider()

            HStack {
                Text("Volumes").font(.higHeadline)
                Spacer()
                Button("Add Mount") {
                    volumes.append(Draft(item: VolumeMount(
                        mountType: "bind", source: "", target: "")))
                }
                .disabled(busy)
            }
            if volumes.isEmpty {
                Text("No mounts configured.").font(.higFootnote).foregroundStyle(.secondary)
            }
            ForEach($volumes) { $volume in
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Picker("Mount type", selection: $volume.item.mountType) {
                            Text("Bind").tag("bind")
                            Text("Volume").tag("volume")
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .frame(width: 140)
                        .disabled(busy)

                        Toggle("Read-only", isOn: $volume.item.readonly)
                            .toggleStyle(.checkbox)
                            .font(.higBody)
                            .disabled(busy)

                        Spacer()
                        removeButton("mount") { volumes.removeAll { $0.id == volume.id } }
                    }
                    HStack(spacing: 6) {
                        TextField(
                            volume.item.mountType == "volume" ? "volume name" : "host path",
                            text: $volume.item.source)
                            .textFieldStyle(.roundedBorder)
                            .font(.higBody)
                            .monospaced()
                            .disabled(busy)
                        Text("→").font(.higFootnote).foregroundStyle(.secondary)
                        TextField("container path", text: $volume.item.target)
                            .textFieldStyle(.roundedBorder)
                            .font(.higBody)
                            .monospaced()
                            .disabled(busy)
                    }
                }
            }
            Text("Mounts missing a source or a target are dropped on save.")
                .font(.higFootnote)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Environment

    @ViewBuilder
    private var environmentGroup: some View {
        FormGroup("Environment") {
            labeled("Global profile") {
                Picker("Global profile", selection: .init(
                    get: { envProfileID },
                    set: { newValue in
                        envProfileID = newValue
                        // 프로파일이 바뀌면 키 목록 자체가 달라진다 — 두 목록을 모두 비운다
                        // (기존 앱 EnvBindingSelector와 동일).
                        selectedKeys = []
                        excludedKeys = []
                    })
                ) {
                    Text("None").tag("")
                    ForEach(profiles) { profile in
                        Text(profile.name).tag(profile.id)
                    }
                    // 저장된 프로파일이 삭제되었을 수 있다 — 태그가 없으면 Picker가
                    // 선택을 조용히 잃으므로 자리를 남겨 둔다.
                    if !envProfileID.isEmpty, !profiles.contains(where: { $0.id == envProfileID }) {
                        Text("(missing profile)").tag(envProfileID)
                    }
                }
                .labelsHidden()
                .font(.higBody)
                .disabled(busy)
            }

            if envProfileID.isEmpty {
                Text("Select a profile to inject its variables into this service.")
                    .font(.higFootnote)
                    .foregroundStyle(.secondary)
            } else {
                Toggle("Inject every variable", isOn: .init(
                    get: { selectAll },
                    set: { on in
                        selectAll = on
                        selectedKeys = []
                        excludedKeys = []
                    }))
                    .toggleStyle(.checkbox)
                    .font(.higBody)
                    .disabled(busy)

                if profileVars.isEmpty {
                    Text("This profile has no enabled variables.")
                        .font(.higFootnote)
                        .foregroundStyle(.secondary)
                } else {
                    // ponytail: 검색 필드와 높이 제한은 생략 — 폼 전체가 이미 스크롤된다.
                    ForEach(profileVars, id: \.key) { variable in
                        Toggle(isOn: .init(
                            get: { isSelected(variable.key) },
                            set: { _ in toggleKey(variable.key) })
                        ) {
                            HStack(spacing: 6) {
                                Text(variable.key).font(.higBody).monospaced().lineLimit(1)
                                if variable.secret {
                                    Image(systemName: "lock.fill")
                                        .font(.higFootnote)
                                        .foregroundStyle(.orange)
                                }
                                SourceBadge(source: variable.source)
                            }
                        }
                        .toggleStyle(.checkbox)
                        .disabled(busy)
                    }
                }
            }

            Divider()

            HStack {
                Text("Inline Variables").font(.higHeadline)
                Spacer()
                Button("Add Variable") {
                    envVars.append(Draft(item: EnvVarEntry(key: "", value: "", source: "manual")))
                }
                .disabled(busy)
            }
            if envVars.isEmpty {
                Text("No inline variables.").font(.higFootnote).foregroundStyle(.secondary)
            }
            ForEach($envVars) { $entry in
                HStack(spacing: 6) {
                    TextField("KEY", text: $entry.item.key)
                        .textFieldStyle(.roundedBorder)
                        .font(.higBody)
                        .monospaced()
                        .disabled(busy)

                    // secret이면 값을 화면에 남기지 않는다.
                    Group {
                        if entry.item.secret {
                            SecureField("value", text: $entry.item.value)
                        } else {
                            TextField("value", text: $entry.item.value)
                        }
                    }
                    .textFieldStyle(.roundedBorder)
                    .font(.higBody)
                    .monospaced()
                    .disabled(busy)

                    Toggle("Secret", isOn: secretBinding($entry))
                        .toggleStyle(.checkbox)
                        .font(.higBody)
                        // 좁은 행에서 라벨이 잘리지 않게 — 줄어드는 쪽은 두 텍스트 필드다.
                        .fixedSize()
                        .disabled(busy)

                    removeButton("variable") { envVars.removeAll { $0.id == entry.id } }
                }
            }
            Text("Inline variables override matching keys from the global profile.")
                .font(.higFootnote)
                .foregroundStyle(.secondary)
        }
    }

    private func isSelected(_ key: String) -> Bool {
        selectAll ? !excludedKeys.contains(key) : selectedKeys.contains(key)
    }

    /// select_all이면 제외 목록을, 아니면 포함 목록을 토글한다 (기존 앱과 동일 계약).
    private func toggleKey(_ key: String) {
        if selectAll {
            if excludedKeys.contains(key) { excludedKeys.remove(key) } else { excludedKeys.insert(key) }
        } else {
            if selectedKeys.contains(key) { selectedKeys.remove(key) } else { selectedKeys.insert(key) }
        }
    }

    /// secret을 끄면 마스킹 문자열이 평문 값으로 저장될 수 있다 — 그 경우 값을 비운다.
    private func secretBinding<Item: MaskableSecret>(
        _ row: Binding<Draft<Item>>
    ) -> Binding<Bool> {
        Binding(
            get: { row.wrappedValue.item.secret },
            set: { on in
                if !on, row.wrappedValue.item.value == secretMask {
                    row.wrappedValue.item.value = ""
                }
                row.wrappedValue.item.secret = on
            })
    }

    // MARK: - 저장

    /// 폼 → Service. 편집 대상이 아닌 필드는 원본을 그대로 옮긴다.
    /// 값은 전부 CLI 인자로 나가므로 공백만 남은 입력은 여기서 떨어낸다.
    private func buildService() -> Service {
        let cleanedVolumes = volumes.map(\.item)
            .map { mount in
                VolumeMount(
                    mountType: mount.mountType,
                    source: mount.source.trimmingCharacters(in: .whitespacesAndNewlines),
                    target: mount.target.trimmingCharacters(in: .whitespacesAndNewlines),
                    readonly: mount.readonly)
            }
            .filter { !$0.source.isEmpty && !$0.target.isEmpty }
        let cleanedEnvVars = envVars.map(\.item)
            .map { entry in
                var entry = entry
                entry.key = entry.key.trimmingCharacters(in: .whitespacesAndNewlines)
                return entry
            }
            .filter { !$0.key.isEmpty }
        return Service(
            id: service?.id ?? UUID().uuidString.lowercased(),
            name: trimmedName,
            isDefault: service?.isDefault ?? false,
            image: usesImage ? nilIfEmpty(image) : nil,
            dockerfile: usesImage ? nil : nilIfEmpty(dockerfile),
            ports: ports.map { $0.item.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty },
            volumes: cleanedVolumes.isEmpty ? nil : cleanedVolumes,
            workingDir: nilIfEmpty(workingDir),
            startupCommand: nilIfEmpty(startupCommand),
            remoteDebug: remoteDebug,
            // 파싱 실패는 저장된 값을 유지한다 — 오타 한 번에 포트가 조용히 바뀌면 안 된다.
            debugPort: UInt16(debugPort.trimmingCharacters(in: .whitespaces))
                ?? service?.debugPort ?? 9229,
            envVars: cleanedEnvVars,
            envBinding: ProjectEnvBinding(
                profileId: nilIfEmpty(envProfileID),
                selectAll: selectAll,
                selectedKeys: selectedKeys.sorted(),
                excludedKeys: excludedKeys.sorted()),
            network: service?.network,
            restart: restart == "no" ? nil : restart,
            dependsOn: dependsOn.sorted(),
            cpus: nilIfEmpty(cpus),
            memory: nilIfEmpty(memory),
            // Image 모드에서도 **지우지 않는다.** 섹션이 숨겨져 있어 사용자는 무엇을
            // 잃는지 볼 수 없고, 시크릿 build arg는 다시 입력해야 복구된다.
            // 오케스트레이터는 image 경로에서 build를 돌리지 않으니 남겨둬도 무해하다.
            buildArgs: cleanedBuildArgs)
    }

    /// 키가 빈 행은 버린다 (`--build-arg =v`는 CLI가 거부한다). 값은 그대로 —
    /// 앞뒤 공백이 의미 있는 경우가 있고, 시크릿은 마스크 상태로 나가 CRUD가 복원한다.
    private var cleanedBuildArgs: [BuildArg] {
        buildArgs.map(\.item)
            .map { BuildArg(key: $0.key.trimmingCharacters(in: .whitespaces),
                            value: $0.value, secret: $0.secret) }
            .filter { !$0.key.isEmpty }
    }

    private func nilIfEmpty(_ value: String) -> String? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private func save() {
        let built = buildService()
        let pid = projectId
        let creating = isNew
        busy = true
        error = nil
        runCLI({
            // 마스크 복원과 평문 시크릿 암호화는 ProjectCRUD가 저장 직전에 처리한다
            // (`reconcileServiceSecrets`) — 여기서 미리 손대면 두 번 도는 셈이 된다.
            if creating {
                _ = try ProjectCRUD.addService(projectId: pid, service: built)
            } else {
                _ = try ProjectCRUD.updateService(projectId: pid, service: built)
            }
        }, onError: {
            busy = false
            error = $0
        }) {
            busy = false
            dismiss()
            await onSaved()
        }
    }
}

/// `secret` 토글이 달린 행의 공통 모양 — 마스킹 해제 로직([secretBinding])을
/// EnvVarEntry와 BuildArg가 한 벌로 공유하기 위한 것.
protocol MaskableSecret {
    var value: String { get set }
    var secret: Bool { get set }
}

extension EnvVarEntry: MaskableSecret {}
extension BuildArg: MaskableSecret {}

// ─── 폼 프리미티브 (이 시트 전용) ───

/// 설정 그룹 — 11pt 대문자 헤더 + glass 카드 (DESIGN.md §18.1).
/// `SectionCard`는 페이지용 가로 여백(20pt)이 박혀 있어 시트 안에서는 폭이 두 번 깎인다.
private struct FormGroup<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title.uppercased())
                .font(.higSectionHeader)
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 8) {
                content
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .glassPanel(cornerRadius: 8)
        }
    }
}

extension ServiceEditSheet {
    /// 라벨 + 컨트롤 (§18.1 — 라벨과 컨트롤 사이 6pt 세로 간격).
    @ViewBuilder
    fileprivate func labeled<Content: View>(
        _ label: String, @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.higCallout).foregroundStyle(.secondary)
            content()
        }
    }

    fileprivate func removeButton(
        _ what: String, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: "trash")
        }
        .buttonStyle(.borderless)
        .disabled(busy)
        .help("Remove this \(what)")
        .accessibilityLabel("Remove this \(what)")
    }
}
