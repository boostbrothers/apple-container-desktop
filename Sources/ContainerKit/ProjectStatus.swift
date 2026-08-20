import Foundation

/// 프로젝트의 컨테이너 상태 집계 결과 (ProjectWithStatus의 상태 부분).
public struct ProjectStatus: Hashable, Sendable {
    public let status: String // "running" | "stopped" | "not_created"
    public let containerIds: [String]
    public let serviceStatuses: [ServiceStatus]

    public init(status: String, containerIds: [String], serviceStatuses: [ServiceStatus]) {
        self.status = status
        self.containerIds = containerIds
        self.serviceStatuses = serviceStatuses
    }
}

/// 프로젝트 상태 집계 (project.rs get_dockerfile_status/get_multi_service_status 포팅).
public enum ProjectStatusService {
    /// 단일(dockerfile) 프로젝트: 이름이 정확히 일치하거나 `이름-` 접두 컨테이너 집계.
    public static func parseDockerfileStatus(
        containers: [(id: String, state: String)], namePrefix: String
    ) -> (status: String, containerIds: [String]) {
        var ids: [String] = []
        var anyRunning = false
        for (id, state) in containers where id == namePrefix || id.hasPrefix("\(namePrefix)-") {
            ids.append(id)
            if state == "running" { anyRunning = true }
        }
        let status = anyRunning ? "running" : (ids.isEmpty ? "not_created" : "stopped")
        return (status, ids)
    }

    /// 멀티 서비스 프로젝트: 서비스명 정확 일치로 서비스별 상태 + 전체 상태 집계.
    public static func parseMultiServiceStatus(
        containers: [(id: String, state: String)], services: [Service]
    ) -> (status: String, containerIds: [String], serviceStatuses: [ServiceStatus]) {
        var allIds: [String] = []
        var statuses: [ServiceStatus] = []
        var anyRunning = false
        var anyContainer = false

        for svc in services {
            let matches = containers.filter { $0.id == svc.name }
            let running = matches.contains { $0.state == "running" }
            let ids = matches.map(\.id)

            let status = running ? "running" : (ids.isEmpty ? "not_created" : "stopped")
            if running { anyRunning = true }
            if !ids.isEmpty { anyContainer = true }
            allIds += ids

            statuses.append(ServiceStatus(
                serviceId: svc.id, serviceName: svc.name,
                status: status, containerId: ids.first))
        }

        let overall = anyRunning ? "running" : (anyContainer ? "stopped" : "not_created")
        return (overall, allIds, statuses)
    }

    /// (이름, 상태) 목록 — CLI 실패 시 빈 목록 (list_all_containers와 동일).
    public static func listAllContainers() -> [(id: String, state: String)] {
        ((try? Container.list()) ?? [])
            .filter { !$0.id.isEmpty }
            .map { ($0.id, $0.state) }
    }

    /// 프로젝트 하나의 상태 집계 (get_project_status 대응).
    public static func status(of project: Project) -> ProjectStatus {
        let all = listAllContainers()
        if project.services.isEmpty {
            let (status, ids) = parseDockerfileStatus(
                containers: all,
                namePrefix: ProjectOrchestrator.singleContainerName(projectId: project.id))
            return ProjectStatus(status: status, containerIds: ids, serviceStatuses: [])
        }
        let (status, ids, svcStatuses) = parseMultiServiceStatus(
            containers: all, services: project.services)
        return ProjectStatus(status: status, containerIds: ids, serviceStatuses: svcStatuses)
    }
}
