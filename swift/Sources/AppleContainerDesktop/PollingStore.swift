import Foundation
import Observation

/// React Query 폴링 대응 — 주기적으로 블로킹 CLI 호출을 백그라운드에서 실행해
/// 메인 액터에 게시하는 범용 스토어. 화면별 인스턴스로 쓴다.
@MainActor
@Observable
final class PollingStore<Value: Sendable> {
    private(set) var value: Value?
    private(set) var errorMessage: String?

    private let interval: Duration
    private let fetch: @Sendable () throws -> Value
    private var task: Task<Void, Never>?

    init(interval: Duration, fetch: @escaping @Sendable () throws -> Value) {
        self.interval = interval
        self.fetch = fetch
    }

    /// 뷰의 .task에서 호출 — 뷰가 사라지면 (task 취소로) 함께 멈춘다.
    func run() async {
        while !Task.isCancelled {
            await refresh()
            try? await Task.sleep(for: interval)
        }
    }

    /// mutation 후 즉시 재조회 (invalidateQueries 대응).
    func refresh() async {
        let fetch = self.fetch
        do {
            value = try await Task.detached { try fetch() }.value
            errorMessage = nil
        } catch {
            errorMessage = String(describing: error)
        }
    }
}

/// 블로킹 ContainerKit 호출을 UI 스레드 밖에서 실행하고 끝나면 후속 작업 실행.
@MainActor
func runCLI(
    _ work: @escaping @Sendable () throws -> Void,
    onError: @escaping @MainActor (String) -> Void = { _ in },
    then completion: @escaping @MainActor () async -> Void = {}
) {
    Task {
        do {
            try await Task.detached { try work() }.value
            await completion()
        } catch {
            onError(String(describing: error))
        }
    }
}
