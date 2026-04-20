import { useState } from "react";
import { cn } from "@/lib/utils";
import { RotateCw, ChevronRight, Play } from "lucide-react";
import { useSystemStatus, useSystemAction } from "../../hooks/useSystemStatus";
import { useContainers } from "../../hooks/useContainers";
import { useProjects } from "../../hooks/useProjects";
import { useImages } from "../../hooks/useImages";
import { useVolumes } from "../../hooks/useVolumes";
import { useNetworks } from "../../hooks/useNetworks";

export type Page =
  | "containers"
  | "projects"
  | "images"
  | "volumes"
  | "networks"
  | "environment"
  // Settings sub-pages
  | "settings/resources"
  | "settings/registry"
  | "settings/terminal"
  | "settings/update"
  | "settings/appearance";

export type ComposeFilter = string | null;

interface SidebarProps {
  activePage: Page;
  onPageChange: (page: Page) => void;
  composeFilter: ComposeFilter;
  onComposeFilter: (filter: ComposeFilter) => void;
}

export function Sidebar({ activePage, onPageChange, onComposeFilter }: SidebarProps) {
  const { data: status } = useSystemStatus();
  const { data: containers } = useContainers();
  const { data: projects } = useProjects();
  const { data: images } = useImages();
  const { data: volumes } = useVolumes();
  const { data: networks } = useNetworks();
  const systemAction = useSystemAction();
  const isLoading = systemAction.isPending;

  const [settingsOpen, setSettingsOpen] = useState(activePage.startsWith("settings/"));
  const isSettingsPage = activePage.startsWith("settings/");
  const isRunning = !!status?.running;

  const navItem = (
    page: Page,
    label: string,
    count?: number,
    opts?: { indent?: boolean }
  ) => (
    <button
      key={page}
      onClick={() => {
        onPageChange(page);
        if (page === "containers") onComposeFilter(null);
      }}
      className={cn(
        "glass-nav-item flex w-full items-center rounded-lg px-3 py-1.5 text-left text-sm",
        opts?.indent && "pl-7 py-1 text-xs",
        activePage === page
          ? "text-accent-foreground font-medium"
          : "text-muted-foreground hover:text-foreground"
      )}
    >
      <span>{label}</span>
      {typeof count === "number" && (
        <span
          className={cn(
            "ml-auto text-[10.5px] tabular-nums",
            activePage === page ? "text-foreground/70" : "text-muted-foreground/75"
          )}
        >
          {count}
        </span>
      )}
    </button>
  );

  return (
    <div className="glass-sidebar flex h-full w-52 flex-col p-3">
      {/* Brand */}
      <div className="mb-3 flex items-center gap-2 px-1 pb-3 border-b border-[var(--glass-border)]">
        <div
          className="flex h-6 w-6 items-center justify-center rounded-md"
          style={{
            background: "linear-gradient(135deg, oklch(0.58 0.17 249) 0%, oklch(0.46 0.17 249) 100%)",
          }}
        >
          <svg width="12" height="12" viewBox="0 0 16 16" fill="none" stroke="#fff" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round">
            <rect x="2" y="2" width="5" height="5" rx="1" />
            <rect x="9" y="2" width="5" height="5" rx="1" />
            <rect x="2" y="9" width="5" height="5" rx="1" />
            <rect x="9" y="9" width="5" height="5" rx="1" />
          </svg>
        </div>
        <span className="text-[13px] font-semibold tracking-tight">Container</span>
      </div>

      <nav className="flex flex-col gap-0.5 flex-1 overflow-y-auto">
        {navItem("containers", "Containers", containers?.length)}
        {navItem("projects", "Projects", projects?.length)}
        {navItem("images", "Images", images?.length)}
        {navItem("volumes", "Volumes", volumes?.length)}
        {navItem("networks", "Networks", networks?.length)}
        {navItem("environment", "Environment")}

        {/* Settings — expandable */}
        <button
          onClick={() => {
            setSettingsOpen(!settingsOpen);
            if (!isSettingsPage) onPageChange("settings/resources");
          }}
          className={cn(
            "glass-nav-item flex w-full items-center justify-between rounded-lg px-3 py-1.5 text-left text-sm",
            isSettingsPage
              ? "text-accent-foreground font-medium"
              : "text-muted-foreground hover:text-foreground"
          )}
        >
          Settings
          <ChevronRight
            className={cn(
              "h-3 w-3 transition-transform",
              settingsOpen && "rotate-90"
            )}
          />
        </button>
        {settingsOpen && (
          <div className="flex flex-col gap-0.5">
            {navItem("settings/resources", "Resources", undefined, { indent: true })}
            {navItem("settings/registry", "Registry", undefined, { indent: true })}
            {navItem("settings/terminal", "Terminal", undefined, { indent: true })}
            {navItem("settings/update", "Update", undefined, { indent: true })}
            {navItem("settings/appearance", "Appearance", undefined, { indent: true })}
          </div>
        )}
      </nav>

      {/* Daemon status pill — sidebar bottom */}
      <div
        className={cn(
          "mt-3 flex items-center gap-2 rounded-xl px-2.5 py-2",
          "border border-[var(--glass-border)] bg-[var(--glass-bg-hover)]"
        )}
      >
        <div
          className={cn(
            "h-2 w-2 shrink-0 rounded-full",
            isRunning ? "bg-[var(--status-running-text)]" : "bg-[var(--status-stopped-text)]"
          )}
          style={isRunning ? { boxShadow: "var(--status-running-glow)" } : undefined}
        />
        <div className="min-w-0 flex-1 leading-tight">
          <div className="text-[10px] uppercase tracking-wider text-muted-foreground">Daemon</div>
          <div
            className={cn(
              "text-[11.5px] font-semibold",
              isRunning ? "text-[var(--status-running-text)]" : "text-muted-foreground"
            )}
          >
            {isLoading ? "..." : isRunning ? "Running" : "Stopped"}
          </div>
        </div>
        <button
          onClick={() => systemAction.mutate(isRunning ? "restart" : "start")}
          disabled={isLoading}
          className={cn(
            "flex h-6 w-6 shrink-0 items-center justify-center rounded-md",
            "text-muted-foreground hover:bg-[var(--glass-bg-active)] hover:text-foreground",
            "disabled:opacity-50"
          )}
          title={isRunning ? "Restart daemon" : "Start daemon"}
        >
          {isRunning ? <RotateCw className="h-3 w-3" /> : <Play className="h-3 w-3" />}
        </button>
      </div>
    </div>
  );
}
