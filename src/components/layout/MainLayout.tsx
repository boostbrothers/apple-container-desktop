import { useState } from "react";
import { Sidebar } from "./Sidebar";
import type { Page, ComposeFilter } from "./Sidebar";
import { AppToolbar } from "./AppToolbar";
import { ContainerList } from "../containers/ContainerList";
import { ProjectsPage } from "../containers/ProjectsPage";
import { ImageList } from "../images/ImageList";
import { VolumeList } from "../volumes/VolumeList";
import { NetworkList } from "../networks/NetworkList";
import { DnsDomains } from "../networks/DnsDomains";
import { ResourceSettingsPanel } from "../settings/ResourceSettingsPanel";
import { RegistrySettingsPanel } from "../settings/RegistrySettingsPanel";
import { UpdatePanel } from "../settings/UpdatePanel";
import { AppearanceSettings } from "../settings/AppearanceSettings";
import { TerminalSettings } from "../settings/TerminalSettings";
import { EnvironmentPage } from "../environment/EnvironmentPage";

const PAGE_TITLES: Record<Page, string> = {
  projects: "Projects",
  environment: "Environment",
  containers: "Containers",
  images: "Images",
  volumes: "Volumes",
  networks: "Networks",
  domains: "Domains",
  registries: "Registries",
  "settings/resources": "Resources",
  "settings/terminal": "Terminal",
  "settings/update": "Update",
  "settings/appearance": "Appearance",
};

const PAGE_SECTIONS: Record<Page, string> = {
  projects: "Workspace",
  environment: "Workspace",
  containers: "Objects",
  images: "Objects",
  volumes: "Objects",
  networks: "Objects",
  domains: "System",
  registries: "System",
  "settings/resources": "Settings",
  "settings/terminal": "Settings",
  "settings/update": "Settings",
  "settings/appearance": "Settings",
};

export function MainLayout() {
  const [activePage, setActivePage] = useState<Page>("containers");
  const [composeFilter, setComposeFilter] = useState<ComposeFilter>(null);
  const [deepLinkProjectId, setDeepLinkProjectId] = useState<string | null>(null);

  const navigateToProject = (projectId: string) => {
    setDeepLinkProjectId(projectId);
    setActivePage("projects");
  };

  return (
    <div className="relative z-10 flex h-screen">
      <Sidebar
        activePage={activePage}
        onPageChange={setActivePage}
        composeFilter={composeFilter}
        onComposeFilter={setComposeFilter}
      />
      <div className="flex min-w-0 flex-1 flex-col">
        <AppToolbar
          title={PAGE_TITLES[activePage]}
          subtitle={PAGE_SECTIONS[activePage]}
        />
        <main className="flex-1 min-w-0 overflow-auto">
          <div className="mx-auto w-full max-w-screen-xl px-6 py-5">
            {activePage === "containers" && (
              <ContainerList
                composeFilter={composeFilter}
                onNavigateToProject={navigateToProject}
              />
            )}
            {activePage === "projects" && (
              <ProjectsPage
                initialProjectId={deepLinkProjectId}
                onConsumeInitialProjectId={() => setDeepLinkProjectId(null)}
              />
            )}
            {activePage === "images" && <ImageList />}
            {activePage === "volumes" && <VolumeList />}
            {activePage === "networks" && <NetworkList />}
            {activePage === "environment" && <EnvironmentPage />}
            {activePage === "domains" && <DnsDomains />}
            {activePage === "registries" && <RegistrySettingsPanel />}
            {activePage === "settings/resources" && <ResourceSettingsPanel />}
            {activePage === "settings/terminal" && <TerminalSettings />}
            {activePage === "settings/update" && <UpdatePanel />}
            {activePage === "settings/appearance" && <AppearanceSettings />}
          </div>
        </main>
      </div>
    </div>
  );
}
