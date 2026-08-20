import AppKit
import SwiftUI
import UniformTypeIdentifiers
import ContainerKit

/// ANSI CSI 이스케이프 시퀀스 제거 — 로그는 평문으로만 렌더한다.
/// ponytail: 색(SGR) 파싱 생략. 색이 필요해지면 AttributedString + SGR 파서로 확장.
/// 패턴은 파일 스코프에서 한 번만 컴파일한다(라인당 컴파일 금지). Regex는 Sendable이
/// 아니므로 MainActor에 묶어 단일 스레드 사용을 컴파일 타임에 못박는다.
@MainActor private let ansiEscape = /\u{1B}\[[0-9;]*[A-Za-z]/

@MainActor func stripANSI(_ line: String) -> String {
    guard line.contains("\u{1B}") else { return line }
    return line.replacing(ansiEscape, with: "")
}

/// 컨테이너 로그 뷰 (기존 ContainerLogs/LogToolbar/LogView 대응).
/// `container logs -f -n 200` 스트림을 5000줄 링버퍼에 모아 모노스페이스로 렌더하고
/// Follow/Pause · 필터 · Clear · Copy · Export를 제공한다.
struct ContainerLogsView: View {
    let containerID: String

    private static let maxLines = 5000

    private struct LogLine: Identifiable {
        let id: Int
        let text: String
    }

    @State private var lines: [LogLine] = []
    @State private var nextID = 0
    @State private var filter = ""
    @State private var following = true
    /// 스트림 종료(컨테이너 정지/삭제)를 빈 상태·카운터에 드러내기 위한 플래그.
    @State private var streamEnded = false
    @State private var errorMessage: String?

    private var needle: String { filter.trimmingCharacters(in: .whitespaces) }

    /// 필터 통과 줄. body에서 한 번만 계산해 하위 슬롯에 넘긴다 — computed 프로퍼티로 두면
    /// 렌더 한 번에 5000줄 스캔이 여섯 번(ForEach/카운터/disabled/onChange) 돈다.
    private func visibleLines() -> [LogLine] {
        guard !needle.isEmpty else { return lines }
        // ponytail: 매치 순회(prev/next) 대신 매칭 줄만 남기는 필터.
        // lowercased() 사본 대신 range(of:options:)로 비교해 줄당 할당을 없앤다.
        return lines.filter { $0.text.range(of: needle, options: .caseInsensitive) != nil }
    }

    var body: some View {
        let visible = visibleLines()
        VStack(alignment: .leading, spacing: 12) {
            PageHeader("Logs", subtitle: containerID)

            toolbar(visible: visible)

            if visible.isEmpty {
                emptyState
            } else {
                logLines(visible)
            }
        }
        .task(id: containerID) { await follow() }
        .alert("Logs", isPresented: .init(
            get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    // ─── 로그 본문 ───

    private func logLines(_ visible: [LogLine]) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(visible) { line in
                        Text(line.text)
                            // §22.4 로그는 모노스페이스 12pt.
                            .font(.system(size: 12, design: .monospaced))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 1)
                            .id(line.id)
                    }
                }
                .padding(10)
            }
            .background(
                Color(nsColor: .textBackgroundColor),
                in: RoundedRectangle(cornerRadius: 12)) // §11.2 텍스트 아래 솔리드 잉크 레이어
            // initial: true — `-n 200` 초기 tail이 한 번의 렌더로 들어오면 onChange가
            // 발화하지 않아 최신 줄이 아니라 200줄 위쪽이 보인 채로 멈춘다.
            .onChange(of: visible.last?.id, initial: true) { _, id in
                guard following, let id else { return }
                proxy.scrollTo(id, anchor: .bottom)
            }
            .onChange(of: following) { _, isFollowing in
                guard isFollowing, let id = visible.last?.id else { return }
                proxy.scrollTo(id, anchor: .bottom)
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 16)
    }

    /// 빈 화면을 방치하지 않는다: 필터 무매치 / 스트림 종료 / 대기 중을 구분해 알린다.
    @ViewBuilder
    private var emptyState: some View {
        if !needle.isEmpty, !lines.isEmpty {
            EmptyState(
                icon: "line.3.horizontal.decrease.circle",
                title: "No matching lines",
                message: "No buffered line contains “\(needle)”.")
        } else if streamEnded {
            EmptyState(
                icon: "text.alignleft",
                title: "No log output",
                message: "The log stream ended — the container may have stopped.")
        } else {
            EmptyState(
                icon: "text.alignleft",
                title: "Waiting for log output",
                message: "Streaming new lines from the container.")
        }
    }

    // ─── 툴바 (§11.1 HUD 머티리얼 대용으로 glassPanel) ───

    private func toolbar(visible: [LogLine]) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "line.3.horizontal.decrease.circle")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            TextField("Filter", text: $filter)
                .textFieldStyle(.roundedBorder)
                .font(.higBody)
                .frame(maxWidth: 220)
                .accessibilityLabel("Filter log lines")

            Text(countLabel(visible: visible))
                .font(.higFootnote)
                .foregroundStyle(.secondary)
                .monospacedDigit()

            Spacer(minLength: 8)

            // 스트림은 계속 받고 자동 스크롤만 멈춘다 (§22.4 Follow | Pause).
            Toggle(isOn: $following) {
                Label(
                    following ? "Following" : "Paused",
                    systemImage: following ? "arrow.down.circle.fill" : "pause.circle")
                    .font(.higSubheadline)
            }
            .toggleStyle(.button)
            .help(following ? "Following new lines — click to pause" : "Paused — click to follow")

            Button {
                lines.removeAll()
            } label: {
                Image(systemName: "xmark.bin")
            }
            .buttonStyle(.borderless)
            .disabled(lines.isEmpty)
            .help("Clear log buffer")
            .accessibilityLabel("Clear log buffer")

            Button {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(joined(visible), forType: .string)
            } label: {
                Image(systemName: "doc.on.doc")
            }
            .buttonStyle(.borderless)
            .disabled(visible.isEmpty)
            .help("Copy visible logs")
            .accessibilityLabel("Copy visible logs")

            Button {
                export(joined(visible))
            } label: {
                Image(systemName: "square.and.arrow.down")
            }
            .buttonStyle(.borderless)
            .disabled(visible.isEmpty)
            .help("Export visible logs")
            .accessibilityLabel("Export visible logs")
        }
        .padding(8)
        .glassPanel(cornerRadius: 8)
        .padding(.horizontal, 20)
    }

    private func countLabel(visible: [LogLine]) -> String {
        let counts = needle.isEmpty
            ? "\(lines.count) lines"
            : "\(visible.count) of \(lines.count) lines"
        return streamEnded ? "\(counts) · ended" : counts
    }

    private func joined(_ visible: [LogLine]) -> String {
        visible.map(\.text).joined(separator: "\n")
    }

    // ─── 스트림 ───

    /// AsyncStream을 순차 소비 — 라인 순서 보장 (라인당 Task 생성 금지).
    /// 뷰가 사라지거나 containerID가 바뀌면 .task가 취소되고, 취소가 스트림을 끝내면
    /// 스트리머의 onTermination이 CLI 프로세스를 정리한다. 여기서 stop()을 또 부를 필요는 없다.
    /// ponytail: 줄당 MainActor 홉 — 초당 수천 줄을 쏟는 컨테이너가 문제되면 100ms 배치 플러시로.
    private func follow() async {
        // containerID가 바뀌면 이전 컨테이너 줄이 남아 새 스트림에 섞인다.
        // 재진입 시에도 초기화해야 `-n 200` tail이 기존 버퍼와 중복되지 않는다.
        lines.removeAll()
        nextID = 0
        streamEnded = false
        // 구독마다 새 스트리머 — 이 뷰가 자기 스트림의 생명주기를 온전히 소유한다.
        // (스트리머는 세대 토큰으로 교차 종료를 막으므로 .shared도 안전하지만,
        //  뷰 소유 스트림은 소유권이 드러나는 인스턴스 쪽이 읽기 쉽다.)
        let streamer = ContainerLogStreamer()
        do {
            for await line in try await streamer.stream(id: containerID) {
                lines.append(LogLine(id: nextID, text: stripANSI(line)))
                if lines.count > Self.maxLines {
                    lines.removeFirst(lines.count - Self.maxLines)
                }
                nextID += 1
            }
        } catch {
            errorMessage = "Failed to stream logs: \(error)"
        }
        // 취소된(교체된) 구독이 뒤늦게 새 구독의 상태를 "ended"로 덮어쓰지 않게.
        if !Task.isCancelled { streamEnded = true }
    }

    // ─── Export (기존 write_log_file 대응 — .log 확장자 강제) ───

    private func export(_ text: String) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.log]
        panel.nameFieldStringValue = "\(containerID).log"
        guard panel.runModal() == .OK, let chosen = panel.url else { return }
        let url = chosen.pathExtension == "log" ? chosen : chosen.appendingPathExtension("log")
        do {
            try (text + "\n").write(to: url, atomically: true, encoding: .utf8)
        } catch {
            errorMessage = "Failed to export logs: \(error.localizedDescription)"
        }
    }
}
