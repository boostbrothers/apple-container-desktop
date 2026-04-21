import { useMemo, useState } from "react";
import { useProjects } from "../../hooks/useProjects";
import { ProjectCard } from "./ProjectCard";
import { AddProjectWizard } from "./AddProjectWizard";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { cn } from "@/lib/utils";
import { Plus, Search } from "lucide-react";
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
      // Mutually exclusive: "running" includes partial (anything alive), "stopped" = nothing alive.
      if (filter === "running") return projectHasRunning(p);
      if (filter === "stopped") return !projectHasRunning(p);
      return true;
    });
  }, [projects, query, filter]);

  const rollupText =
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
    <div className="space-y-4">
      {/* Header */}
      <div className="flex flex-wrap items-start justify-between gap-3">
        <div className="min-w-0">
          <h1 className="text-[22px] font-semibold leading-tight tracking-tight">Projects</h1>
          <p className="mt-1 text-xs text-muted-foreground">{rollupText}</p>
        </div>
        <div className="flex flex-wrap items-center gap-2">
          <div className="flex h-8 items-center gap-1.5 rounded-lg bg-black/[0.04] px-2.5 dark:bg-white/[0.06]">
            <Search className="h-3.5 w-3.5 text-muted-foreground" />
            <Input
              value={query}
              onChange={(e) => setQuery(e.target.value)}
              placeholder="Search projects"
              className="h-6 w-44 border-0 bg-transparent px-0 text-xs shadow-none focus-visible:ring-0 placeholder:text-muted-foreground/70"
            />
          </div>
          <div className="flex h-8 rounded-lg bg-black/[0.05] p-0.5 dark:bg-white/[0.06]">
            {(
              [
                ["all", "All"],
                ["running", "Running"],
                ["stopped", "Stopped"],
              ] as const
            ).map(([v, label]) => (
              <button
                key={v}
                type="button"
                onClick={() => setFilter(v)}
                className={cn(
                  "rounded-md px-3 text-[11.5px] font-medium transition-colors",
                  filter === v
                    ? "bg-background text-foreground shadow-[0_1px_2px_rgba(0,0,0,0.08),0_0_0_0.5px_rgba(0,0,0,0.08)]"
                    : "text-muted-foreground hover:text-foreground",
                )}
              >
                {label}
              </button>
            ))}
          </div>
          <Button size="sm" onClick={() => setShowWizard(true)}>
            <Plus className="mr-1 h-4 w-4" />
            New
          </Button>
        </div>
      </div>

      {showWizard && <AddProjectWizard onClose={() => setShowWizard(false)} />}

      {isLoading && (
        <p className="text-sm text-muted-foreground">Loading projects...</p>
      )}
      {error && (
        <p className="text-sm text-destructive">Failed to load projects.</p>
      )}

      {/* Card grid: 2 columns on xl, 1 column otherwise */}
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
        <div className="glass-panel rounded-lg p-8 text-center">
          <p className="mb-2 text-sm text-muted-foreground">
            No projects registered yet.
          </p>
          <p className="text-xs text-muted-foreground">
            Add a project folder with a Dockerfile to get started.
          </p>
        </div>
      )}
      {projects && projects.length > 0 && filtered.length === 0 && (
        <div className="glass-panel rounded-lg p-6 text-center">
          <p className="text-xs text-muted-foreground">
            No projects match this filter.
          </p>
        </div>
      )}
    </div>
  );
}
