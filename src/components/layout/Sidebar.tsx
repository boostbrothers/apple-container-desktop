import { useState, type ReactNode } from "react";
import { cn } from "@/lib/utils";
import {
  RotateCw,
  ChevronRight,
  Play,
  FolderKanban,
  KeyRound,
  Package,
  Layers,
  HardDrive,
  Network,
  Globe,
  Building2,
  Cog,
  Boxes,
} from "lucide-react";
import { useSystemStatus, useSystemAction } from "../../hooks/useSystemStatus";
import { useContainers } from "../../hooks/useContainers";
import { useProjects } from "../../hooks/useProjects";
import { useImages } from "../../hooks/useImages";
import { useVolumes } from "../../hooks/useVolumes";
import { useNetworks } from "../../hooks/useNetworks";
import { StatusDot } from "@/components/ui/status-dot";

export type Page =
  // Workspace
  | "projects"
  | "environment"
  // Objects
  | "containers"
  | "images"
  | "volumes"
  | "networks"
  // System
  | "domains"
  | "registries"
  | "settings/resources"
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

interface NavItemSpec {
  page: Page;
  label: string;
  icon: ReactNode;
  count?: number;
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

  const navItem = (item: NavItemSpec, opts?: { indent?: boolean }) => {
    const active = activePage === item.page;
    return (
      <button
        key={item.page}
        onClick={() => {
          onPageChange(item.page);
          if (item.page === "containers") onComposeFilter(null);
        }}
        aria-current={active ? "page" : undefined}
        className={cn(
          "hig-focus-ring hig-hover-transition flex w-full items-center gap-2 rounded-md text-left",
          opts?.indent ? "pl-7 pr-2.5 py-1 hig-callout" : "px-2.5 py-1.5 hig-body",
          active
            ? "bg-[var(--glass-bg-active)] text-foreground font-medium shadow-sm"
            : "text-muted-foreground hover:bg-[var(--glass-bg-hover)] hover:text-foreground",
        )}
      >
        {!opts?.indent && (
          <span
            className={cn(
              "inline-flex h-4 w-4 shrink-0 items-center justify-center [&_svg]:h-[14px] [&_svg]:w-[14px]",
              active ? "text-foreground" : "text-muted-foreground",
            )}
          >
            {item.icon}
          </span>
        )}
        <span className="flex-1 truncate">{item.label}</span>
        {typeof item.count === "number" && (
          <span
            className={cn(
              "hig-footnote tabular-nums",
              active ? "text-foreground/70" : "text-muted-foreground/70",
            )}
          >
            {item.count}
          </span>
        )}
      </button>
    );
  };

  const sectionHeader = (label: string) => (
    <div className="hig-section-header mt-3 mb-1 px-2.5 text-muted-foreground">{label}</div>
  );

  return (
    <aside
      className="glass-sidebar flex h-full flex-col"
      style={{ width: "var(--sidebar-width)", minWidth: "var(--sidebar-width-min)" }}
    >
      {/* Brand — reserves traffic light zone on top */}
      <div
        data-tauri-drag-region
        className="flex items-center gap-2 px-3 border-b border-[var(--glass-border)]"
        style={{ height: "var(--toolbar-height, 52px)", paddingLeft: "calc(var(--traffic-light-zone) - 4px)" }}
      >
        <Boxes className="h-4 w-4 text-primary" />
        <span className="hig-headline tracking-tight">Container</span>
      </div>

      <nav className="flex flex-col flex-1 overflow-y-auto px-1.5 pt-1 pb-2">
        {sectionHeader("Workspace")}
        {navItem({ page: "projects", label: "Projects", icon: <FolderKanban />, count: projects?.length })}
        {navItem({ page: "environment", label: "Environment", icon: <KeyRound /> })}

        {sectionHeader("Objects")}
        {navItem({ page: "containers", label: "Containers", icon: <Package />, count: containers?.length })}
        {navItem({ page: "images", label: "Images", icon: <Layers />, count: images?.length })}
        {navItem({ page: "volumes", label: "Volumes", icon: <HardDrive />, count: volumes?.length })}
        {navItem({ page: "networks", label: "Networks", icon: <Network />, count: networks?.length })}

        {sectionHeader("System")}
        {navItem({ page: "domains", label: "Domains", icon: <Globe /> })}
        {navItem({ page: "registries", label: "Registries", icon: <Building2 /> })}

        {/* Settings — expandable */}
        <button
          type="button"
          onClick={() => {
            setSettingsOpen((v) => !v);
            if (!isSettingsPage) onPageChange("settings/resources");
          }}
          aria-expanded={settingsOpen}
          aria-current={isSettingsPage ? "page" : undefined}
          className={cn(
            "hig-focus-ring hig-hover-transition flex w-full items-center gap-2 rounded-md px-2.5 py-1.5 hig-body text-left",
            isSettingsPage
              ? "bg-[var(--glass-bg-active)] text-foreground font-medium shadow-sm"
              : "text-muted-foreground hover:bg-[var(--glass-bg-hover)] hover:text-foreground",
          )}
        >
          <span className="inline-flex h-4 w-4 shrink-0 items-center justify-center [&_svg]:h-[14px] [&_svg]:w-[14px]">
            <Cog />
          </span>
          <span className="flex-1">Settings</span>
          <ChevronRight
            className={cn("h-3 w-3 shrink-0 transition-transform", settingsOpen && "rotate-90")}
          />
        </button>
        {settingsOpen && (
          <div className="flex flex-col">
            {navItem({ page: "settings/resources", label: "Resources", icon: null }, { indent: true })}
            {navItem({ page: "settings/terminal", label: "Terminal", icon: null }, { indent: true })}
            {navItem({ page: "settings/update", label: "Update", icon: null }, { indent: true })}
            {navItem({ page: "settings/appearance", label: "Appearance", icon: null }, { indent: true })}
          </div>
        )}
      </nav>

      {/* Daemon status pill — sidebar bottom */}
      <div
        className={cn(
          "mx-2 mb-2 flex items-center gap-2 rounded-xl border border-[var(--glass-border)] px-2.5 py-2",
          "bg-[var(--glass-bg-hover)]",
        )}
      >
        <StatusDot variant={isRunning ? "running" : "stopped"} glow={isRunning} />
        <div className="min-w-0 flex-1 leading-tight">
          <div className="hig-section-header text-muted-foreground">Daemon</div>
          <div
            className={cn(
              "hig-callout font-semibold",
              isRunning ? "text-[var(--status-running-text)]" : "text-muted-foreground",
            )}
          >
            {isLoading ? "…" : isRunning ? "Running" : "Stopped"}
          </div>
        </div>
        <button
          type="button"
          onClick={() => systemAction.mutate(isRunning ? "restart" : "start")}
          disabled={isLoading}
          aria-label={isRunning ? "Restart daemon" : "Start daemon"}
          title={isRunning ? "Restart daemon" : "Start daemon"}
          className={cn(
            "hig-focus-ring hig-hover-transition inline-flex h-6 w-6 shrink-0 items-center justify-center rounded-md",
            "text-muted-foreground hover:bg-[var(--glass-bg-active)] hover:text-foreground disabled:opacity-50",
          )}
        >
          {isRunning ? <RotateCw className="h-3 w-3" /> : <Play className="h-3 w-3" />}
        </button>
      </div>
    </aside>
  );
}
