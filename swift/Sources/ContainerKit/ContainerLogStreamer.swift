import Foundation

/// 살아있는 CLI 자식 프로세스 추적 — 앱이 종료될 때 `container logs -f` 같은
/// 팔로우 프로세스가 고아로 남지 않게 한다. Rust tokio의 `kill_on_drop(true)`
/// 대응물이 Foundation `Process`에는 없어서 직접 관리한다.
/// 앱은 종료 시점(NSApplication.willTerminateNotification 등)에
/// `LiveProcesses.shared.terminateAll()`을 불러야 한다.
public final class LiveProcesses: @unchecked Sendable {
    public static let shared = LiveProcesses()

    private let lock = NSLock()
    private var processes: [ObjectIdentifier: Process] = [:]

    private init() {}

    func track(_ process: Process) {
        lock.withLock { processes[ObjectIdentifier(process)] = process }
    }

    func untrack(_ process: Process) {
        lock.withLock { _ = processes.removeValue(forKey: ObjectIdentifier(process)) }
    }

    /// 추적 중인 모든 자식 프로세스를 종료한다.
    public func terminateAll() {
        let all: [Process] = lock.withLock {
            let values = Array(processes.values)
            processes.removeAll()
            return values
        }
        for process in all where process.isRunning {
            process.terminate()
        }
    }

    /// 추적 중인 프로세스 수 (검증용).
    public var count: Int {
        lock.withLock { processes.count }
    }
}

/// 컨테이너 로그 팔로우 스트림 (container.rs stream_container_logs/LOG_CHILDREN 포팅).
/// `container logs -f -n 200 <id>`를 spawn하고 stdout/stderr 라인을 AsyncStream으로
/// 전달한다. 같은 id로 재호출하면 기존 프로세스를 종료하고 교체하며(Rust의 map 교체
/// = kill_on_drop과 동일), 소비자가 스트림을 취소해도 프로세스가 종료된다.
public actor ContainerLogStreamer {
    public static let shared = ContainerLogStreamer()

    /// 같은 id가 재등록됐을 때 이전 세대의 늦은 stop이 새 프로세스를 죽이지 않도록
    /// 세대 토큰을 함께 보관한다.
    private struct Entry {
        let token: Int
        let process: Process
    }

    private var entries: [String: Entry] = [:]
    private var nextToken = 0

    public init() {}

    /// tail 옵션은 1.0.0의 `-n`이다 (`--tail` 없음).
    ///
    /// 정리 계약: **소비 태스크를 취소**하거나 **`stop(id:)`를 호출**해야 CLI 자식
    /// 프로세스가 종료된다. `for await`에서 `break`만 하고 방치하면 리더 태스크가
    /// continuation을 붙잡고 있어 onTermination이 발화하지 않으므로 프로세스가
    /// 살아남는다(앱 종료 시 `LiveProcesses.terminateAll()`이 마지막 안전망).
    /// 두 경로 모두 ContainerKitChecks의 `--live` 스모크로 실측 검증된다.
    public func stream(id: String) throws -> AsyncStream<String> {
        stop(id: id)

        let process = Process()
        process.executableURL = URL(fileURLWithPath: ContainerCLI.binaryPath)
        process.arguments = ["logs", "-f", "-n", "200", id]
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = ContainerCLI.extendedPATH
        process.environment = env

        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe

        do {
            try process.run()
        } catch {
            throw ContainerCLIError.launchFailed("container logs: \(error)")
        }

        nextToken += 1
        let token = nextToken
        entries[id] = Entry(token: token, process: process)
        LiveProcesses.shared.track(process)

        let out = outPipe.fileHandleForReading
        let err = errPipe.fileHandleForReading

        return AsyncStream { continuation in
            // stdout/stderr를 각각 lineStream으로 읽어 하나로 합친다. AsyncBytes를
            // actor 실행자에서 쓰면 서로를 굶으므로(LineStream.swift 주석 참고) 금지.
            let reader = Task.detached {
                await withTaskGroup(of: Void.self) { group in
                    group.addTask {
                        for await line in lineStream(out) { continuation.yield(line) }
                    }
                    group.addTask {
                        for await line in lineStream(err) { continuation.yield(line) }
                    }
                    await group.waitForAll()
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in
                reader.cancel()
                // 자기 세대만 정리한다 — 같은 id로 이미 새 스트림이 떴다면 건드리지 않는다.
                Task { await self.stop(id: id, token: token) }
            }
        }
    }

    /// 해당 id의 현재 스트림을 종료한다 (stop_container_logs 대응).
    public func stop(id: String) {
        terminate(id: id, token: nil)
    }

    /// 세대 한정 종료 — onTermination이 자기 프로세스만 정리하도록.
    private func stop(id: String, token: Int) {
        terminate(id: id, token: token)
    }

    private func terminate(id: String, token: Int?) {
        guard let entry = entries[id] else { return }
        // 토큰이 주어졌고 현재 세대와 다르면 이미 새 스트림으로 교체된 것 — 손대지 않는다.
        if let token, entry.token != token { return }
        entries.removeValue(forKey: id)
        LiveProcesses.shared.untrack(entry.process)
        if entry.process.isRunning { entry.process.terminate() }
    }
}
