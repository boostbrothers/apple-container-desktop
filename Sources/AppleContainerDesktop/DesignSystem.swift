import SwiftUI

// DESIGN.md의 HIG 규칙을 코드로 고정한 프리미티브 계층.
// 새 화면은 반드시 여기 컴포넌트를 먼저 찾고, 없을 때만 추가한다 (CLAUDE.md 규칙).

// ─── §18.4 macOS Dynamic Type 스케일 ───

extension Font {
    static let higLargeTitle = Font.system(size: 26, weight: .semibold)
    static let higTitle1 = Font.system(size: 22, weight: .semibold)
    static let higTitle2 = Font.system(size: 17, weight: .semibold)
    static let higTitle3 = Font.system(size: 15, weight: .semibold)
    static let higHeadline = Font.system(size: 13, weight: .semibold)
    static let higBody = Font.system(size: 13)
    static let higCallout = Font.system(size: 12)
    static let higSubheadline = Font.system(size: 11)
    static let higFootnote = Font.system(size: 10)
    /// Sidebar/FormSection 헤더 — 11pt uppercase semibold.
    static let higSectionHeader = Font.system(size: 11, weight: .semibold)
}

// ─── §11 Liquid Glass / 머티리얼 ───
// macOS 26+는 네이티브 glassEffect, 이전은 vibrancy 머티리얼 (DESIGN.md §11 허용 폴백).
// Reduce Transparency가 켜지면 솔리드 배경으로 강제 폴백 (§11.4).

struct GlassPanel: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    var cornerRadius: CGFloat = 12

    func body(content: Content) -> some View {
        if reduceTransparency {
            content.background(
                RoundedRectangle(cornerRadius: cornerRadius)
                    .fill(Color(nsColor: .windowBackgroundColor)))
        } else {
            // glassEffect는 런타임 가드(#available)만으로는 부족하고 macOS 26 SDK가 있어야 컴파일된다.
            // FoundationModels는 macOS 26 SDK에서 처음 등장하므로 SDK 세대 판별용으로 쓴다
            // (컴파일러 버전은 swift.org 툴체인 + 구버전 SDK 조합에서 틀린다).
            // CI 러너에 구버전 SDK만 있어도 빌드가 되게 하려는 것 — 로컬(macOS 26)에선 항상 네이티브 glass.
            #if canImport(FoundationModels)
            if #available(macOS 26.0, *) {
                content.glassEffect(in: .rect(cornerRadius: cornerRadius))
            } else {
                content.background(
                    .ultraThinMaterial,
                    in: RoundedRectangle(cornerRadius: cornerRadius))
            }
            #else
            content.background(
                .ultraThinMaterial,
                in: RoundedRectangle(cornerRadius: cornerRadius))
            #endif
        }
    }
}

extension View {
    func glassPanel(cornerRadius: CGFloat = 12) -> some View {
        modifier(GlassPanel(cornerRadius: cornerRadius))
    }
}

/// 인접한 glass 표면을 한 덩어리로 묶는다 (§11.8) — 안 묶으면 각 패널이 배경을 따로
/// 샘플링해 블렌딩이 에러 없이 조용히 빠진다.
/// 구버전 SDK/OS에선 자식을 그대로 반환한다 — 폴백이 뷰 트리를 쪼개지 않게 하는 것이
/// 이 래퍼의 존재 이유다 (§11.5, 게이트 패턴은 `GlassPanel`과 동일).
/// `GlassEffectContainer.init`이 `@MainActor`라 래퍼도 메인 액터에 고정한다 (뷰 body에서만 부른다).
@MainActor
@ViewBuilder
func glassCluster<Content: View>(
    spacing: CGFloat = 16, @ViewBuilder content: () -> Content
) -> some View {
    #if canImport(FoundationModels)
    if #available(macOS 26.0, *) {
        GlassEffectContainer(spacing: spacing) { content() }
    } else {
        content()
    }
    #else
    content()
    #endif
}

// ─── 상태 뱃지 (§16.3 — 색+아이콘 동시 제공, 색 의존 금지) ───

struct StatusBadge: View {
    let state: String

    private var spec: (symbol: String, tint: Color, label: String) {
        switch state {
        case "running": ("play.circle.fill", .green, "Running")
        case "stopped": ("stop.circle", .secondary.opacity(1), "Stopped")
        case "paused": ("pause.circle", .yellow, "Paused")
        case "not_created": ("circle.dashed", .secondary.opacity(1), "Not created")
        default: ("questionmark.circle", .secondary.opacity(1), state.isEmpty ? "Unknown" : state)
        }
    }

    var body: some View {
        Label(spec.label, systemImage: spec.symbol)
            .font(.higSubheadline)
            .foregroundStyle(spec.tint)
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background(spec.tint.opacity(0.12), in: Capsule())
            .accessibilityLabel("상태: \(spec.label)")
    }
}

// ─── 페이지 헤더 (PageHeader 대응) ───

struct PageHeader<Actions: View>: View {
    let title: String
    var subtitle: String?
    @ViewBuilder var actions: Actions

    init(_ title: String, subtitle: String? = nil, @ViewBuilder actions: () -> Actions = { EmptyView() }) {
        self.title = title
        self.subtitle = subtitle
        self.actions = actions()
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.higTitle1)
                if let subtitle {
                    Text(subtitle).font(.higCallout).foregroundStyle(.secondary)
                }
            }
            Spacer()
            actions
        }
        .padding(.horizontal, 20)
        .padding(.top, 16)
    }
}

// ─── 빈 상태 (EmptyState 대응) ───

struct EmptyState: View {
    let icon: String
    let title: String
    var message: String?

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 56))
                .foregroundStyle(.tertiary)
                .symbolRenderingMode(.hierarchical)
            Text(title).font(.higTitle3)
            if let message {
                Text(message).font(.higCallout).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(32)
    }
}

// ─── 그룹 카드 (SectionCard 대응) ───

struct SectionCard<Header: View, Rows: View>: View {
    @ViewBuilder var header: Header
    @ViewBuilder var rows: Rows

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
            Divider()
            rows
        }
        .glassPanel()
        .padding(.horizontal, 20)
    }
}

// ─── 행 (ListRow 대응 — leading/title/meta/actions 슬롯) ───

struct ListRow<Leading: View, Badges: View, Actions: View>: View {
    let title: String
    var subtitle: String?
    @ViewBuilder var leading: Leading
    @ViewBuilder var badges: Badges
    @ViewBuilder var actions: Actions

    var body: some View {
        HStack(spacing: 10) {
            leading
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.higBody).lineLimit(1)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle).font(.higSubheadline).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            badges
            actions
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .contentShape(Rectangle())
    }
}

// ─── 파괴적 액션 확인 (§10.3 Dialog 규칙: 항상 확인 + 빨간 틴트) ───

struct DestructiveConfirmation: Identifiable {
    let id = UUID()
    let title: String
    let message: String
    let actionLabel: String
    /// throws — 실패를 삼키면 삭제 실패가 성공처럼 보인다. 호출부는 runCLI로 감싸
    /// 에러를 사용자에게 표시할 책임이 있다.
    let action: @Sendable () throws -> Void
}
