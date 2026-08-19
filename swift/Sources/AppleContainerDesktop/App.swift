import SwiftUI
import ContainerKit

@main
struct AppleContainerDesktopApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}

enum SidebarItem: String, CaseIterable, Identifiable {
    case projects = "Projects"
    case environment = "Environment"
    case containers = "Containers"
    case images = "Images"
    case volumes = "Volumes"
    case networks = "Networks"
    case settings = "Settings"
    case domains = "Domains"
    case registries = "Registries"

    var id: String { rawValue }
}

struct ContentView: View {
    @State private var selection: SidebarItem? = .containers

    var body: some View {
        NavigationSplitView {
            List(selection: $selection) {
                Section("Workspace") {
                    ForEach([SidebarItem.projects, .environment]) { item in
                        Text(item.rawValue).tag(item)
                    }
                }
                Section("Objects") {
                    ForEach([SidebarItem.containers, .images, .volumes, .networks]) { item in
                        Text(item.rawValue).tag(item)
                    }
                }
                Section("System") {
                    ForEach([SidebarItem.settings, .domains, .registries]) { item in
                        Text(item.rawValue).tag(item)
                    }
                }
            }
            .navigationSplitViewColumnWidth(min: 180, ideal: 220, max: 320)
        } detail: {
            switch selection {
            case .containers:
                ContainersView()
            default:
                Text("Swift 이관 진행 중")
                    .foregroundStyle(.secondary)
            }
        }
    }
}

struct ContainersView: View {
    @State private var containers: [ContainerKit.Container] = []
    @State private var errorMessage: String?

    var body: some View {
        Group {
            if let errorMessage {
                Text(errorMessage)
                    .foregroundStyle(.secondary)
                    .padding()
            } else {
                List(containers) { container in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(container.name)
                        Text("\(container.image) · \(container.state)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .navigationTitle("Containers")
        .task {
            do {
                containers = try await Task.detached { try ContainerKit.Container.list() }.value
            } catch {
                errorMessage = String(describing: error)
            }
        }
    }
}
