import SwiftUI
import ContainerKit

/// Registries 페이지 (기존 RegistrySettingsPanel 대응): 로그인된 레지스트리 목록,
/// 로그인 시트, 행 액션(sign out). 기본 레지스트리는 1.0.0에서 읽기 전용.
///
/// ponytail: 형제 뷰들의 `store.errorMessage` 표시는 뺐다 —
/// `RegistryService.settings()`는 CLI 실패를 삼키고 빈 목록을 돌려주므로
/// 절대 채워지지 않는 죽은 분기다.
struct RegistriesView: View {
    @State private var store = PollingStore(interval: .seconds(10)) { RegistryService.settings() }
    @State private var confirmation: DestructiveConfirmation?
    @State private var actionError: String?
    @State private var showLoginSheet = false

    private var registries: [String] { store.value?.registries ?? [] }
    private var defaultDomain: String { store.value?.defaultDomain ?? "" }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            PageHeader(
                "Registries",
                subtitle: registries.isEmpty
                    ? "Manage registry sign-ins"
                    : "\(registries.count) signed in"
            ) {
                Button("Sign In…") { showLoginSheet = true }
            }

            ScrollView {
                VStack(spacing: 12) {
                    if !defaultDomain.isEmpty {
                        SectionCard {
                            HStack {
                                Text("Default Registry").font(.higHeadline)
                                Spacer()
                            }
                        } rows: {
                            ListRow(
                                title: defaultDomain,
                                // ListRow의 subtitle은 lineLimit(1) — 한 줄에 맞게 짧게.
                                subtitle: "Read-only — 1.0.0 removed system property set."
                            ) {
                                Image(systemName: "globe")
                                    .font(.system(size: 16))
                                    .foregroundStyle(.secondary)
                            } badges: {
                            } actions: {
                            }
                        }
                    }

                    if registries.isEmpty {
                        EmptyState(
                            icon: "tray.full",
                            title: "No registries",
                            message: "Sign in to a registry to see it here.")
                    } else {
                        SectionCard {
                            HStack {
                                Text("Authenticated Registries").font(.higHeadline)
                                Text("\(registries.count)")
                                    .font(.higSubheadline)
                                    .foregroundStyle(.secondary)
                                Spacer()
                            }
                        } rows: {
                            ForEach(registries, id: \.self) { registry in
                                RegistryRow(
                                    registry: registry,
                                    onSignOut: { confirmSignOut(registry) })
                                if registry != registries.last {
                                    Divider().padding(.leading, 14)
                                }
                            }
                        }
                    }
                }
                .padding(.bottom, 16)
            }
        }
        .task { await store.run() }
        .sheet(isPresented: $showLoginSheet) {
            RegistryLoginSheet(onSignedIn: { await store.refresh() })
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
        .alert("Registry action failed", isPresented: .init(
            get: { actionError != nil }, set: { if !$0 { actionError = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(actionError ?? "")
        }
    }

    private func confirmSignOut(_ registry: String) {
        confirmation = DestructiveConfirmation(
            title: "Sign out of “\(registry)”?",
            message: "Stored credentials for this registry will be removed.",
            actionLabel: "Sign Out",
            action: { try RegistryService.logout(registry: registry) })
    }
}

/// 레지스트리 행 — tray 리딩 심볼 + 컨텍스트 메뉴/오버플로우 (§14.2 규칙).
struct RegistryRow: View {
    let registry: String
    let onSignOut: () -> Void

    var body: some View {
        ListRow(title: registry) {
            Image(systemName: "tray.full")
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
            .help("Registry actions")
            .accessibilityLabel("\(registry) actions")
        }
        .contextMenu { actionItems }
    }

    @ViewBuilder
    private var actionItems: some View {
        Button("Sign Out…", role: .destructive) { onSignOut() }
    }
}

/// 레지스트리 로그인 시트 — 비밀번호는 SecureField로만 받고 ContainerKit이
/// `--password-stdin`으로 넘긴다. 어떤 로그·에러 문구에도 보간하지 않는다.
struct RegistryLoginSheet: View {
    let onSignedIn: () async -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var registry = ""
    @State private var username = ""
    @State private var password = ""
    @State private var signingIn = false
    @State private var error: String?

    private var trimmedRegistry: String {
        registry.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var trimmedUsername: String {
        username.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var canSubmit: Bool {
        !trimmedRegistry.isEmpty && !trimmedUsername.isEmpty && !password.isEmpty && !signingIn
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Sign In to Registry").font(.higTitle3)

            Text("Credentials are stored by the Apple Container CLI, not in this app.")
                .font(.higCallout)
                .foregroundStyle(.secondary)

            // 로그인 중에는 입력만 잠근다 — Cancel은 살려둬야 느린 네트워크에서
            // 시트를 벗어날 수 있다.
            Group {
                TextField("Registry host (e.g. ghcr.io)", text: $registry)
                TextField("Username", text: $username)
                SecureField("Password or access token", text: $password)
            }
            .textFieldStyle(.roundedBorder)
            .font(.higBody)
            .disabled(signingIn)

            if let error {
                Text(error)
                    .font(.higCallout)
                    .foregroundStyle(.red)
            }

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(signingIn ? "Signing In…" : "Sign In") { signIn() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canSubmit)
            }
        }
        .padding(20)
        .frame(width: 360)
    }

    private func signIn() {
        let host = trimmedRegistry
        let user = trimmedUsername
        let secret = password
        signingIn = true
        error = nil
        runCLI(
            { try RegistryService.login(registry: host, username: user, password: secret) },
            onError: {
                signingIn = false
                error = $0
            }
        ) {
            signingIn = false
            dismiss()
            await onSignedIn()
        }
    }
}
