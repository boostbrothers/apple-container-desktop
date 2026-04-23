import { useEffect, useState } from "react";
import { ProjectsTab } from "./ProjectsTab";
import { ProjectDetail } from "./ProjectDetail";
import { useProjects } from "../../hooks/useProjects";

interface ProjectsPageProps {
  initialProjectId?: string | null;
  onConsumeInitialProjectId?: () => void;
}

export function ProjectsPage({ initialProjectId, onConsumeInitialProjectId }: ProjectsPageProps) {
  const [selectedProjectId, setSelectedProjectId] = useState<string | null>(null);
  const { data: allProjects } = useProjects();

  useEffect(() => {
    if (initialProjectId) {
      setSelectedProjectId(initialProjectId);
      onConsumeInitialProjectId?.();
    }
  }, [initialProjectId, onConsumeInitialProjectId]);

  const selectedProject = allProjects?.find((p) => p.id === selectedProjectId) ?? null;

  if (selectedProject) {
    return <ProjectDetail project={selectedProject} onBack={() => setSelectedProjectId(null)} />;
  }

  return <ProjectsTab onSelectProject={(p) => setSelectedProjectId(p.id)} />;
}
