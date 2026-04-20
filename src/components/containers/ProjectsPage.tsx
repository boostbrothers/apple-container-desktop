import { useState } from "react";
import { ProjectsTab } from "./ProjectsTab";
import { ProjectDetail } from "./ProjectDetail";
import { useProjects } from "../../hooks/useProjects";

export function ProjectsPage() {
  const [selectedProjectId, setSelectedProjectId] = useState<string | null>(null);
  const { data: allProjects } = useProjects();

  const selectedProject = allProjects?.find((p) => p.id === selectedProjectId) ?? null;

  if (selectedProject) {
    return <ProjectDetail project={selectedProject} onBack={() => setSelectedProjectId(null)} />;
  }

  return <ProjectsTab onSelectProject={(p) => setSelectedProjectId(p.id)} />;
}
