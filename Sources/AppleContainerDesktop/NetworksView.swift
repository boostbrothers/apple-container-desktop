import AppKit
import SwiftUI
import ContainerKit

/// Networks 페이지 (기존 NetworkList/NetworkCreate 대응): 목록, 생성 시트,
/// 행 액션(copy name/delete), prune. default 네트워크는 삭제 불가.
struct NetworksView: View {
    @State private var store = PollingStore(interval: .seconds(10)) { try Network.list() }
    @State private var confirmation: DestructiveConfirmation?
    @State private var actionError: String?
    @State private var showCreateSheet = false

    private var networks: [Network] { store.value ?? [] }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            PageHeader("Networks", subtitle: "\(networks.count) total") {
                Button("Create…") { showCreateSheet = true }

                Menu {
                    Button("Prune unused networks…", role: .destructive) {
                        confirmation = DestructiveConfirmation(
                            title: "Prune unused networks?",
                            message: "This removes all unused networks. This action cannot be undone.",
                            actionLabel: "Prune",
                            action: { _ = try Network.prune() })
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

            if networks.isEmpty {
                EmptyState(
                    icon: "network",
                    title: "No networks",
                    message: "Create a network to see it here.")
            } else {
                ScrollView {
                    SectionCard {
                        HStack {
                            Text("Networks").font(.higHeadline)
                            Text("\(networks.count)")
                                .font(.higSubheadline)
                                .foregroundStyle(.secondary)
                            Spacer()
                        }
                    } rows: {
                        ForEach(networks) { network in
                            NetworkRow(network: network, onAction: { performAction($0, on: network) })
                            if network != networks.last {
                                Divider().padding(.leading, 14)
                            }
                        }
                    }
                    .padding(.bottom, 16)
                }
            }
        }
        .task { await store.run() }
        .sheet(isPresented: $showCreateSheet) {
            NetworkCreateSheet(onCreated: { await store.refresh() })
        }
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
        .alert("Network action failed", isPresented: .init(
            get: { actionError != nil }, set: { if !$0 { actionError = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(actionError ?? "")
        }
    }

    enum RowAction {
        case copyName, delete
    }

    private func performAction(_ action: RowAction, on network: Network) {
        switch action {
        case .copyName:
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(network.name, forType: .string)
        case .delete:
            let id = network.id
            confirmation = DestructiveConfirmation(
                title: "Delete “\(network.name)”?",
                message: "This action cannot be undone.",
                actionLabel: "Delete",
                action: { try Network.delete(id) })
        }
    }
}

/// 네트워크 행 — leading 심볼 + "driver · scope" 메타 + IPv6 캡슐 뱃지.
struct NetworkRow: View {
    let network: Network
    let onAction: (NetworksView.RowAction) -> Void

    private var isDefault: Bool { network.id == "default" }

    private var meta: String {
        [network.driver, network.scope].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    var body: some View {
        ListRow(title: network.name, subtitle: meta) {
            Image(systemName: "network")
                .font(.system(size: 16))
                .foregroundStyle(.secondary)
        } badges: {
            if network.ipv6 {
                // ponytail: IPv6 캡슐은 프리미티브에 없어 인라인 (지시서 허용).
                Text("IPv6")
                    .font(.higFootnote)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(Color.secondary.opacity(0.12), in: Capsule())
            }
        } actions: {
            Menu {
                actionItems
            } label: {
                Image(systemName: "ellipsis")
            }
            .menuStyle(.borderlessButton)
            .frame(width: 24)
            .help("Network actions")
            .accessibilityLabel("\(network.name) actions")
        }
        .contextMenu { actionItems }
    }

    @ViewBuilder
    private var actionItems: some View {
        Button("Copy name") { onAction(.copyName) }
        Divider()
        Button("Delete…", role: .destructive) { onAction(.delete) }
            .disabled(isDefault)
    }
}

/// 네트워크 생성 시트 — name만 받는다 (1.0.0 network create는 --driver 미지원).
struct NetworkCreateSheet: View {
    let onCreated: @MainActor () async -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var error: String?
    @State private var isCreating = false

    private var trimmedName: String { name.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Create Network").font(.higTitle3)

            TextField("Name", text: $name)
                .textFieldStyle(.roundedBorder)
                .font(.higBody)
                .onSubmit(create)

            if let error {
                Text(error)
                    .font(.higCallout)
                    .foregroundStyle(.red)
            }

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Create", action: create)
                    .keyboardShortcut(.defaultAction)
                    .disabled(trimmedName.isEmpty || isCreating)
            }
        }
        .padding(20)
        .frame(width: 320)
    }

    private func create() {
        guard !trimmedName.isEmpty, !isCreating else { return }
        isCreating = true
        let name = trimmedName
        runCLI({ _ = try Network.create(name: name) }, onError: {
            error = $0
            isCreating = false
        }) {
            dismiss()
            await onCreated()
        }
    }
}
