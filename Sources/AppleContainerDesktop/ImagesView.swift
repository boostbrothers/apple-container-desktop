import AppKit
import SwiftUI
import ContainerKit

/// SwiftUI.Image와의 이름 충돌 회피.
private typealias ContainerImage = ContainerKit.Image

/// Images 페이지 (기존 ImageList/ImagePull 대응): 목록 + Pull 시트 + delete/prune.
struct ImagesView: View {
    @State private var store = PollingStore(interval: .seconds(10)) { try ContainerImage.list() }
    @State private var confirmation: DestructiveConfirmation?
    @State private var actionError: String?
    @State private var showPullSheet = false

    private var images: [ContainerImage] { store.value ?? [] }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            PageHeader("Images", subtitle: "\(images.count) total") {
                Button("Pull…") { showPullSheet = true }

                Menu {
                    Button("Prune unused images…", role: .destructive) {
                        confirmation = DestructiveConfirmation(
                            title: "Prune unused images?",
                            message: "This removes all unused images. This action cannot be undone.",
                            actionLabel: "Prune",
                            action: { _ = try ContainerImage.prune() })
                    }
                } label: {
                    SwiftUI.Image(systemName: "ellipsis.circle")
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

            if images.isEmpty {
                EmptyState(
                    icon: "square.stack.3d.down.right",
                    title: "No images",
                    message: "Pull an image to see it here.")
            } else {
                ScrollView {
                    SectionCard {
                        HStack {
                            Text("All images").font(.higHeadline)
                            Text("\(images.count)")
                                .font(.higSubheadline)
                                .foregroundStyle(.secondary)
                            Spacer()
                        }
                    } rows: {
                        ForEach(images) { image in
                            ImageRow(image: image, onAction: { performAction($0, on: image) })
                            if image != images.last {
                                Divider().padding(.leading, 14)
                            }
                        }
                    }
                    .padding(.bottom, 16)
                }
            }
        }
        .task { await store.run() }
        .sheet(isPresented: $showPullSheet) {
            ImagePullSheet(onSuccess: { await store.refresh() })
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
        .alert("Image action failed", isPresented: .init(
            get: { actionError != nil }, set: { if !$0 { actionError = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(actionError ?? "")
        }
    }

    enum RowAction {
        case copyReference, delete
    }

    private func performAction(_ action: RowAction, on image: ContainerImage) {
        switch action {
        case .copyReference:
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString("\(image.repository):\(image.tag)", forType: .string)
        case .delete:
            let id = image.id
            confirmation = DestructiveConfirmation(
                title: "Delete “\(image.repository):\(image.tag)”?",
                message: "This action cannot be undone.",
                actionLabel: "Delete",
                action: { try ContainerImage.delete(id) })
        }
    }
}

/// 이미지 행 — repository 타이틀 + "tag · size · createdAt" 메타 (§14.2 규칙).
private struct ImageRow: View {
    let image: ContainerImage
    let onAction: (ImagesView.RowAction) -> Void

    private var meta: String {
        [image.tag, image.size, image.createdAt]
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }

    var body: some View {
        ListRow(title: image.repository, subtitle: meta) {
            SwiftUI.Image(systemName: "square.stack.3d.down.right")
                .font(.system(size: 16))
                .foregroundStyle(.secondary)
        } badges: {
            EmptyView()
        } actions: {
            Menu {
                actionItems
            } label: {
                SwiftUI.Image(systemName: "ellipsis")
            }
            .menuStyle(.borderlessButton)
            .frame(width: 24)
            .help("Image actions")
            .accessibilityLabel("\(image.repository) actions")
        }
        .contextMenu { actionItems }
    }

    @ViewBuilder
    private var actionItems: some View {
        Button("Copy reference") { onAction(.copyReference) }
        Divider()
        Button("Delete…", role: .destructive) { onAction(.delete) }
    }
}

/// Pull 시트 (기존 ImagePull 대응): 레퍼런스 입력 + 스트리밍 로그 + [Cancel][Pull].
private struct ImagePullSheet: View {
    let onSuccess: @MainActor () async -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var reference = ""
    @State private var log: [String] = []
    @State private var isPulling = false
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Pull image").font(.higTitle3)

            TextField("Image reference (e.g. nginx:latest)", text: $reference)
                .textFieldStyle(.roundedBorder)
                .font(.higBody)
                .disabled(isPulling)

            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(log.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(.system(size: 12, design: .monospaced))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(8)
            }
            .frame(maxHeight: .infinity)
            // 로그 본문은 콘텐츠 면이라 glass를 깔지 않는다 (DESIGN.md §11.6).
            // ContainerLogsView와 같은 솔리드 잉크 레이어 — 모노스페이스 가독성이 우선.
            .background(
                Color(nsColor: .textBackgroundColor),
                in: RoundedRectangle(cornerRadius: 12))
            .defaultScrollAnchor(.bottom)

            if let errorMessage {
                Text(errorMessage)
                    .font(.higCallout)
                    .foregroundStyle(.red)
            }

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(isPulling ? "Pulling…" : "Pull") { pull() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(isPulling
                        || reference.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 480, height: 340)
    }

    private func pull() {
        let ref = reference.trimmingCharacters(in: .whitespaces)
        isPulling = true
        errorMessage = nil
        log = []
        Task {
            // 라인당 Task를 띄우면 순서 보장이 없어 진행 로그가 뒤섞인다.
            // 단일 스트림으로 받아 순차 소비해야 순서가 유지된다.
            let (lines, continuation) = AsyncStream.makeStream(of: String.self)
            let consumer = Task { @MainActor in
                for await line in lines { log.append(line) }
            }
            defer { isPulling = false }
            do {
                let status = try await CLIProcess.runStreaming(
                    executable: ContainerCLI.binaryPath,
                    arguments: ["image", "pull", ref],
                    onLine: { continuation.yield($0) })
                continuation.finish()
                await consumer.value
                if status == 0 {
                    await onSuccess()
                    dismiss()
                } else {
                    errorMessage = "Pull failed (exit code \(status))."
                }
            } catch {
                continuation.finish()
                await consumer.value
                errorMessage = String(describing: error)
            }
        }
    }
}
