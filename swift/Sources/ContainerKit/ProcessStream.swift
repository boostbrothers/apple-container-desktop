import Foundation

/// 자식 프로세스 stdout/stderr을 라인 단위로 스트리밍 (project.rs stream_child_output 대응).
public enum CLIProcess {
    /// 프로세스를 실행해 stdout/stderr 라인을 onLine으로 전달하고 종료 코드를 반환한다.
    /// Rust처럼 stdout/stderr을 별도 태스크로 읽으므로 교착 없음.
    @discardableResult
    public static func runStreaming(
        executable: String,
        arguments: [String],
        currentDirectory: String? = nil,
        onLine: @escaping @Sendable (String) -> Void
    ) async throws -> Int32 {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        if let dir = currentDirectory {
            process.currentDirectoryURL = URL(fileURLWithPath: dir)
        }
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
            throw ContainerCLIError.launchFailed("\(executable): \(error)")
        }

        let out = outPipe.fileHandleForReading
        let err = errPipe.fileHandleForReading

        // lineStream(GCD 기반)을 쓴다. FileHandle.bytes.lines는 현재 실행자에서
        // 블로킹 읽기를 해, actor에서 호출하면 stderr가 stdout 전달을 굶는다
        // (LineStream.swift 주석 참고).
        await withTaskGroup(of: Void.self) { group in
            group.addTask {
                for await line in lineStream(out) { onLine(line) }
            }
            group.addTask {
                for await line in lineStream(err) { onLine(line) }
            }
            await group.waitForAll()
        }

        process.waitUntilExit() // 파이프 EOF 후라 즉시 반환
        return process.terminationStatus
    }

    /// `sh -c <command>` 실행 후 stdout 반환 (env_command 용).
    public static func runShell(_ command: String, in directory: String) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", command]
        process.currentDirectoryURL = URL(fileURLWithPath: directory)
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = ContainerCLI.extendedPATH
        process.environment = env

        let out = Pipe()
        let err = Pipe()
        process.standardOutput = out
        process.standardError = err
        do {
            try process.run()
        } catch {
            throw ContainerCLIError.launchFailed("sh: \(error)")
        }
        let stdout = out.fileHandleForReading.readDataToEndOfFile()
        let stderr = err.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            let msg = String(decoding: stderr, as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            throw ContainerCLIError.failed(exitCode: process.terminationStatus, stderr: msg)
        }
        return String(decoding: stdout, as: UTF8.self)
    }
}
