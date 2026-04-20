import { useEffect, useMemo, useRef, useState } from "react";
import { useContainers, usePruneContainers } from "../../hooks/useContainers";
import { useProjects, useProjectAction } from "../../hooks/useProjects";
import { ContainerRow } from "./ContainerRow";
import { ContainerLogs } from "./ContainerLogs";
import { ContainerRun } from "./ContainerRun";
import { ContainerDetail } from "./ContainerDetail";
import { Play, Square, RotateCw, MoreHorizontal, Package } from "lucide-react";
import { cn } from "@/lib/utils";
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
  const [selectedContainer, setSelectedContainer] = useState<{ id: string; view: "inspect" | "logs" } | null>(null);
  const [overflowOpen, setOverflowOpen] = useState(false);
  const overflowRef = useRef<HTMLDivElement | null>(null);

  useEffect(() => {
    if (!overflowOpen) return;
    const onClick = (e: MouseEvent) => {
      if (!overflowRef.current?.contains(e.target as Node)) setOverflowOpen(false);
    };
    document.addEventListener("mousedown", onClick);
    return () => document.removeEventListener("mousedown", onClick);
  }, [overflowOpen]);

  const runningCount = useMemo(
    () => containers?.filter((c) => c.state === "running").length ?? 0,
    [containers]
  );
  const stoppedCount = useMemo(
    () => containers?.filter((c) => c.state !== "running").length ?? 0,
    [containers]
  );

  const filtered = useMemo(() => {
    if (!containers) return [];
    return containers.filter((c) => {
      if (filter === "running" && c.state !== "running") return false;
      if (filter === "stopped" && c.state === "running") return false;
      return true;
    });
  }, [containers, filter]);

  const grouped = useMemo(() => {
    if (!filtered.length) return { groups: [] as { name: string; projectId?: string; containers: Container[] }[], ungrouped: [] as Container[] };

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

  if (selectedContainer?.view === "inspect") {
    return (
      <ContainerDetail
        containerId={selectedContainer.id}
        onBack={() => setSelectedContainer(null)}
        onViewLogs={() => setSelectedContainer({ id: selectedContainer.id, view: "logs" })}
        onNavigateToProject={(projectId) => {
          setSelectedContainer(null);
          onNavigateToProject?.(projectId);
        }}
      />
    );
  }

  if (selectedContainer?.view === "logs") {
    return (
      <ContainerLogs
        containerId={selectedContainer.id}
        onBack={() => setSelectedContainer(null)}
        onViewInspect={() => setSelectedContainer({ id: selectedContainer.id, view: "inspect" })}
        onNavigateToProject={(projectId) => {
          setSelectedContainer(null);
          onNavigateToProject?.(projectId);
        }}
      />
    );
  }

  const totalProjects = grouped.groups.length;
  const subtitle = [
    `${runningCount} running`,
    `${stoppedCount} stopped`,
    totalProjects > 0 && `across ${totalProjects} project${totalProjects !== 1 ? "s" : ""}`,
  ]
    .filter(Boolean)
    .join(" · ");

  const filters: { value: Filter; label: string }[] = [
    { value: "all", label: "All" },
    { value: "running", label: "Running" },
    { value: "stopped", label: "Stopped" },
  ];

  return (
    <div className="flex flex-col gap-5">
      {/* Page header */}
      <header className="flex items-start justify-between gap-4">
        <div className="min-w-0">
          <h1 className="text-[22px] font-semibold tracking-tight leading-tight">Containers</h1>
          <p className="mt-1 text-[12px] text-muted-foreground">{subtitle || "No containers yet"}</p>
        </div>
        <div className="flex items-center gap-2">
          {/* Segmented filter */}
          <div
            role="tablist"
            className="inline-flex rounded-lg border border-[var(--glass-border)] bg-[var(--glass-bg)] p-0.5 backdrop-blur-md"
          >
            {filters.map((f) => (
              <button
                key={f.value}
                role="tab"
                aria-selected={filter === f.value}
                onClick={() => setFilter(f.value)}
                className={cn(
                  "rounded-md px-3 py-1 text-[11.5px] font-medium transition-colors",
                  filter === f.value
                    ? "bg-[var(--glass-bg-active)] text-foreground shadow-sm"
                    : "text-muted-foreground hover:text-foreground"
                )}
              >
                {f.label}
              </button>
            ))}
          </div>
          {/* Overflow menu — Prune etc */}
          <div ref={overflowRef} className="relative">
            <button
              aria-haspopup="menu"
              aria-expanded={overflowOpen}
              onClick={() => setOverflowOpen((v) => !v)}
              className={cn(
                "flex h-7 w-7 items-center justify-center rounded-md",
                "border border-[var(--glass-border)] bg-[var(--glass-bg)] text-muted-foreground",
                "hover:text-foreground hover:bg-[var(--glass-bg-hover)]"
              )}
              title="More actions"
            >
              <MoreHorizontal className="h-4 w-4" />
            </button>
            {overflowOpen && (
              <div
                role="menu"
                className={cn(
                  "absolute right-0 top-8 z-20 min-w-[180px] overflow-hidden rounded-lg",
                  "border border-[var(--glass-border)] bg-[var(--popover)] backdrop-blur-xl",
                  "shadow-[0_8px_24px_rgba(0,0,0,0.12)]"
                )}
              >
                <button
                  role="menuitem"
                  onClick={() => {
                    setOverflowOpen(false);
                    prune.mutate();
                  }}
                  disabled={prune.isPending || stoppedCount === 0}
                  className="flex w-full items-center justify-between px-3 py-2 text-left text-[12.5px] text-destructive hover:bg-[var(--glass-bg-hover)] disabled:pointer-events-none disabled:opacity-50"
                >
                  <span>{prune.isPending ? "Pruning..." : "Prune stopped"}</span>
                  <span className="text-[10.5px] text-muted-foreground tabular-nums">{stoppedCount}</span>
                </button>
              </div>
            )}
          </div>
        </div>
      </header>

      {/* Run input */}
      <ContainerRun />

      {isLoading && <p className="text-sm text-muted-foreground">Loading...</p>}
      {error && <p className="text-sm text-destructive">Failed to load containers.</p>}

      {/* Grouped containers */}
      <div className="flex flex-col gap-3">
        {grouped.groups.map((group) => {
          const runningInGroup = group.containers.filter((c) => c.state === "running").length;
          const allStopped = runningInGroup === 0;
          const allRunning = runningInGroup === group.containers.length;
          return (
            <section
              key={group.name}
              className="overflow-hidden rounded-xl border border-black/[0.06] bg-white shadow-[0_1px_2px_rgba(0,0,0,0.03)] dark:border-white/10 dark:bg-white/[0.04]"
            >
              <header className="flex items-center gap-2 border-b border-black/[0.05] bg-black/[0.02] px-4 py-2.5 dark:border-white/10 dark:bg-white/[0.03]">
                <button
                  type="button"
                  onClick={() => group.projectId && onNavigateToProject?.(group.projectId)}
                  disabled={!group.projectId}
                  className="flex items-center gap-2 text-[13px] font-semibold hover:text-primary disabled:cursor-default disabled:hover:text-foreground"
                >
                  <Package className="h-3.5 w-3.5 text-muted-foreground" />
                  <span>{group.name}</span>
                </button>
                <span
                  className={cn(
                    "inline-flex items-center rounded-full border px-2 py-0.5 text-[10px] font-medium",
                    allRunning
                      ? "border-[var(--status-running-border)] bg-[var(--status-running-bg)] text-[var(--status-running-text)]"
                      : allStopped
                      ? "border-[var(--status-stopped-border)] bg-[var(--status-stopped-bg)] text-[var(--status-stopped-text)]"
                      : "border-[var(--glass-border)] bg-[var(--glass-bg)] text-muted-foreground"
                  )}
                >
                  {allRunning
                    ? `${group.containers.length} running`
                    : allStopped
                    ? "Stopped"
                    : `${runningInGroup}/${group.containers.length} running`}
                </span>
                <div className="ml-auto flex items-center gap-1">
                  {group.projectId && !allStopped && (
                    <button
                      onClick={() => projectAction.mutate({ id: group.projectId!, action: "stop" })}
                      disabled={projectAction.isPending}
                      className="flex h-6 items-center gap-1 rounded-md px-2 text-[11px] text-muted-foreground hover:bg-black/[0.05] hover:text-foreground disabled:opacity-50 dark:hover:bg-white/10"
                      title="Stop project"
                    >
                      <Square className="h-3 w-3" /> Stop
                    </button>
                  )}
                  {group.projectId && allStopped && (
                    <button
                      onClick={() => projectAction.mutate({ id: group.projectId!, action: "up" })}
                      disabled={projectAction.isPending}
                      className="flex h-6 items-center gap-1 rounded-md px-2 text-[11px] text-primary hover:bg-primary/10 disabled:opacity-50"
                      title="Start project"
                    >
                      <Play className="h-3 w-3" /> Start
                    </button>
                  )}
                  {group.projectId && !allStopped && (
                    <button
                      onClick={() => projectAction.mutate({ id: group.projectId!, action: "rebuild" })}
                      disabled={projectAction.isPending}
                      className="flex h-6 w-6 items-center justify-center rounded-md text-muted-foreground hover:bg-black/[0.05] hover:text-foreground disabled:opacity-50 dark:hover:bg-white/10"
                      title="Rebuild"
                    >
                      <RotateCw className="h-3 w-3" />
                    </button>
                  )}
                </div>
              </header>
              <div className="flex flex-col divide-y divide-black/[0.05] dark:divide-white/[0.06]">
                {group.containers.map((container) => (
                  <ContainerRow
                    key={container.id}
                    container={container}
                    onViewLogs={(id) => setSelectedContainer({ id, view: "logs" })}
                    onInspect={(id) => setSelectedContainer({ id, view: "inspect" })}
                    domainUrl={container.hostname || null}
                    compact
                  />
                ))}
              </div>
            </section>
          );
        })}

        {grouped.ungrouped.length > 0 && (
          <section className="overflow-hidden rounded-xl border border-black/[0.06] bg-white shadow-[0_1px_2px_rgba(0,0,0,0.03)] dark:border-white/10 dark:bg-white/[0.04]">
            {grouped.groups.length > 0 && (
              <header className="flex items-center gap-2 border-b border-black/[0.05] bg-black/[0.02] px-4 py-2.5 dark:border-white/10 dark:bg-white/[0.03]">
                <span className="text-[13px] font-semibold text-muted-foreground">Standalone</span>
                <span className="text-[10.5px] text-muted-foreground">{grouped.ungrouped.length}</span>
              </header>
            )}
            <div className="flex flex-col divide-y divide-black/[0.05] dark:divide-white/[0.06]">
              {grouped.ungrouped.map((container) => (
                <ContainerRow
                  key={container.id}
                  container={container}
                  onViewLogs={(id) => setSelectedContainer({ id, view: "logs" })}
                  onInspect={(id) => setSelectedContainer({ id, view: "inspect" })}
                  domainUrl={container.hostname || null}
                  compact
                />
              ))}
            </div>
          </section>
        )}

        {filtered.length === 0 && !isLoading && (
          <div className="rounded-xl border border-dashed border-black/[0.1] bg-white/60 px-8 py-12 text-center dark:border-white/10 dark:bg-white/[0.03]">
            <p className="text-[13.5px] font-medium text-foreground">No containers to show</p>
            <p className="mt-1 text-[12px] text-muted-foreground">
              Run an image above or import a project to get started.
            </p>
          </div>
        )}
      </div>
    </div>
  );
}
