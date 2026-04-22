import { useMemo, useState } from "react";
import { Package, Play, Square, RotateCw, Sparkles } from "lucide-react";
import { useContainers, usePruneContainers } from "../../hooks/useContainers";
import { useProjects, useProjectAction } from "../../hooks/useProjects";
import { ContainerRow } from "./ContainerRow";
import { ContainerLogs } from "./ContainerLogs";
import { ContainerRun } from "./ContainerRun";
import { ContainerDetail } from "./ContainerDetail";
import { PageHeader } from "@/components/ui/page-header";
import { SectionCard } from "@/components/ui/section-card";
import { EmptyState } from "@/components/ui/empty-state";
import { SegmentedControl } from "@/components/ui/segmented-control";
import { OverflowMenu } from "@/components/ui/overflow-menu";
import { StatusBadge } from "@/components/ui/status-badge";
import { Tooltip } from "@/components/ui/tooltip";
import type { Container } from "../../types";

type Filter = "all" | "running" | "stopped";

interface ContainerListProps {
  composeFilter?: string | null;
  onNavigateToProject?: (projectId: string) => void;
}

export function ContainerList({ onNavigateToProject }: ContainerListProps) {
  const { data: containers, isLoading, error } = useContainers();
  const { data: allProjects } = useProjects();
  const prune = usePruneContainers();
  const projectAction = useProjectAction();
  const [filter, setFilter] = useState<Filter>("all");
  const [selected, setSelected] = useState<{ id: string; view: "inspect" | "logs" } | null>(null);

  const runningCount = containers?.filter((c) => c.state === "running").length ?? 0;
  const stoppedCount = containers?.filter((c) => c.state !== "running").length ?? 0;

  const filtered = useMemo(() => {
    if (!containers) return [];
    return containers.filter((c) => {
      if (filter === "running" && c.state !== "running") return false;
      if (filter === "stopped" && c.state === "running") return false;
      return true;
    });
  }, [containers, filter]);

  const grouped = useMemo(() => {
    if (!filtered.length)
      return {
        groups: [] as { name: string; projectId?: string; containers: Container[] }[],
        ungrouped: [] as Container[],
      };

    const projectMap = new Map<string, Container[]>();
    for (const c of filtered) {
      let projectName = c.project;
      if (!projectName && allProjects) {
        const match = allProjects.find((p) => p.container_ids.includes(c.id));
        if (match) projectName = match.name;
      }
      if (projectName) {
        const list = projectMap.get(projectName) || [];
        list.push(c);
        projectMap.set(projectName, list);
      }
    }

    const groups = Array.from(projectMap.entries()).map(([name, list]) => ({
      name,
      projectId: allProjects?.find((p) => p.name === name)?.id,
      containers: list,
    }));
    const assigned = new Set(groups.flatMap((g) => g.containers.map((c) => c.id)));
    const ungrouped = filtered.filter((c) => !assigned.has(c.id));
    return { groups, ungrouped };
  }, [filtered, allProjects]);

  if (selected?.view === "inspect") {
    return (
      <ContainerDetail
        containerId={selected.id}
        onBack={() => setSelected(null)}
        onViewLogs={() => setSelected({ id: selected.id, view: "logs" })}
        onNavigateToProject={(projectId) => {
          setSelected(null);
          onNavigateToProject?.(projectId);
        }}
      />
    );
  }

  if (selected?.view === "logs") {
    return (
      <ContainerLogs
        containerId={selected.id}
        onBack={() => setSelected(null)}
        onViewInspect={() => setSelected({ id: selected.id, view: "inspect" })}
        onNavigateToProject={(projectId) => {
          setSelected(null);
          onNavigateToProject?.(projectId);
        }}
      />
    );
  }

  const totalProjects = grouped.groups.length;
  const subtitle =
    containers && containers.length > 0
      ? [
          `${runningCount} running`,
          `${stoppedCount} stopped`,
          totalProjects > 0 && `across ${totalProjects} project${totalProjects !== 1 ? "s" : ""}`,
        ]
          .filter(Boolean)
          .join(" · ")
      : "No containers yet";

  return (
    <div className="flex flex-col gap-5">
      <PageHeader
        title="Containers"
        subtitle={subtitle}
        actions={
          <>
            <SegmentedControl
              value={filter}
              onChange={setFilter}
              ariaLabel="Filter containers"
              options={[
                { value: "all", label: "All" },
                { value: "running", label: "Running" },
                { value: "stopped", label: "Stopped" },
              ]}
            />
            <OverflowMenu
              items={[
                {
                  label: prune.isPending ? "Pruning…" : "Prune stopped",
                  icon: <Sparkles />,
                  destructive: true,
                  disabled: prune.isPending || stoppedCount === 0,
                  onSelect: () => prune.mutate(),
                },
              ]}
            />
          </>
        }
      />

      <ContainerRun />

      {isLoading && <p className="hig-callout text-muted-foreground">Loading…</p>}
      {error && <p className="hig-callout text-destructive">Failed to load containers.</p>}

      <div className="flex flex-col gap-3">
        {grouped.groups.map((group) => {
          const runningInGroup = group.containers.filter((c) => c.state === "running").length;
          const allStopped = runningInGroup === 0;
          const allRunning = runningInGroup === group.containers.length;

          const groupBadge = allRunning ? (
            <StatusBadge variant="running">{group.containers.length} running</StatusBadge>
          ) : allStopped ? (
            <StatusBadge variant="stopped">Stopped</StatusBadge>
          ) : (
            <StatusBadge variant="info">
              {runningInGroup}/{group.containers.length} running
            </StatusBadge>
          );

          return (
            <SectionCard
              key={group.name}
              title={group.name}
              titleIcon={<Package className="h-3.5 w-3.5 text-muted-foreground" />}
              onTitleClick={group.projectId ? () => onNavigateToProject?.(group.projectId!) : undefined}
              badge={groupBadge}
              actions={
                <>
                  {group.projectId && !allStopped && (
                    <Tooltip label="Stop project">
                      <button
                        type="button"
                        onClick={() => projectAction.mutate({ id: group.projectId!, action: "stop" })}
                        disabled={projectAction.isPending}
                        aria-label="Stop project"
                        className="hig-focus-ring hig-hover-transition inline-flex h-6 items-center gap-1 rounded-md px-2 hig-footnote text-muted-foreground hover:bg-[var(--glass-bg-hover)] hover:text-foreground disabled:opacity-50"
                      >
                        <Square className="h-3 w-3" /> Stop
                      </button>
                    </Tooltip>
                  )}
                  {group.projectId && allStopped && (
                    <Tooltip label="Start project">
                      <button
                        type="button"
                        onClick={() => projectAction.mutate({ id: group.projectId!, action: "up" })}
                        disabled={projectAction.isPending}
                        aria-label="Start project"
                        className="hig-focus-ring hig-hover-transition inline-flex h-6 items-center gap-1 rounded-md px-2 hig-footnote text-primary hover:bg-primary/10 disabled:opacity-50"
                      >
                        <Play className="h-3 w-3" /> Start
                      </button>
                    </Tooltip>
                  )}
                  {group.projectId && !allStopped && (
                    <Tooltip label="Rebuild">
                      <button
                        type="button"
                        onClick={() => projectAction.mutate({ id: group.projectId!, action: "rebuild" })}
                        disabled={projectAction.isPending}
                        aria-label="Rebuild project"
                        className="hig-focus-ring hig-hover-transition inline-flex h-6 w-6 items-center justify-center rounded-md text-muted-foreground hover:bg-[var(--glass-bg-hover)] hover:text-foreground disabled:opacity-50"
                      >
                        <RotateCw className="h-3 w-3" />
                      </button>
                    </Tooltip>
                  )}
                </>
              }
            >
              {group.containers.map((container) => (
                <ContainerRow
                  key={container.id}
                  container={container}
                  onViewLogs={(id) => setSelected({ id, view: "logs" })}
                  onInspect={(id) => setSelected({ id, view: "inspect" })}
                  domainUrl={container.hostname || null}
                  compact
                />
              ))}
            </SectionCard>
          );
        })}

        {grouped.ungrouped.length > 0 && (
          <SectionCard
            title={grouped.groups.length > 0 ? "Standalone" : undefined}
            badge={
              grouped.groups.length > 0 ? (
                <span className="hig-footnote text-muted-foreground">{grouped.ungrouped.length}</span>
              ) : undefined
            }
          >
            {grouped.ungrouped.map((container) => (
              <ContainerRow
                key={container.id}
                container={container}
                onViewLogs={(id) => setSelected({ id, view: "logs" })}
                onInspect={(id) => setSelected({ id, view: "inspect" })}
                domainUrl={container.hostname || null}
                compact
              />
            ))}
          </SectionCard>
        )}

        {filtered.length === 0 && !isLoading && (
          <EmptyState
            icon={<Package />}
            title="No containers to show"
            description="Run an image above or import a project to get started."
          />
        )}
      </div>
    </div>
  );
}
