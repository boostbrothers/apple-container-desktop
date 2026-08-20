import SwiftUI
import ContainerKit

/// Settings 페이지 — 기존 ResourceSettingsPanel / TerminalSettings / UpdatePanel /
/// AppearanceSettings를 **한 화면의 섹션 카드**로 묶는다 (사이드바 하위 항목 없음).
struct SettingsView: View {
    /// 화면 진입 시 한 번만 읽는 스냅샷. 전부 블로킹 호출(CLI/sysctl/파일)이라
    /// 메인 액터에서 직접 부르지 않고 PollingStore(detached) 경유로만 읽는다.
    struct Snapshot: Sendable {
        let resources: ResourceSettings
        let host: HostInfo?
        /// sysctl 실패를 삼키지 않고 캡션으로 노출하기 위한 원문.
        let hostError: String?
        let version: String
        let appSettings: AppSettings

        static func load() -> Snapshot {
            var host: HostInfo?
            var hostError: String?
            do {
                host = try ResourceSettingsService.hostInfo()
            } catch {
                hostError = String(describing: error)
            }
            return Snapshot(
                resources: ResourceSettingsService.settings(),
                host: host,
                hostError: hostError,
                version: ContainerSystem.version(),
                appSettings: AppSettingsStore.load())
        }
    }

    /// 값은 Tauri 빌드와 공유하는 app-settings.json에 그대로 쓰이므로
    /// 기존 TERMINAL_PRESETS의 문자열을 유지한다 (macOS 후보만).
    private static let terminalPresets = ["Terminal", "iTerm", "Warp", "alacritty", "kitty", "wezterm"]
    private static let shellPresets = ["/bin/sh", "/bin/bash", "/bin/zsh"]

    // ponytail: 설정·버전은 갱신 압력이 없어 run() 대신 refresh() 1회만 호출한다
    // (interval은 쓰이지 않는다). 주기 갱신이 필요해지면 .task를 run()으로 바꾼다.
    @State private var store = PollingStore(interval: .seconds(60)) { Snapshot.load() }
    @State private var loaded = false
    @State private var terminal = ""
    @State private var shell = ""
    @State private var saved = AppSettings()
    @State private var saveError: String?

    /// 테마 값은 여기서 저장만 한다 — 실제 적용(App.swift의 preferredColorScheme)은
    /// 오케스트레이터가 연결한다.
    @AppStorage("apple-container-desktop-theme") private var theme = "system"

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            PageHeader("Settings", subtitle: "Resources, terminal, version and appearance")

            if loaded {
                ScrollView {
                    VStack(spacing: 12) {
                        resourcesCard
                        terminalCard
                        versionCard
                        appearanceCard
                    }
                    .padding(.bottom, 16)
                }
            } else {
                ProgressView()
                    .controlSize(.small)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .task {
            await store.refresh()
            if let settings = store.value?.appSettings {
                terminal = settings.terminal
                shell = settings.shell
                saved = settings
            }
            loaded = true
        }
        .alert("Failed to save settings", isPresented: .init(
            get: { saveError != nil }, set: { if !$0 { saveError = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(saveError ?? "")
        }
    }

    // MARK: - Resources (읽기 전용)

    private var resourcesCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionCard {
                HStack {
                    Text("Resources").font(.higHeadline)
                    Spacer()
                    Text(hostSummary).font(.higSubheadline).foregroundStyle(.secondary)
                }
            } rows: {
                valueRow("Container CPUs", store.value?.resources.containerCpus)
                Divider().padding(.leading, 14)
                valueRow("Container memory", store.value?.resources.containerMemory)
                Divider().padding(.leading, 14)
                valueRow("Builder CPUs", store.value?.resources.buildCpus)
                Divider().padding(.leading, 14)
                valueRow("Builder memory", store.value?.resources.buildMemory)
            }

            Text(SystemProperties.setUnsupported)
                .font(.higFootnote)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 20)

            if let hostError = store.value?.hostError {
                Text("Host info unavailable: \(hostError)")
                    .font(.higFootnote)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 20)
            }
        }
    }

    private var hostSummary: String {
        guard let host = store.value?.host else { return "Host info unavailable" }
        return "Host: \(host.cpus) CPUs, \(Int(host.memoryGiB)) GiB"
    }

    // MARK: - Terminal

    private var terminalCard: some View {
        SectionCard {
            HStack {
                Text("Terminal").font(.higHeadline)
                Spacer()
                Button("Save") { save() }
                    .disabled(!hasChanges)
            }
        } rows: {
            ListRow(
                title: "Terminal application",
                subtitle: "Opened when attaching a shell to a container."
            ) {
                Image(systemName: "terminal")
                    .font(.system(size: 16))
                    .foregroundStyle(.secondary)
            } badges: {
            } actions: {
                Picker("Terminal application", selection: $terminal) {
                    ForEach(terminalOptions, id: \.self) { Text($0).tag($0) }
                }
                .labelsHidden()
                .frame(width: 160)
                .accessibilityLabel("Terminal application")
            }

            Divider().padding(.leading, 14)

            ListRow(
                title: "Container shell",
                subtitle: "Shell used by container exec."
            ) {
                Image(systemName: "chevron.left.forwardslash.chevron.right")
                    .font(.system(size: 16))
                    .foregroundStyle(.secondary)
            } badges: {
            } actions: {
                Picker("Container shell", selection: $shell) {
                    ForEach(shellOptions, id: \.self) { Text($0).tag($0) }
                }
                .labelsHidden()
                .frame(width: 160)
                .accessibilityLabel("Container shell")
            }
        }
    }

    /// 저장된 값이 프리셋에 없으면(예: 기본값 "Terminal.app", 사용자 커스텀)
    /// 그대로 옵션에 넣는다 — 없으면 Picker가 빈 값으로 보인다.
    private var terminalOptions: [String] { options(Self.terminalPresets, current: terminal) }
    private var shellOptions: [String] { options(Self.shellPresets, current: shell) }

    private func options(_ presets: [String], current: String) -> [String] {
        current.isEmpty || presets.contains(current) ? presets : presets + [current]
    }

    private var hasChanges: Bool {
        terminal != saved.terminal || shell != saved.shell
    }

    private func save() {
        let newSettings = AppSettings(terminal: terminal, shell: shell)
        runCLI(
            { try AppSettingsStore.save(terminal: newSettings.terminal, shell: newSettings.shell) },
            onError: { saveError = $0 }
        ) {
            saved = newSettings
        }
    }

    // MARK: - Version

    private var versionCard: some View {
        SectionCard {
            HStack {
                Text("Version").font(.higHeadline)
                Spacer()
            }
        } rows: {
            valueRow("Apple Container CLI", store.value?.version)
        }
    }

    // MARK: - Appearance

    private var appearanceCard: some View {
        SectionCard {
            HStack {
                Text("Appearance").font(.higHeadline)
                Spacer()
            }
        } rows: {
            ListRow(
                title: "Theme",
                subtitle: "System follows the macOS appearance setting."
            ) {
                Image(systemName: "circle.lefthalf.filled")
                    .font(.system(size: 16))
                    .foregroundStyle(.secondary)
            } badges: {
            } actions: {
                Picker("Theme", selection: $theme) {
                    Text("Light").tag("light")
                    Text("Dark").tag("dark")
                    Text("System").tag("system")
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 220)
                .accessibilityLabel("Theme")
            }
        }
    }

    // MARK: - 공용 읽기 전용 행

    private func valueRow(_ label: String, _ value: String?) -> some View {
        let display = value.flatMap { $0.isEmpty ? nil : $0 } ?? "—"
        return ListRow(title: label) {
            EmptyView()
        } badges: {
        } actions: {
            Text(display)
                .font(.higBody)
                .monospaced()
                .foregroundStyle(.secondary)
        }
    }
}
