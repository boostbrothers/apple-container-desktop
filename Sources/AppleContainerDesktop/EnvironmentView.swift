import AppKit
import SwiftUI
import ContainerKit

/// Environment 페이지 (기존 EnvironmentPage + GlobalProfileSelector +
/// GlobalEnvVarTable + DotenvImport + GlobalInfisicalConfig 대응).
///
/// 프로파일 선택은 좌측 정렬 Picker 한 줄, 그 아래에 선택된 프로파일의 변수 테이블과
/// Infisical 섹션을 둔다 (요구사항의 "Picker나 목록" 중 Picker 쪽).
///
/// 폴링하지 않는다 — env 스토어는 이 화면 밖에서 바뀌지 않으므로 `.task`에서
/// `refresh()` 1회만 부르고, 변경 후에는 `mutate`가 명시적으로 다시 읽는다
/// (SettingsView와 같은 방식. interval은 쓰이지 않는다).
struct EnvironmentView: View {
    /// 화면 진입 스냅샷. `EnvStore.load()`는 파일 IO, `isInfisicalInstalled`는
    /// 디렉토리 조회라 둘 다 메인 액터 밖(PollingStore의 detached)에서만 읽는다.
    struct Snapshot: Sendable {
        /// **마스킹된** 프로파일 — 시크릿 평문은 눈 아이콘으로 건당 복호화한다.
        let profiles: [EnvProfile]
        let infisicalInstalled: Bool

        static func load() throws -> Snapshot {
            Snapshot(
                profiles: try EnvStore.load().profiles.map(EnvStore.maskProfileSecrets),
                infisicalInstalled: EnvStoreCRUD.isInfisicalInstalled)
        }
    }

    /// 시트는 하나만 뜬다 — `.sheet(isPresented:)`를 여러 개 겹치면 SwiftUI가
    /// 마지막 것만 표시하므로 enum + `.sheet(item:)`으로 단일화한다.
    private enum ActiveSheet: Int, Identifiable {
        case createProfile, renameProfile, addVariable, infisical
        var id: Int { rawValue }
    }

    @State private var store = PollingStore(interval: .seconds(60)) { try Snapshot.load() }
    @State private var selectedProfileID = ""
    @State private var activeSheet: ActiveSheet?
    @State private var confirmation: DestructiveConfirmation?
    @State private var actionError: String?
    /// 온디맨드 복호화 결과. 키는 `"<profileId>/<key>"` — 프로파일 id만으로
    /// 구분하지 않으면 같은 key를 가진 다른 프로파일에 남의 평문이 보인다.
    @State private var revealed: [String: String] = [:]
    @State private var infisicalBusy = false
    @State private var infisicalStatus: String?

    private var profiles: [EnvProfile] { store.value?.profiles ?? [] }
    private var infisicalInstalled: Bool { store.value?.infisicalInstalled ?? false }

    /// 삭제 후 선택이 사라지면 첫 프로파일로 흘러내린다 (별도 보정 코드 불필요).
    private var selectedProfile: EnvProfile? {
        profiles.first { $0.id == selectedProfileID } ?? profiles.first
    }

    /// `default` 프로파일은 CRUD가 개명·삭제를 모두 거부한다 — 버튼 단계에서 막아
    /// 피할 수 있는 에러 알림을 띄우지 않는다.
    private var canEditProfile: Bool {
        guard let profile = selectedProfile else { return false }
        return profile.name != "default"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            PageHeader("Environment", subtitle: subtitle) {
                Button("Add Variable…") { activeSheet = .addVariable }
                    .disabled(selectedProfile == nil)

                Menu {
                    profileMenuItems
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

            if store.value == nil {
                ProgressView()
                    .controlSize(.small)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let profile = selectedProfile {
                profilePicker
                content(for: profile)
            } else {
                EmptyState(
                    icon: "key",
                    title: "No environment profiles",
                    message: "Create a profile to manage shared variables and Infisical secrets.")
            }
        }
        .task { await store.refresh() }
        .sheet(item: $activeSheet) { sheet in
            sheetContent(sheet)
        }
        .confirmationDialog(
            confirmation?.title ?? "",
            isPresented: .init(get: { confirmation != nil }, set: { if !$0 { confirmation = nil } }),
            titleVisibility: .visible
        ) {
            if let confirmation {
                Button(confirmation.actionLabel, role: .destructive) {
                    mutate(confirmation.action)
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(confirmation?.message ?? "")
        }
        .alert("Environment action failed", isPresented: .init(
            get: { actionError != nil }, set: { if !$0 { actionError = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(actionError ?? "")
        }
    }

    private var subtitle: String? {
        guard let profile = selectedProfile else { return nil }
        let secrets = profile.envVars.filter { $0.secret }.count
        let base = "\(profile.envVars.count) variables"
        return secrets > 0 ? "\(base) · \(secrets) secrets" : base
    }

    // MARK: - 프로파일

    @ViewBuilder
    private var profileMenuItems: some View {
        Button("New Profile…") { activeSheet = .createProfile }
        Button("Rename Profile…") { activeSheet = .renameProfile }
            .disabled(!canEditProfile)
        Divider()
        Button("Import .env…") { importDotenv() }
            .disabled(selectedProfile == nil)
        Button("Export .env…") { exportDotenv() }
            .disabled(selectedProfile == nil)
        Divider()
        Button("Delete Profile…", role: .destructive) { confirmDeleteProfile() }
            .disabled(!canEditProfile)
    }

    private var profilePicker: some View {
        HStack(spacing: 8) {
            Picker("Profile", selection: .init(
                get: { selectedProfile?.id ?? "" },
                set: { selectedProfileID = $0 })
            ) {
                ForEach(profiles) { profile in
                    Text("\(profile.name) · \(profile.envVars.count)").tag(profile.id)
                }
            }
            .labelsHidden()
            .frame(width: 240)
            .accessibilityLabel("Environment profile")

            Spacer()
        }
        .padding(.horizontal, 20)
    }

    private func confirmDeleteProfile() {
        guard let profile = selectedProfile else { return }
        let id = profile.id
        confirmation = DestructiveConfirmation(
            title: "Delete profile “\(profile.name)”?",
            message: "Its variables and Infisical configuration are removed. "
                + "This action cannot be undone.",
            actionLabel: "Delete",
            action: { try EnvStoreCRUD.deleteProfile(id: id) })
    }

    // MARK: - 본문

    private func content(for profile: EnvProfile) -> some View {
        ScrollView {
            VStack(spacing: 12) {
                if profile.envVars.isEmpty {
                    EmptyState(
                        icon: "key",
                        title: "No environment variables",
                        message: "Add one manually, or import a .env file or an Infisical project.")
                } else {
                    variablesCard(profile)
                }
                infisicalCard(profile)
            }
            .padding(.bottom, 16)
        }
    }

    private func variablesCard(_ profile: EnvProfile) -> some View {
        // key+source가 같은 항목이 dotenv 재파싱으로 중복될 수 있어 offset을 id로 쓴다.
        let sorted = profile.envVars.sorted { ($0.key, $0.source) < ($1.key, $1.source) }
        return SectionCard {
            HStack {
                Text("Variables").font(.higHeadline)
                Text("\(sorted.count)")
                    .font(.higSubheadline)
                    .foregroundStyle(.secondary)
                Spacer()
            }
        } rows: {
            ForEach(Array(sorted.enumerated()), id: \.offset) { item in
                EnvVarRow(
                    variable: item.element,
                    revealedValue: revealed[revealKey(profile.id, item.element.key)],
                    onReveal: { reveal(profileID: profile.id, key: item.element.key) },
                    onHide: { revealed[revealKey(profile.id, item.element.key)] = nil },
                    onToggle: { enabled in
                        let entry = item.element
                        mutate {
                            _ = try EnvStoreCRUD.toggleVar(
                                profileId: profile.id, key: entry.key,
                                source: entry.source, enabled: enabled)
                        }
                    },
                    onRemove: { confirmRemove(item.element, in: profile) })
                if item.offset != sorted.count - 1 {
                    Divider().padding(.leading, 14)
                }
            }
        }
    }

    private func confirmRemove(_ variable: GlobalEnvVar, in profile: EnvProfile) {
        let id = profile.id
        let key = variable.key
        let source = variable.source
        confirmation = DestructiveConfirmation(
            title: "Remove “\(key)”?",
            message: "Removes the \(source) entry for this key. This action cannot be undone.",
            actionLabel: "Remove",
            action: { _ = try EnvStoreCRUD.removeVar(profileId: id, key: key, source: source) })
    }

    // MARK: - Infisical

    private func infisicalCard(_ profile: EnvProfile) -> some View {
        let configured = profile.infisicalConfig != nil
        let canRun = infisicalInstalled && configured && !infisicalBusy
        return SectionCard {
            HStack(spacing: 8) {
                Text("Infisical").font(.higHeadline)
                Spacer()
                if infisicalBusy {
                    ProgressView().controlSize(.small)
                } else if let infisicalStatus {
                    Text(infisicalStatus).font(.higFootnote).foregroundStyle(.secondary)
                }
                Button("Configure…") { activeSheet = .infisical }
                    .disabled(!infisicalInstalled || infisicalBusy)
                Button("Test") { testInfisical(profile) }
                    .disabled(!canRun)
                Button("Sync") { syncInfisical(profile) }
                    .disabled(!canRun)
            }
        } rows: {
            if !infisicalInstalled {
                ListRow(
                    title: "Infisical CLI not found",
                    subtitle: "brew install infisical/get-cli/infisical"
                ) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.system(size: 16))
                        .foregroundStyle(.orange)
                } badges: {
                } actions: {
                }
            } else if let config = profile.infisicalConfig {
                valueRow("Project ID", config.projectId)
                Divider().padding(.leading, 14)
                valueRow("Environment", config.environment)
                Divider().padding(.leading, 14)
                valueRow("Secret path", config.secretPath)
                Divider().padding(.leading, 14)
                valueRow("Auto-sync on start", config.autoSync ? "On" : "Off")
                Divider().padding(.leading, 14)
                // 토큰은 존재 여부만 — 마스킹된 값조차 행에 싣지 않는다.
                valueRow("Service token", (config.token ?? "").isEmpty ? "Not set" : "Stored")
            } else {
                ListRow(
                    title: "Not configured",
                    subtitle: "Configure a project to sync secrets into this profile."
                ) {
                    Image(systemName: "shield")
                        .font(.system(size: 16))
                        .foregroundStyle(.secondary)
                } badges: {
                } actions: {
                }
            }
        }
    }

    private func valueRow(_ label: String, _ value: String) -> some View {
        ListRow(title: label) {
            EmptyView()
        } badges: {
        } actions: {
            Text(value.isEmpty ? "—" : value)
                .font(.higBody)
                .monospaced()
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
        }
    }

    private func syncInfisical(_ profile: EnvProfile) {
        let id = profile.id
        infisicalBusy = true
        infisicalStatus = nil
        runCLI(
            { _ = try EnvStoreCRUD.syncInfisical(profileId: id) },
            onError: {
                infisicalBusy = false
                actionError = $0
            }
        ) {
            infisicalBusy = false
            infisicalStatus = "Synced"
            revealed = [:]
            await store.refresh()
        }
    }

    /// Bool을 돌려받아야 해서 `runCLI`(Void 전용) 대신 같은 방식의 detached hop을 쓴다.
    private func testInfisical(_ profile: EnvProfile) {
        let id = profile.id
        infisicalBusy = true
        infisicalStatus = nil
        Task {
            do {
                let ok = try await Task.detached {
                    try EnvStoreCRUD.testInfisical(profileId: id)
                }.value
                infisicalStatus = ok ? "Connection OK" : "Connection failed"
            } catch {
                // 에러 문구는 ContainerKit이 만든 것 — 토큰은 어디서도 보간하지 않는다.
                actionError = String(describing: error)
            }
            infisicalBusy = false
        }
    }

    // MARK: - dotenv

    private func importDotenv() {
        guard let id = selectedProfile?.id else { return }
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        // `.env`는 dot 파일이라 이걸 켜지 않으면 고를 수 없다. allowedContentTypes는
        // 지정하지 않는다 — .env에 대응하는 UTType이 없어 오히려 회색 처리된다.
        panel.showsHiddenFiles = true
        panel.prompt = "Import"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let path = url.path
        mutate { _ = try EnvStoreCRUD.importDotenv(profileId: id, filePath: path) }
    }

    private func exportDotenv() {
        guard let profile = selectedProfile else { return }
        let id = profile.id
        let panel = NSSavePanel()
        panel.canCreateDirectories = true
        // NSSavePanel은 마침표로 시작하는 파일명을 거부한다 — ".env"를 기본값으로 못 쓴다.
        panel.nameFieldStringValue = "\(profile.name).env"
        panel.prompt = "Export"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let path = url.path
        mutate { try EnvStoreCRUD.exportProfileToDotenv(profileId: id, filePath: path) }
    }

    // MARK: - 공통

    private func revealKey(_ profileID: String, _ key: String) -> String {
        "\(profileID)/\(key)"
    }

    /// 값을 돌려받아야 해서 `runCLI` 대신 같은 방식의 detached hop을 쓴다.
    private func reveal(profileID: String, key: String) {
        Task {
            do {
                let plaintext = try await Task.detached {
                    try EnvStoreCRUD.decryptSecret(profileId: profileID, key: key)
                }.value
                revealed[revealKey(profileID, key)] = plaintext
            } catch {
                actionError = String(describing: error)
            }
        }
    }

    /// 스토어를 바꾸는 모든 액션의 공통 꼬리. 실패는 alert로 올리고(삼키지 않음),
    /// 성공하면 드러난 평문을 버리고(값이 바뀌었을 수 있다) 다시 읽는다.
    private func mutate(_ work: @escaping @Sendable () throws -> Void) {
        runCLI(work, onError: { actionError = $0 }) {
            revealed = [:]
            await store.refresh()
        }
    }

    @ViewBuilder
    private func sheetContent(_ sheet: ActiveSheet) -> some View {
        switch sheet {
        case .createProfile:
            EnvProfileNameSheet(
                title: "New Profile",
                actionLabel: "Create",
                initialName: "",
                submit: { _ = try EnvStoreCRUD.createProfile(name: $0) },
                onCompleted: { name in
                    await store.refresh()
                    // createProfile은 이름을 trim + 소문자로 정규화해 저장한다.
                    let normalized = name
                        .trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                    if let created = profiles.first(where: { $0.name == normalized }) {
                        selectedProfileID = created.id
                    }
                })

        case .renameProfile:
            if let profile = selectedProfile {
                EnvProfileNameSheet(
                    title: "Rename Profile",
                    actionLabel: "Rename",
                    initialName: profile.name,
                    submit: { _ = try EnvStoreCRUD.renameProfile(
                        id: profile.id, newName: $0) },
                    onCompleted: { _ in await store.refresh() })
            }

        case .addVariable:
            if let profile = selectedProfile {
                EnvVarAddSheet(profileID: profile.id) {
                    revealed = [:]
                    await store.refresh()
                }
            }

        case .infisical:
            if let profile = selectedProfile {
                InfisicalConfigSheet(
                    profileID: profile.id,
                    config: profile.infisicalConfig
                ) {
                    await store.refresh()
                }
            }
        }
    }
}

// ─── 행 ───

/// 변수 행 — KEY(title) / VALUE(subtitle) / SOURCE(badge) / 눈·enabled·메뉴(actions).
struct EnvVarRow: View {
    let variable: GlobalEnvVar
    /// nil이면 마스킹 상태.
    let revealedValue: String?
    let onReveal: () -> Void
    let onHide: () -> Void
    let onToggle: (Bool) -> Void
    let onRemove: () -> Void

    private var isRevealed: Bool { revealedValue != nil }

    /// 스토어에서 온 값은 이미 마스킹되어 있다 (`EnvStore.maskProfileSecrets`).
    private var displayValue: String { revealedValue ?? variable.value }

    var body: some View {
        ListRow(title: variable.key, subtitle: displayValue) {
            Image(systemName: variable.secret ? "lock.fill" : "equal.square")
                .font(.system(size: 16))
                .foregroundStyle(variable.secret ? Color.orange : Color.secondary)
        } badges: {
            SourceBadge(source: variable.source)
        } actions: {
            if variable.secret {
                Button { isRevealed ? onHide() : onReveal() } label: {
                    Image(systemName: isRevealed ? "eye.slash" : "eye")
                }
                .buttonStyle(.borderless)
                .help(isRevealed ? "Hide value" : "Reveal value")
                .accessibilityLabel(
                    isRevealed ? "Hide value of \(variable.key)"
                        : "Reveal value of \(variable.key)")
            }

            Toggle("Enabled", isOn: .init(get: { variable.enabled }, set: { onToggle($0) }))
                .toggleStyle(.switch)
                .controlSize(.mini)
                .labelsHidden()
                .help(variable.enabled ? "Disable this source" : "Enable this source")
                .accessibilityLabel("\(variable.key) enabled")

            Menu {
                actionItems
            } label: {
                Image(systemName: "ellipsis")
            }
            .menuStyle(.borderlessButton)
            .frame(width: 24)
            .help("Variable actions")
            .accessibilityLabel("\(variable.key) actions")
        }
        .opacity(variable.enabled ? 1 : 0.5)
        .contextMenu { actionItems }
    }

    @ViewBuilder
    private var actionItems: some View {
        Button("Remove…", role: .destructive) { onRemove() }
    }
}

/// source 뱃지. `StatusBadge`는 컨테이너 상태 어휘 전용이라
/// (manual/dotenv/infisical에는 questionmark 아이콘이 붙는다) 여기서만 쓰는 캡슐을 둔다.
struct SourceBadge: View {
    let source: String

    private var tint: Color {
        switch source {
        case "infisical": .green
        case "dotenv": .blue
        default: Color.secondary
        }
    }

    var body: some View {
        Text(source)
            .font(.higFootnote)
            .foregroundStyle(tint)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(tint.opacity(0.12), in: Capsule())
            .accessibilityLabel("Source: \(source)")
    }
}

// ─── 시트 ───

/// 프로파일 생성·개명 공용 시트. 형제 시트들처럼 mutation을 **시트 안에서** 실행해
/// 실패 문구를 입력값과 함께 그 자리에 보여주고, 성공했을 때만 닫는다.
struct EnvProfileNameSheet: View {
    let title: String
    let actionLabel: String
    let submit: @Sendable (String) throws -> Void
    let onCompleted: (String) async -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var busy = false
    @State private var error: String?

    init(
        title: String, actionLabel: String, initialName: String,
        submit: @escaping @Sendable (String) throws -> Void,
        onCompleted: @escaping (String) async -> Void
    ) {
        self.title = title
        self.actionLabel = actionLabel
        self.submit = submit
        self.onCompleted = onCompleted
        _name = State(initialValue: initialName)
    }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.higTitle3)

            TextField("Profile name", text: $name)
                .textFieldStyle(.roundedBorder)
                .font(.higBody)
                .disabled(busy)

            Text("Names are stored lowercased and must be unique.")
                .font(.higCallout)
                .foregroundStyle(.secondary)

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
                Button(actionLabel) { perform() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(trimmedName.isEmpty || busy)
            }
        }
        .padding(20)
        .frame(width: 340)
    }

    private func perform() {
        let submitted = trimmedName
        let action = submit
        busy = true
        error = nil
        runCLI(
            { try action(submitted) },
            onError: {
                busy = false
                error = $0
            }
        ) {
            busy = false
            dismiss()
            await onCompleted(submitted)
        }
    }
}

/// 변수 추가 시트 — key/value + secret 체크박스 (§15.4: 즉시 적용이 아닌 폼은 체크박스).
struct EnvVarAddSheet: View {
    let profileID: String
    let onAdded: () async -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var key = ""
    @State private var value = ""
    @State private var secret = false
    @State private var busy = false
    @State private var error: String?

    private var trimmedKey: String {
        key.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Add Variable").font(.higTitle3)

            TextField("KEY", text: $key)
                .textFieldStyle(.roundedBorder)
                .font(.higBody)
                .monospaced()
                .disabled(busy)

            // secret이면 값도 화면에 남기지 않는다.
            Group {
                if secret {
                    SecureField("VALUE", text: $value)
                } else {
                    TextField("VALUE", text: $value)
                }
            }
            .textFieldStyle(.roundedBorder)
            .font(.higBody)
            .monospaced()
            .disabled(busy)

            Toggle("Store as encrypted secret", isOn: $secret)
                .toggleStyle(.checkbox)
                .font(.higBody)
                .disabled(busy)

            Text("Added as a `manual` entry. An existing manual entry with the same key "
                + "is replaced.")
                .font(.higCallout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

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
                Button("Add") { add() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(trimmedKey.isEmpty || busy)
            }
        }
        .padding(20)
        .frame(width: 400)
    }

    private func add() {
        let entry = GlobalEnvVar(
            key: trimmedKey, value: value, source: "manual", secret: secret,
            sourceFile: nil, enabled: true)
        let id = profileID
        busy = true
        error = nil
        runCLI(
            { _ = try EnvStoreCRUD.addVar(profileId: id, entry: entry) },
            onError: {
                busy = false
                error = $0
            }
        ) {
            busy = false
            dismiss()
            await onAdded()
        }
    }
}

/// Infisical 설정 시트. 토큰은 SecureField로만 받고, 마스킹 플레이스홀더를 그대로
/// 되돌려보내면 ContainerKit이 기존 암호문을 보존한다 (`EnvStoreCRUD.preservingToken`).
/// 어떤 로그·에러 문구에도 토큰을 보간하지 않는다.
struct InfisicalConfigSheet: View {
    let profileID: String
    /// 마스킹된 설정 — 토큰이 있으면 값은 `secretMask`다.
    let config: InfisicalConfig?
    let onSaved: () async -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var projectID: String
    @State private var environment: String
    @State private var secretPath: String
    @State private var autoSync: Bool
    @State private var token: String
    @State private var busy = false
    @State private var error: String?

    init(profileID: String, config: InfisicalConfig?, onSaved: @escaping () async -> Void) {
        self.profileID = profileID
        self.config = config
        self.onSaved = onSaved
        _projectID = State(initialValue: config?.projectId ?? "")
        _environment = State(initialValue: config?.environment ?? "dev")
        _secretPath = State(initialValue: config?.secretPath ?? "/")
        _autoSync = State(initialValue: config?.autoSync ?? false)
        _token = State(initialValue: config?.token ?? "")
    }

    private var trimmedProjectID: String {
        projectID.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Infisical").font(.higTitle3)

            Group {
                TextField("Project ID", text: $projectID)
                TextField("Environment (e.g. dev)", text: $environment)
                TextField("Secret path", text: $secretPath)
                SecureField("Service token", text: $token)
            }
            .textFieldStyle(.roundedBorder)
            .font(.higBody)
            .monospaced()
            .disabled(busy)

            Text("The token is stored encrypted. Leave it unchanged to keep the stored one.")
                .font(.higCallout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Toggle("Auto-sync on start", isOn: $autoSync)
                .toggleStyle(.checkbox)
                .font(.higBody)
                .disabled(busy)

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
                Button("Save") { save() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(trimmedProjectID.isEmpty || busy)
            }
        }
        .padding(20)
        .frame(width: 420)
    }

    private func save() {
        // profile_mapping은 글로벌 프로파일이 쓰지 않지만 저장된 값을 지우지 않는다.
        let updated = InfisicalConfig(
            projectId: trimmedProjectID,
            environment: environment.trimmingCharacters(in: .whitespacesAndNewlines),
            secretPath: secretPath.trimmingCharacters(in: .whitespacesAndNewlines),
            autoSync: autoSync,
            profileMapping: config?.profileMapping ?? [:],
            token: token.isEmpty ? nil : token)
        let id = profileID
        busy = true
        error = nil
        runCLI(
            { _ = try EnvStoreCRUD.configureInfisical(profileId: id, config: updated) },
            onError: {
                busy = false
                error = $0
            }
        ) {
            busy = false
            dismiss()
            await onSaved()
        }
    }
}
