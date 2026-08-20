import Foundation

public enum ContainerCLIError: Error, CustomStringConvertible {
    case launchFailed(String)
    /// Apple Container 1.0.0: 서비스 정지 상태에서 플러그인 서브커맨드
    /// (image/volume/network/registry/system property/system dns) 호출 시.
    case pluginsUnavailable
    case failed(exitCode: Int32, stderr: String)
    /// 결과 배열이 비어 있음 (예: 정지 컨테이너의 stats는 `[]`).
    case emptyResult(String)

    public var description: String {
        switch self {
        case .launchFailed(let msg):
            return "container CLI 실행 실패: \(msg)"
        case .pluginsUnavailable:
            return "Plugins are unavailable. Start the container system services and retry."
        case .failed(let code, let stderr):
            return "container 종료 코드 \(code): \(stderr)"
        case .emptyResult(let what):
            return "\(what) 결과가 비어 있음"
        }
    }
}

/// Apple Container CLI(≥1.0.0) 실행기. Tauri 백엔드의 cli/executor.rs 포팅.
public enum ContainerCLI {
    /// container 바이너리 해석 순서 (executor.rs find_binary와 동일).
    static let searchDirs = ["/opt/homebrew/bin", "/usr/local/bin", "/usr/bin"]

    public static let binaryPath: String = {
        for dir in searchDirs {
            let path = "\(dir)/container"
            if FileManager.default.isExecutableFile(atPath: path) { return path }
        }
        return "container"
    }()

    /// .app 번들의 최소 PATH(/usr/bin:/bin:...) 보강 (executor.rs EXTENDED_PATH와 동일).
    static let extendedPATH: String = {
        var parts = ["/opt/homebrew/bin", "/opt/homebrew/sbin", "/usr/local/bin", "/usr/local/sbin"]
        let current = ProcessInfo.processInfo.environment["PATH"] ?? ""
        for p in current.split(separator: ":").map(String.init) where !parts.contains(p) {
            parts.append(p)
        }
        return parts.joined(separator: ":")
    }()

    /// container를 실행해 stdout을 반환한다. 실패 시 stderr 기반으로 에러 분류.
    /// ponytail: 파이프 순차 읽기 — stderr가 64KB를 넘는 커맨드에선 교착 가능.
    /// 로그 스트리밍 포팅 시 비동기 리더로 교체.
    @discardableResult
    public static func run(_ args: [String]) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: binaryPath)
        process.arguments = args
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = extendedPATH
        process.environment = env

        let out = Pipe()
        let err = Pipe()
        process.standardOutput = out
        process.standardError = err

        do {
            try process.run()
        } catch {
            throw ContainerCLIError.launchFailed(String(describing: error))
        }

        let stdoutData = out.fileHandleForReading.readDataToEndOfFile()
        let stderrData = err.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()

        guard process.terminationStatus == 0 else {
            let stderr = String(decoding: stderrData, as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if stderr.contains("Plugins are unavailable") {
                throw ContainerCLIError.pluginsUnavailable
            }
            throw ContainerCLIError.failed(exitCode: process.terminationStatus, stderr: stderr)
        }
        return String(decoding: stdoutData, as: UTF8.self)
    }

    /// `--format json` 출력 파싱 헬퍼 (executor.rs run_json_array와 동일).
    public static func runJSONArray<T: Decodable>(_ args: [String]) throws -> [T] {
        try decodeJSONArray(run(args))
    }

    /// JSON 배열 우선, JSON-lines 폴백. 프로세스 실행 없이 픽스처로 검증 가능하도록 분리.
    public static func decodeJSONArray<T: Decodable>(_ text: String) throws -> [T] {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return [] }
        let decoder = JSONDecoder()
        if trimmed.hasPrefix("[") {
            return try decoder.decode([T].self, from: Data(trimmed.utf8))
        }
        return try trimmed.split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .map { try decoder.decode(T.self, from: Data($0.utf8)) }
    }
}
