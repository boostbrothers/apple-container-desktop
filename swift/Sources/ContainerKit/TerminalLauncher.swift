import Foundation

/// 컨테이너에 붙는 터미널 창 열기 (commands/project.rs `open_terminal_exec` 포팅).
///
/// 저장된 [AppSettings]의 terminal/shell을 읽어
/// `container exec -it <id> <shell>` 을 사용자의 터미널 앱에서 실행한다.
/// 실행 수단은 osascript이며, 터미널 앱별로 스크립트 형태가 다르다
/// (iTerm은 새 창 + `write text`, Warp는 System Events keystroke, 그 외는 `do script`).
///
/// Rust의 Linux 분기(`gnome-terminal --`, `-e bash -c` 등)는 포팅하지 않았다 —
/// Swift 패키지는 macOS 15+ 전용이다.
public enum TerminalLauncher {
    /// 저장된 설정으로 터미널을 띄운다. Rust `.spawn()`과 동일하게 **기다리지 않는다**
    /// (Warp 분기의 `delay 0.5`를 기다릴 이유가 없고, 원본도 종료 코드를 보지 않는다).
    /// 따라서 osascript 자체를 띄우지 못한 경우에만 에러가 난다.
    public static func openExec(containerID: String) throws {
        let settings = AppSettingsStore.load()
        let script = try appleScript(
            terminal: settings.terminal, shell: settings.shell, containerID: containerID)

        let process = Process()
        // .app 번들의 최소 PATH에 의존하지 않도록 절대 경로 (Rust는 PATH 해석).
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", script]
        do {
            try process.run()
        } catch {
            throw SystemServiceError.message("\(launchFailureLabel(settings.terminal)): \(error)")
        }
    }

    /// Rust의 분기별 에러 문구를 그대로 유지한다.
    private static func launchFailureLabel(_ terminal: String) -> String {
        if terminal.contains("iTerm") { return "Failed to open iTerm" }
        if terminal.contains("Warp") { return "Failed to open Warp" }
        return "Failed to open terminal"
    }

    /// AppleScript 생성 — 프로세스 실행 없이 검증 가능한 순수 함수.
    ///
    /// `containerBin`은 기본값이 머신마다 달라지므로(homebrew/usr-local/폴백) 픽스처
    /// 비교를 위해 파라미터로 받는다.
    ///
    /// 터미널 판정은 Rust와 동일한 부분 문자열 매칭이고, iTerm/Warp 분기의 앱 이름은
    /// 설정 값이 아니라 원본처럼 리터럴로 박는다.
    public static func appleScript(
        terminal: String,
        shell: String,
        containerID: String,
        containerBin: String = ContainerCLI.binaryPath
    ) throws -> String {
        guard isSafeIdentifier(containerID) else {
            throw SystemServiceError.message("Invalid container name: \(containerID)")
        }
        guard isSafeShellPath(shell) else {
            throw SystemServiceError.message("Invalid shell path: \(shell)")
        }
        guard isSafeTerminalName(terminal) else {
            throw SystemServiceError.message("Invalid terminal name: \(terminal)")
        }

        // 이 문자열은 터미널 안에서 **사용자 셸에 타이핑되어 실행된다**(write text /
        // do script / keystroke 전부 커맨드 라인 입력이다). 즉 1차 방어선은 위의
        // 허용 문자 집합이고, escapedForAppleScript는 그 집합이 나중에 느슨해질 때를
        // 대비한 2차 방어다. containerBin은 고정 후보 디렉터리에서만 온다.
        let command = escapedForAppleScript("\(containerBin) exec -it \(containerID) \(shell)")

        if terminal.contains("iTerm") {
            return """
            tell application "iTerm"
              activate
              set newWindow to (create window with default profile)
              tell current session of newWindow
                write text "\(command)"
              end tell
            end tell
            """
        }
        if terminal.contains("Warp") {
            return """
            tell application "Warp" to activate
            delay 0.5
            tell application "System Events"
              keystroke "\(command)"
              key code 36
            end tell
            """
        }
        return """
        tell application "\(escapedForAppleScript(terminal))"
          activate
          do script "\(command)"
        end tell
        """
    }

    // MARK: - 검증 (원본 Rust에는 없던 가드)

    /// 컨테이너 이름/ID. Apple Container가 실제로 허용하는 문자 집합보다 좁게 잡아
    /// 셸 메타문자(`;` `$` 백틱 `"` 공백 등)를 전부 배제한다.
    public static func isSafeIdentifier(_ value: String) -> Bool {
        !value.isEmpty && value.allSatisfy {
            $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_" || $0 == "-" || $0 == ".")
        }
    }

    /// 셸은 `/bin/zsh` 같은 경로 또는 `bash` 같은 맨 이름 — 식별자 + `/`.
    public static func isSafeShellPath(_ value: String) -> Bool {
        !value.isEmpty && value.allSatisfy {
            $0.isASCII
                && ($0.isLetter || $0.isNumber || $0 == "_" || $0 == "-" || $0 == "." || $0 == "/")
        }
    }

    /// 터미널 앱 이름은 자유 입력 필드다(설정 화면에서 프리셋 외 직접 입력 가능).
    /// AppleScript 문자열에만 들어가므로 공백을 허용한다.
    public static func isSafeTerminalName(_ value: String) -> Bool {
        !value.isEmpty && value.allSatisfy {
            $0.isASCII
                && ($0.isLetter || $0.isNumber || $0 == "_" || $0 == "-" || $0 == "." || $0 == " ")
        }
    }

    /// AppleScript 문자열 리터럴 이스케이프 — 역슬래시 먼저, 그다음 따옴표.
    public static func escapedForAppleScript(_ value: String) -> String {
        value.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
    }
}
