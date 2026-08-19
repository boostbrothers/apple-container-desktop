import Foundation

/// projects.json 영속화 (project.rs load_projects/save_projects 포팅).
/// 저장 위치: ~/Library/Application Support/apple-container-desktop/projects.json.
/// ponytail: Rust의 두 레거시 마이그레이션(colima-desktop 디렉토리 복사,
/// 프로젝트 레벨 필드 → default 서비스 이관)은 미포팅 — 0.3.0이 로드할 때마다
/// 이관·재저장하므로 현행 파일은 이미 이관 완료 상태. 구버전 파일 직접 지원이
/// 필요해지면 load_projects(139-291행)를 포팅.
public enum ProjectStore {
    public static var storeURL: URL {
        EnvStore.appSupportDirectory().appendingPathComponent("projects.json")
    }

    public static func load() throws -> [Project] {
        let url = storeURL
        guard FileManager.default.fileExists(atPath: url.path) else { return [] }
        let config = try JSONDecoder().decode(ProjectsConfig.self, from: Data(contentsOf: url))
        return config.projects
    }

    public static func save(_ projects: [Project]) throws {
        try FileManager.default.createDirectory(
            at: EnvStore.appSupportDirectory(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(ProjectsConfig(projects: projects)).write(to: storeURL, options: .atomic)
    }

    public static func find(_ id: String, in projects: [Project]) throws -> Project {
        guard let p = projects.first(where: { $0.id == id }) else {
            throw ContainerCLIError.emptyResult("project '\(id)'")
        }
        return p
    }
}
