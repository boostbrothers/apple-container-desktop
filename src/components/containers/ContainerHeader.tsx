import { useMemo } from "react";
import { Button } from "@/components/ui/button";
import { StatusBadge } from "@/components/ui/status-badge";
import { Tooltip } from "@/components/ui/tooltip";
import {
  ArrowLeft,
  SquareTerminal,
  Play,
  Square,
  RotateCcw,
  FolderOpen,
  ScrollText,
  Search,
} from "lucide-react";
import { useContainerDetail } from "../../hooks/useContainerDetail";
import { useContainerAction } from "../../hooks/useContainers";
import { useOpenTerminalExec, useProjects } from "../../hooks/useProjects";
import { cn } from "@/lib/utils";

export type ContainerHeaderView = "inspect" | "logs";

interface ContainerHeaderProps {
  containerId: string;
  view: ContainerHeaderView;
  onBack: () => void;
  onViewInspect?: () => void;
  onViewLogs?: () => void;
  onNavigateToProject?: (projectId: string) => void;
}

export function ContainerHeader({
  containerId,
  view,
  onBack,
  onViewInspect,
  onViewLogs,
  onNavigateToProject,
}: ContainerHeaderProps) {
  const { data: detail } = useContainerDetail(containerId);
  const { data: projects } = useProjects();
  const action = useContainerAction();
  const openTerminal = useOpenTerminalExec();

  const project = useMemo(
    () => projects?.find((p) => p.container_ids.includes(containerId)) ?? null,
    [projects, containerId]
  );

  const isRunning = detail?.state === "running";
  const displayName = detail?.name ?? containerId.slice(0, 12);

  return (
    <div className="glass-panel sticky -top-4 z-20 -mx-4 -mt-4 flex flex-col gap-3 border-b border-[var(--glass-border)] px-4 pt-4 pb-0">
      <div className="@container flex flex-wrap items-center gap-3">
        <Button variant="ghost" size="sm" onClick={onBack}>
          <ArrowLeft className="mr-1 h-4 w-4" /> Back
        </Button>
        <h1 className="hig-title-2 truncate">{displayName}</h1>
        {detail && (
          <StatusBadge variant={isRunning ? "running" : "stopped"}>{detail.state}</StatusBadge>
        )}
        <div className="ml-auto flex items-center gap-1">
          {project && onNavigateToProject && (
            <Tooltip label={`Go to project ${project.name}`}>
              <Button
                variant="outline"
                size="sm"
                onClick={() => onNavigateToProject(project.id)}
                aria-label={`Go to project ${project.name}`}
              >
                <FolderOpen className="h-3.5 w-3.5 @2xl:mr-1" />
                <span className="hidden max-w-[160px] truncate @2xl:inline">{project.name}</span>
              </Button>
            </Tooltip>
          )}
          {isRunning ? (
            <Tooltip label="Stop">
              <Button
                variant="outline"
                size="sm"
                onClick={() => action.mutate({ id: containerId, action: "stop" })}
                disabled={action.isPending}
                aria-label="Stop"
              >
                <Square className="h-3.5 w-3.5 @2xl:mr-1" />
                <span className="hidden @2xl:inline">Stop</span>
              </Button>
            </Tooltip>
          ) : (
            <Tooltip label="Start">
              <Button
                variant="outline"
                size="sm"
                onClick={() => action.mutate({ id: containerId, action: "start" })}
                disabled={action.isPending || !detail}
                aria-label="Start"
              >
                <Play className="h-3.5 w-3.5 @2xl:mr-1" />
                <span className="hidden @2xl:inline">Start</span>
              </Button>
            </Tooltip>
          )}
          <Tooltip label="Restart">
            <Button
              variant="outline"
              size="sm"
              onClick={() => action.mutate({ id: containerId, action: "restart" })}
              disabled={action.isPending || !detail}
              aria-label="Restart"
            >
              <RotateCcw className="h-3.5 w-3.5 @2xl:mr-1" />
              <span className="hidden @2xl:inline">Restart</span>
            </Button>
          </Tooltip>
          {isRunning && (
            <Tooltip label="Open in terminal">
              <Button
                variant="outline"
                size="sm"
                onClick={() => openTerminal.mutate(containerId)}
                disabled={openTerminal.isPending}
                aria-label="Open in terminal"
              >
                <SquareTerminal className="h-3.5 w-3.5 @2xl:mr-1" />
                <span className="hidden @2xl:inline">Terminal</span>
              </Button>
            </Tooltip>
          )}
        </div>
      </div>
      <div role="tablist" aria-label="Container view" className="-mb-px flex">
        <HeaderTab
          icon={<Search className="h-3.5 w-3.5" />}
          label="Inspect"
          active={view === "inspect"}
          disabled={view === "inspect" || !onViewInspect}
          onClick={onViewInspect}
        />
        <HeaderTab
          icon={<ScrollText className="h-3.5 w-3.5" />}
          label="Logs"
          active={view === "logs"}
          disabled={view === "logs" || !onViewLogs}
          onClick={onViewLogs}
        />
      </div>
    </div>
  );
}

function HeaderTab({
  icon,
  label,
  active,
  disabled,
  onClick,
}: {
  icon: React.ReactNode;
  label: string;
  active: boolean;
  disabled: boolean;
  onClick?: () => void;
}) {
  return (
    <button
      role="tab"
      aria-selected={active}
      aria-current={active ? "page" : undefined}
      onClick={active ? undefined : onClick}
      disabled={disabled}
      className={cn(
        "hig-focus-ring hig-hover-transition inline-flex items-center gap-1.5 border-b-2 px-4 py-2 hig-body font-medium",
        active
          ? "border-primary text-foreground"
          : "border-transparent text-muted-foreground hover:text-foreground disabled:opacity-50"
      )}
    >
      {icon}
      {label}
    </button>
  );
}
