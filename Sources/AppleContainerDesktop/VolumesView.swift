import AppKit
import SwiftUI
import ContainerKit

/// Volumes 페이지 (기존 VolumeList/VolumeCreate 대응): 목록, 생성 시트,
/// 행 액션(copy name/delete), prune.
struct VolumesView: View {
    @State private var store = PollingStore(interval: .seconds(10)) { try Volume.list() }
    @State private var confirmation: DestructiveConfirmation?
    @State private var actionError: String?
    @State private var showCreate = false

    private var volumes: [Volume] { store.value ?? [] }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            PageHeader("Volumes", subtitle: "\(volumes.count) total") {
                Button("Create…") { showCreate = true }

                Menu {
                    Button("Prune unused volumes…", role: .destructive) {
                        confirmation = DestructiveConfirmation(
                            title: "Prune unused volumes?",
                            message: "This removes all unused volumes. This action cannot be undone.",
                            actionLabel: "Prune",
                            action: { _ = try Volume.prune() })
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

            if volumes.isEmpty {
                EmptyState(
                    icon: "externaldrive",
                    title: "No volumes",
                    message: "Create a volume to see it here.")
            } else {
                ScrollView {
                    VStack(spacing: 12) {
                        SectionCard {
                            HStack {
                                Text("All Volumes").font(.higHeadline)
                                Text("\(volumes.count)")
                                    .font(.higSubheadline)
                                    .foregroundStyle(.secondary)
                                Spacer()
                            }
                        } rows: {
                            ForEach(volumes) { volume in
                                VolumeRow(
                                    volume: volume,
                                    onAction: { performAction($0, on: volume) })
                                if volume != volumes.last {
                                    Divider().padding(.leading, 14)
                                }
                            }
                        }
                    }
                    .padding(.bottom, 16)
                }
            }
        }
        .task { await store.run() }
        .sheet(isPresented: $showCreate) {
            VolumeCreateSheet(onCreated: { await store.refresh() })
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
        .alert("Volume action failed", isPresented: .init(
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

    private func performAction(_ action: RowAction, on volume: Volume) {
        let name = volume.name
        switch action {
        case .copyName:
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(name, forType: .string)
        case .delete:
            confirmation = DestructiveConfirmation(
                title: "Delete “\(name)”?",
                message: "This action cannot be undone.",
                actionLabel: "Delete",
                action: { try Volume.delete(name) })
        }
    }
}

/// 볼륨 행 — externaldrive 리딩 심볼 + 메타 + 컨텍스트 메뉴/오버플로우.
struct VolumeRow: View {
    let volume: Volume
    let onAction: (VolumesView.RowAction) -> Void

    private var meta: String {
        [volume.driver, volume.format, volume.size, volume.createdAt]
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }

    var body: some View {
        ListRow(title: volume.name, subtitle: meta) {
            Image(systemName: "externaldrive")
                .font(.system(size: 16))
                .foregroundStyle(.secondary)
        } badges: {
        } actions: {
            Menu {
                actionItems
            } label: {
                Image(systemName: "ellipsis")
            }
            .menuStyle(.borderlessButton)
            .frame(width: 24)
            .help("Volume actions")
            .accessibilityLabel("\(volume.name) actions")
        }
        .contextMenu { actionItems }
    }

    @ViewBuilder
    private var actionItems: some View {
        Button("Copy name") { onAction(.copyName) }
        Divider()
        Button("Delete…", role: .destructive) { onAction(.delete) }
    }
}

/// 볼륨 생성 시트 (기존 VolumeCreate 대응) — name만 받고 driver는 기본(local).
struct VolumeCreateSheet: View {
    let onCreated: () async -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var error: String?

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Create Volume").font(.higTitle3)

            TextField("Volume name", text: $name)
                .textFieldStyle(.roundedBorder)
                .font(.higBody)

            if let error {
                Text(error)
                    .font(.higCallout)
                    .foregroundStyle(.red)
            }

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Create") { create() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(trimmedName.isEmpty)
            }
        }
        .padding(20)
        .frame(width: 320)
    }

    private func create() {
        let volumeName = trimmedName
        runCLI({ try Volume.create(name: volumeName) }, onError: { error = $0 }) {
            dismiss()
            await onCreated()
        }
    }
}
