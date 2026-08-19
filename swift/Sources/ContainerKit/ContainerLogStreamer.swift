import Foundation

/// 컨테이너 로그 팔로우 스트림 (container.rs stream_container_logs/LOG_CHILDREN 포팅).
/// `container logs -f -n 200 <id>`를 spawn하고 stdout/stderr 라인을 AsyncStream으로
/// 전달한다. 같은 id로 재호출하면 기존 프로세스를 종료하고 교체하며(Rust의 map 교체
/// = kill_on_drop과 동일), 소비자가 스트림을 취소해도 프로세스가 종료된다.
public actor ContainerLogStreamer {
    public static let shared = ContainerLogStreamer()

    private var processes: [String: Process] = [:]

    public init() {}

    /// tail 옵션은 1.0.0의 `-n`이다 (`--tail` 없음).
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
        processes[id] = process

        let out = outPipe.fileHandleForReading
        let err = errPipe.fileHandleForReading

        return AsyncStream { continuation in
            let reader = Task {
                await withTaskGroup(of: Void.self) { group in
                    group.addTask {
                        do {
                            for try await line in out.bytes.lines { continuation.yield(line) }
                        } catch {} // 프로세스 종료로 파이프가 닫히면 스트림만 끝낸다
                    }
                    group.addTask {
                        do {
                            for try await line in err.bytes.lines { continuation.yield(line) }
                        } catch {}
                    }
                    await group.waitForAll()
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in
                reader.cancel()
                Task { await self.stop(id: id) }
            }
        }
    }

    /// 프로세스 종료 + 등록 해제 (stop_container_logs 대응).
    public func stop(id: String) {
        if let process = processes.removeValue(forKey: id), process.isRunning {
            process.terminate()
        }
    }
}
