import AppKit
import SwiftUI
import ContainerKit

/// Container inspect 화면 (기존 ContainerDetail 대응): Overview / Environment /
/// Mounts / Network / Raw 5탭. 상세와 stats를 각각 5초 폴링해 상태 변화를 반영한다.
struct ContainerInspectView: View {
    enum Tab: String, CaseIterable, Identifiable {
        case overview = "Overview"
        case environment = "Environment"
        case mounts = "Mounts"
        case network = "Network"
        case raw = "Raw"
        var id: String { rawValue }
    }

    let containerID: String

    // 스토어는 containerID로 키된 .task에서 만든다 — init에서 만들면 부모가 뷰 identity를
    // 유지한 채 다른 컨테이너를 넘길 때 옛 id를 계속 폴링한다.
    @State private var detailStore: PollingStore<ContainerDetail>?
    @State private var statsStore: PollingStore<ContainerStats?>?
    @State private var tab: Tab = .overview

    private var detail: ContainerDetail? { detailStore?.value }
    private var stats: ContainerStats? { statsStore?.value ?? nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            PageHeader(
                detail?.name ?? containerID,
                subtitle: detail.flatMap { $0.image.isEmpty ? nil : $0.image }
            ) {
                if let detail {
                    StatusBadge(state: detail.state)
                }
            }

            Picker("Tab", selection: $tab) {
                ForEach(Tab.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 440)
            .padding(.horizontal, 20)
            .accessibilityLabel("Inspect section")

            // 첫 로드 성공 후의 폴링 실패도 드러나야 한다 (컨테이너 삭제 등).
            if let error = detailStore?.errorMessage {
                Text(error)
                    .font(.higCallout)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 20)
            }

            if let detail {
                switch tab {
                case .overview: overview(detail)
                case .environment: environment(detail)
                case .mounts: mounts(detail)
                case .network: network(detail)
                case .raw: raw(detail)
                }
            } else if detailStore?.errorMessage != nil {
                EmptyState(icon: "exclamationmark.triangle", title: "Inspect failed")
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .task(id: containerID) {
            let id = containerID
            let store = PollingStore(interval: .seconds(5)) { try Container.inspect(id) }
            detailStore = store
            await store.run()
        }
        .task(id: containerID) {
            let id = containerID
            let store = PollingStore<ContainerStats?>(interval: .seconds(5)) {
                // 정지 컨테이너의 stats는 빈 배열 → emptyResult. 정상 경로이므로 nil로 접는다.
                do { return try Container.stats(id) } catch ContainerCLIError.emptyResult(_) { return nil }
            }
            statsStore = store
            await store.run()
        }
    }

    // ─── Overview ───

    @ViewBuilder
    private func overview(_ detail: ContainerDetail) -> some View {
        ScrollView {
            VStack(spacing: 12) {
                SectionCard {
                    CardHeader("Details")
                } rows: {
                    FieldList(fields: [
                        ("ID", detail.id),
                        ("Image", detail.image),
                        ("State", detail.state),
                        ("Status", detail.status),
                        ("Created", detail.created),
                        ("Platform", detail.platform),
                        ("Entrypoint", detail.entrypoint),
                        ("Command", detail.cmd),
                        ("Hostname", detail.hostname),
                        ("Working dir", detail.workingDir),
                        ("User", detail.user),
                        ("Restart policy", detail.restartPolicy),
                        ("PID", detail.pid.map(String.init) ?? ""),
                    ])
                }

                SectionCard {
                    CardHeader("Stats")
                } rows: {
                    if let stats {
                        FieldList(fields: [
                            ("CPU", stats.cpuPercent),
                            ("Memory", "\(stats.memoryUsage) / \(stats.memoryLimit) (\(stats.memoryPercent))"),
                            ("Net I/O", stats.netIO),
                            ("Block I/O", stats.blockIO),
                            ("Processes", stats.pids),
                        ])
                    } else if detail.state != "running" {
                        statsNote("Stats available while the container is running.")
                    } else if statsStore?.errorMessage != nil {
                        // 실행 중인데 값이 없다 = 실제 실패. 원문 대신 상태만 알린다.
                        statsNote("Stats unavailable.")
                    } else {
                        ProgressView()
                            .controlSize(.small)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                    }
                }

                if !detail.ports.isEmpty {
                    portsCard(detail.ports)
                }

                if !detail.labels.isEmpty {
                    SectionCard {
                        CardHeader("Labels", count: detail.labels.count)
                    } rows: {
                        FieldList(
                            fields: detail.labels.map { ($0.key, $0.value) },
                            labelWidth: 180,
                            // 값이 빈 라벨도 헤더 개수에 잡히므로 숨기면 개수가 어긋난다.
                            dropEmpty: false)
                    }
                }
            }
            .padding(.bottom, 16)
        }
    }

    private func statsNote(_ text: String) -> some View {
        Text(text)
            .font(.higCallout)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
    }

    // ─── Environment ───

    @ViewBuilder
    private func environment(_ detail: ContainerDetail) -> some View {
        if detail.envVars.isEmpty {
            EmptyState(
                icon: "key",
                title: "No environment variables",
                message: "This container was started without environment variables.")
        } else {
            ScrollView {
                SectionCard {
                    CardHeader("Environment", count: detail.envVars.count)
                } rows: {
                    FieldList(
                        fields: detail.envVars.map { entry in
                            // "KEY=VALUE" — 값에 '='가 있어도 첫 '='만 구분자.
                            guard let split = entry.firstIndex(of: "=") else { return (entry, "") }
                            return (String(entry[entry.startIndex..<split]),
                                    String(entry[entry.index(after: split)...]))
                        },
                        labelWidth: 180,
                        // 빈 값(`FOO=`)도 실제 env이므로 숨기지 않는다.
                        dropEmpty: false)
                }
                .padding(.bottom, 16)
            }
        }
    }

    // ─── Mounts ───

    @ViewBuilder
    private func mounts(_ detail: ContainerDetail) -> some View {
        if detail.mounts.isEmpty {
            EmptyState(icon: "externaldrive", title: "No mounts")
        } else {
            ScrollView {
                SectionCard {
                    CardHeader("Mounts", count: detail.mounts.count)
                } rows: {
                    // ListRow는 1줄 truncate라 마운트 경로가 잘리고 복사할 방법도 없다.
                    FieldList(
                        fields: detail.mounts.map { mount in
                            (mount.mountType,
                             [mount.source, mount.destination]
                                .filter { !$0.isEmpty }
                                .joined(separator: " → "))
                        },
                        labelWidth: 90,
                        dropEmpty: false)
                }
                .padding(.bottom, 16)
            }
        }
    }

    // ─── Network ───

    @ViewBuilder
    private func network(_ detail: ContainerDetail) -> some View {
        if detail.networks.isEmpty && detail.ports.isEmpty {
            EmptyState(
                icon: "network",
                title: "No network attachments",
                message: "Networks appear while the container is running.")
        } else {
            ScrollView {
                VStack(spacing: 12) {
                    ForEach(Array(detail.networks.enumerated()), id: \.offset) { _, net in
                        SectionCard {
                            CardHeader(net.name.isEmpty ? "Network" : net.name)
                        } rows: {
                            FieldList(fields: [
                                ("Hostname", net.hostname),
                                ("IP address", net.ipAddress),
                                ("Gateway", net.gateway),
                                ("MAC address", net.macAddress),
                            ])
                        }
                    }

                    if !detail.ports.isEmpty {
                        portsCard(detail.ports)
                    }
                }
                .padding(.bottom, 16)
            }
        }
    }

    private func portsCard(_ ports: [PortBinding]) -> some View {
        SectionCard {
            CardHeader("Published ports", count: ports.count)
        } rows: {
            FieldList(
                fields: ports.map { port in
                    ("\(port.hostPort)/\(port.proto)", "→ container \(port.containerPort)")
                },
                labelWidth: 120)
        }
    }

    // ─── Raw ───

    private func raw(_ detail: ContainerDetail) -> some View {
        SectionCard {
            HStack {
                Text("Raw JSON").font(.higHeadline)
                Spacer()
                Button {
                    copyToPasteboard(detail.rawJSON)
                } label: {
                    Image(systemName: "doc.on.doc")
                }
                .buttonStyle(.borderless)
                .help("Copy raw JSON")
                .accessibilityLabel("Copy raw JSON")
            }
        } rows: {
            ScrollView([.horizontal, .vertical]) {
                Text(detail.rawJSON)
                    .font(.system(size: 11, design: .monospaced))
                    .textSelection(.enabled)
                    .padding(14)
            }
        }
        .padding(.bottom, 16)
    }
}

// ─── 이 화면 전용 보조 뷰 (프리미티브로 부족한 라벨/값 행) ───

private func copyToPasteboard(_ value: String) {
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(value, forType: .string)
}

/// SectionCard 헤더 — ContainersView의 "타이틀 + 개수" 헤더와 동일한 모양.
private struct CardHeader: View {
    let title: String
    var count: Int?

    init(_ title: String, count: Int? = nil) {
        self.title = title
        self.count = count
    }

    var body: some View {
        HStack {
            Text(title).font(.higHeadline)
            if let count {
                Text("\(count)")
                    .font(.higSubheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
    }
}

/// 라벨/값 행. ListRow는 1줄 truncate라 긴 값(JSON 라벨, env)에는 맞지 않아 별도로 둔다.
private struct DetailRow: View {
    let label: String
    let value: String
    var labelWidth: CGFloat = 110

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(label)
                .font(.higSubheadline)
                .foregroundStyle(.secondary)
                .frame(width: labelWidth, alignment: .leading)
            Text(value)
                .font(.higBody)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .contentShape(Rectangle())
        .contextMenu {
            Button("Copy value") { copyToPasteboard(value) }
        }
    }
}

/// 빈 값 항목은 기본적으로 생략하고(Overview 규칙) 구분선을 끼워 렌더.
private struct FieldList: View {
    let fields: [(label: String, value: String)]
    var labelWidth: CGFloat = 110
    var dropEmpty = true

    var body: some View {
        let visible = dropEmpty ? fields.filter { !$0.value.isEmpty } : fields
        VStack(spacing: 0) {
            ForEach(Array(visible.enumerated()), id: \.offset) { index, field in
                if index > 0 { Divider().padding(.leading, 14) }
                DetailRow(label: field.label, value: field.value, labelWidth: labelWidth)
            }
        }
    }
}
