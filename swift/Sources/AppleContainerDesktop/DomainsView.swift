import SwiftUI
import ContainerKit

/// Domains 페이지 (기존 DnsDomains 대응): 컨테이너 내장 DNS 도메인 목록,
/// 추가 시트, 행 삭제.
///
/// 기존 React 화면의 "기본 도메인 지정" 라디오는 이식하지 않는다 — Apple Container
/// 1.0.0이 `system property set`을 제거해 값을 쓸 수 없다. 대신 하단 캡션으로
/// 읽기 전용임을 알린다 (DNSService.setDefault는 항상 throw).
struct DomainsView: View {
    /// DNSService.list()는 실패를 삼키고 빈 목록을 주므로 store.errorMessage는 항상 nil이다
    /// — 다른 화면과 달리 로드 에러 배너를 두지 않는다.
    @State private var store = PollingStore(interval: .seconds(5)) { DNSService.list() }
    @State private var confirmation: DestructiveConfirmation?
    @State private var actionError: String?
    @State private var showAdd = false

    private var dns: DNSList { store.value ?? DNSList(domains: [], defaultDomain: "") }

    private var subtitle: String {
        let count = dns.domains.count
        return "\(count) domain\(count == 1 ? "" : "s")"
    }

    /// 기본 도메인은 표시만 하고 바꿀 수 없다 (1.0.0 `property set` 제거).
    private var readOnlyNotice: String {
        let current = dns.defaultDomain.isEmpty ? "none" : dns.defaultDomain
        return "Default domain: \(current). " + SystemProperties.setUnsupported
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            PageHeader("Domains", subtitle: subtitle) {
                Button("Add…") { showAdd = true }
            }

            if dns.domains.isEmpty {
                EmptyState(
                    icon: "globe",
                    title: "No domains",
                    message: "Add a domain to route containers via short hostnames.")
            } else {
                ScrollView {
                    VStack(spacing: 12) {
                        SectionCard {
                            HStack {
                                Text("All Domains").font(.higHeadline)
                                Text("\(dns.domains.count)")
                                    .font(.higSubheadline)
                                    .foregroundStyle(.secondary)
                                Spacer()
                            }
                        } rows: {
                            ForEach(dns.domains, id: \.self) { domain in
                                DomainRow(
                                    domain: domain,
                                    isDefault: domain == dns.defaultDomain,
                                    onDelete: { confirmDelete(domain) })
                                if domain != dns.domains.last {
                                    Divider().padding(.leading, 14)
                                }
                            }
                        }
                    }
                    .padding(.bottom, 16)
                }
            }

            Text(readOnlyNotice)
                .font(.higFootnote)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 20)
                .padding(.bottom, 16)
        }
        .task { await store.run() }
        .sheet(isPresented: $showAdd) {
            DomainAddSheet(onCreated: { await store.refresh() })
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
        .alert("Domain action failed", isPresented: .init(
            get: { actionError != nil }, set: { if !$0 { actionError = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(actionError ?? "")
        }
    }

    private func confirmDelete(_ domain: String) {
        confirmation = DestructiveConfirmation(
            title: "Delete “\(domain)”?",
            message: "Removing a domain updates /etc/resolver, so macOS will ask for your "
                + "administrator password. This action cannot be undone.",
            actionLabel: "Delete",
            action: { try DNSService.delete(domain: domain) })
    }
}

/// 도메인 행 — globe 리딩 심볼 + 기본 도메인 표시 + 삭제 메뉴.
struct DomainRow: View {
    let domain: String
    let isDefault: Bool
    let onDelete: () -> Void

    var body: some View {
        ListRow(title: domain) {
            Image(systemName: "globe")
                .font(.system(size: 16))
                .foregroundStyle(isDefault ? Color.accentColor : .secondary)
        } badges: {
            // 색만으로 상태를 전달하지 않도록 아이콘+텍스트 (§19.1).
            if isDefault {
                Label("Default", systemImage: "checkmark.circle.fill")
                    .font(.higSubheadline)
                    .foregroundStyle(.secondary)
            }
        } actions: {
            Menu {
                actionItems
            } label: {
                Image(systemName: "ellipsis")
            }
            .menuStyle(.borderlessButton)
            .frame(width: 24)
            .help("Domain actions")
            .accessibilityLabel("\(domain) actions")
        }
        .contextMenu { actionItems }
    }

    @ViewBuilder
    private var actionItems: some View {
        Button("Delete…", role: .destructive) { onDelete() }
    }
}

/// 도메인 추가 시트 — `system dns create`가 `/etc/resolver`에 쓰기 때문에
/// 관리자 인증 다이얼로그가 뜬다. 그 사실을 시트에서 미리 알린다.
struct DomainAddSheet: View {
    let onCreated: () async -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var domain = ""
    @State private var error: String?
    /// 권한 프롬프트는 사용자가 응답할 때까지 몇 초에서 몇 분까지 열려 있다.
    /// 그 사이 Add를 다시 누르면 프롬프트가 중복으로 뜨므로 잠근다.
    @State private var isCreating = false

    private var trimmed: String {
        domain.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Add Domain").font(.higTitle3)

            TextField("e.g. dev, test, my-project", text: $domain)
                .textFieldStyle(.roundedBorder)
                .font(.higBody)

            Label(
                "Adding a domain updates /etc/resolver, so macOS will ask for your "
                    + "administrator password.",
                systemImage: "lock.shield")
                .font(.higCallout)
                .foregroundStyle(.secondary)

            if let error {
                Text(error)
                    .font(.higCallout)
                    .foregroundStyle(.red)
            }

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Add") { create() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(isCreating || !DNSService.isValidDomain(trimmed))
            }
        }
        .padding(20)
        .frame(width: 380)
    }

    private func create() {
        let newDomain = trimmed
        isCreating = true
        runCLI(
            { try DNSService.create(domain: newDomain) },
            onError: {
                // 권한 프롬프트 취소도 여기로 온다 — 잠금을 반드시 풀어야 재시도할 수 있다.
                isCreating = false
                error = $0
            }
        ) {
            dismiss()
            await onCreated()
        }
    }
}
