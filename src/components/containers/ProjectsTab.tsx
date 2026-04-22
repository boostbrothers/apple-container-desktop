import { useMemo, useState } from "react";
import { useProjects } from "../../hooks/useProjects";
import { ProjectCard } from "./ProjectCard";
import { AddProjectWizard } from "./AddProjectWizard";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { PageHeader } from "@/components/ui/page-header";
import { EmptyState } from "@/components/ui/empty-state";
import { SegmentedControl } from "@/components/ui/segmented-control";
import { Plus, Search, FolderKanban } from "lucide-react";
import type { Project } from "../../types";

interface ProjectsTabProps {
  onSelectProject: (project: Project) => void;
}

type FilterMode = "all" | "running" | "stopped";

function projectHasRunning(p: Project): boolean {
  if (p.services.length > 0) {
    return p.service_statuses.some((s) => s.status === "running");
  }
  return p.status === "running";
}

export function ProjectsTab({ onSelectProject }: ProjectsTabProps) {
  const { data: projects, isLoading, error } = useProjects();
  const [showWizard, setShowWizard] = useState(false);
  const [query, setQuery] = useState("");
  const [filter, setFilter] = useState<FilterMode>("all");

  const rollupCounts = useMemo(() => {
    if (!projects) return { total: 0, up: 0, partial: 0, stopped: 0 };
    let up = 0;
    let partial = 0;
    let stopped = 0;
    for (const p of projects) {
      if (p.services.length > 0) {
        const running = p.service_statuses.filter((s) => s.status === "running").length;
        if (running === p.services.length && p.services.length > 0) up += 1;
        else if (running > 0) partial += 1;
        else stopped += 1;
      } else {
        if (p.status === "running") up += 1;
        else stopped += 1;
      }
    }
    return { total: projects.length, up, partial, stopped };
  }, [projects]);

  const filtered = useMemo(() => {
    if (!projects) return [];
    const q = query.trim().toLowerCase();
    return projects.filter((p) => {
      if (q) {
        const hay = `${p.name} ${p.workspace_path} ${p.services.map((s) => s.name).join(" ")}`.toLowerCase();
        if (!hay.includes(q)) return false;
      }
      if (filter === "running") return projectHasRunning(p);
      if (filter === "stopped") return !projectHasRunning(p);
      return true;
    });
  }, [projects, query, filter]);

  const subtitle =
    rollupCounts.total === 0
      ? "No projects yet"
      : [
          `${rollupCounts.total} project${rollupCounts.total !== 1 ? "s" : ""}`,
          rollupCounts.up > 0 && `${rollupCounts.up} up`,
          rollupCounts.partial > 0 && `${rollupCounts.partial} partial`,
          rollupCounts.stopped > 0 && `${rollupCounts.stopped} stopped`,
        ]
          .filter(Boolean)
          .join(" · ");

  return (
    <div className="flex flex-col gap-4">
      <PageHeader
        title="Projects"
        subtitle={subtitle}
        actions={
          <>
            <div className="flex h-7 items-center gap-1.5 rounded-lg border border-[var(--glass-border)] bg-[var(--glass-bg)] px-2.5">
              <Search className="h-3 w-3 text-muted-foreground" />
              <Input
                value={query}
                onChange={(e) => setQuery(e.target.value)}
                placeholder="Search projects"
                className="h-5 w-40 border-0 bg-transparent px-0 hig-callout shadow-none focus-visible:ring-0 placeholder:text-muted-foreground/70"
              />
            </div>
            <SegmentedControl
              value={filter}
              onChange={setFilter}
              ariaLabel="Filter projects"
              options={[
                { value: "all", label: "All" },
                { value: "running", label: "Running" },
                { value: "stopped", label: "Stopped" },
              ]}
            />
            <Button size="sm" onClick={() => setShowWizard(true)}>
              <Plus className="mr-1 h-3.5 w-3.5" />
              New
            </Button>
          </>
        }
      />

      <AddProjectWizard open={showWizard} onClose={() => setShowWizard(false)} />

      {isLoading && <p className="hig-callout text-muted-foreground">Loading projects…</p>}
      {error && <p className="hig-callout text-destructive">Failed to load projects.</p>}

      <div className="grid gap-3 xl:grid-cols-2">
        {filtered.map((project) => (
          <ProjectCard
            key={project.id}
            project={project}
            onSelect={() => onSelectProject(project)}
          />
        ))}
      </div>

      {projects && projects.length === 0 && !isLoading && !showWizard && (
        <EmptyState
          icon={<FolderKanban />}
          title="No projects registered"
          description="Add a project folder with a Dockerfile to start managing services from one place."
          action={
            <Button size="sm" onClick={() => setShowWizard(true)}>
              <Plus className="mr-1 h-3.5 w-3.5" />
              New project
            </Button>
          }
        />
      )}
      {projects && projects.length > 0 && filtered.length === 0 && (
        <EmptyState title="No projects match this filter" />
      )}
    </div>
  );
}
