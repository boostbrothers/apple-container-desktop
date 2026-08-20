import Foundation

/// `container system property` 접근 (cli/properties.rs 포팅).
///
/// Apple Container 1.0.0은 `get`/`set` 서브커맨드를 제거했고 `list`만 남아
/// flat TOML을 출력한다. 읽기는 [list]가 dotted key(`build.cpus`)로 평탄화하고,
/// 쓰기는 대체 수단이 없다 — [setUnsupported] 참고.
public enum SystemProperties {
    /// 설정을 쓸 수 없을 때 사용자에게 보여줄 문구.
    public static let setUnsupported =
        "Apple Container 1.0.0 removed `container system property set`, "
        + "so this setting cannot be changed from the app. Values shown here are read-only."

    /// 모든 시스템 프로퍼티를 `section.key` → value 맵으로 읽는다.
    /// CLI 미가용/서비스 정지 시 빈 맵 (properties.rs와 동일).
    public static func list() -> [String: String] {
        parse((try? ContainerCLI.run(["system", "property", "list"])) ?? "")
    }

    /// 단일 프로퍼티 (예: `container.cpus`). 미설정 시 빈 문자열.
    public static func get(_ key: String) -> String {
        list()[key] ?? ""
    }

    // ponytail: 출력이 2단계 깊이(배열·중첩 테이블 없음)라 TOML 파서 의존성 대신
    // 라인 파싱. 스키마가 복잡해지면 파서로 교체.
    public static func parse(_ output: String) -> [String: String] {
        var map: [String: String] = [:]
        var section = ""
        for rawLine in output.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }
            if line.hasPrefix("["), line.hasSuffix("]") {
                section = String(line.dropFirst().dropLast()).trimmingCharacters(in: .whitespaces)
                continue
            }
            guard let eq = line.firstIndex(of: "=") else { continue }
            let key = line[..<eq].trimmingCharacters(in: .whitespaces)
            var value = line[line.index(after: eq)...].trimmingCharacters(in: .whitespaces)
            value = value.trimmingCharacters(in: CharacterSet(charactersIn: "\""))
            map[section.isEmpty ? key : "\(section).\(key)"] = value
        }
        return map
    }
}
