import { useState, useEffect, useLayoutEffect, useRef } from "react";
import { createPortal } from "react-dom";
import { Button } from "@/components/ui/button";
import {
  Play,
  Square,
  RotateCw,
  Trash2,
  Loader2,
  FolderOpen,
  AlertTriangle,
  Globe,
  MoreHorizontal,
  Settings as SettingsIcon,
  Copy,
} from "lucide-react";
import { listen } from "@tauri-apps/api/event";
import { revealItemInDir } from "@tauri-apps/plugin-opener";
import type { Project } from "../../types";
import {
  useProjectAction,
  useRemoveProject,
} from "../../hooks/useProjects";
import { useDnsList } from "../../hooks/useDns";
import { useSwitchProfile } from "../../hooks/useEnvSecrets";
import { AlertDialog } from "@/components/ui/alert-dialog";
import { cn } from "@/lib/utils";

interface ProjectCardProps {
  project: Project;
  onSelect: () => void;
}

type RollupKind = "all_running" | "partial" | "stopped" | "not_created" | "path_missing";

interface Rollup {
  running: number;
  total: number;
  kind: RollupKind;
  label: string;
}

function computeRollup(project: Project): Rollup {
  if (project.status === "path_missing") {
    return { running: 0, total: 0, kind: "path_missing", label: "path missing" };
  }

  // Multi-service mode
  if (project.services.length > 0) {
    const total = project.services.length;
    const running = project.service_statuses.filter((s) => s.status === "running").length;

    if (running === 0) {
      return { running, total, kind: "stopped", label: "stopped" };
    }
    if (running === total) {
      return { running, total, kind: "all_running", label: "all running" };
    }
    return { running, total, kind: "partial", label: "partial" };
  }

  // Single-container mode
  const isRunning = project.status === "running";
  return {
    running: isRunning ? 1 : 0,
    total: 1,
    kind: isRunning ? "all_running" : project.status === "not_created" ? "not_created" : "stopped",
    label: isRunning ? "running" : project.status === "not_created" ? "not started" : "stopped",
  };
}

function RollupMeter({ rollup }: { rollup: Rollup }) {
  if (rollup.total === 0) {
    return <div className="h-1.5 flex-1 rounded-full bg-muted/40" />;
  }
  const runPct = (rollup.running / rollup.total) * 100;
  const stopPct = 100 - runPct;
  return (
    <div className="flex h-1.5 flex-1 overflow-hidden rounded-full bg-muted/40">
      {runPct > 0 && (
        <span style={{ width: `${runPct}%` }} className="bg-[var(--status-running-text)]" />
      )}
      {stopPct > 0 && (
        <span style={{ width: `${stopPct}%` }} className="bg-muted-foreground/30" />
      )}
    </div>
  );
}

function TopologyHint({ project }: { project: Project }) {
  const services = project.services;
  if (services.length === 0) {
    // Single-container: show image/dockerfile only
    const label = project.image || project.dockerfile || "Dockerfile";
    return (
      <div className="flex min-w-0 items-center gap-1.5 overflow-hidden font-mono text-[10.5px] text-muted-foreground">
        <span className="truncate rounded bg-black/[0.04] px-1.5 py-0.5 text-foreground/80 dark:bg-white/[0.06]">
          {label}
        </span>
      </div>
    );
  }

  // Multi-service: find the service with the most incoming dependencies (roots → leaves)
  // For simple display, show up to 4 names with arrows for depends_on chain.
  const maxShow = 4;
  const nodes = services.slice(0, maxShow).map((s) => s.name);
  const overflow = services.length - nodes.length;

  // Detect if any depends_on exists — if so use arrows, otherwise use dots.
  const hasDeps = services.some((s) => s.depends_on.length > 0);
  const sep = hasDeps ? "→" : "·";

  return (
    <div className="flex min-w-0 items-center gap-1 overflow-hidden font-mono text-[10.5px] text-muted-foreground">
      {nodes.map((name, i) => (
        <span key={name} className="flex shrink-0 items-center gap-1">
          {i > 0 && <span className="text-muted-foreground/40">{sep}</span>}
          <span className="truncate rounded bg-black/[0.04] px-1.5 py-0.5 text-foreground/75 dark:bg-white/[0.06]">
            {name}
          </span>
        </span>
      ))}
      {overflow > 0 && <span className="text-muted-foreground/60">+{overflow}</span>}
    </div>
  );
}

export function ProjectCard({ project, onSelect }: ProjectCardProps) {
  const action = useProjectAction();
  const remove = useRemoveProject();
  const [isBusy, setIsBusy] = useState(false);
  const [lastLog, setLastLog] = useState<string | null>(null);
  const switchProfile = useSwitchProfile();
  const { data: dnsList } = useDnsList();

  const rollup = computeRollup(project);
  const domainUrl = project.dns_hostname
    ? `${project.dns_hostname}.${project.dns_domain || dnsList?.default_domain || ""}`
    : null;
  const validDomain = domainUrl && !domainUrl.endsWith(".");

  const [removeDialogOpen, setRemoveDialogOpen] = useState(false);

  // Overflow menu (portal-based to avoid clipping inside the card surface)
  const [menuOpen, setMenuOpen] = useState(false);
  const [menuPos, setMenuPos] = useState<{ top: number; left: number } | null>(null);
  const triggerRef = useRef<HTMLButtonElement | null>(null);
  const menuRef = useRef<HTMLDivElement | null>(null);
  const MENU_WIDTH = 220;

  useLayoutEffect(() => {
    if (!menuOpen || !triggerRef.current) return;
    const rect = triggerRef.current.getBoundingClientRect();
    setMenuPos({
      top: rect.bottom + 4,
      left: Math.max(8, rect.right - MENU_WIDTH),
    });
  }, [menuOpen]);

  useEffect(() => {
    if (!menuOpen) return;
    const onClick = (e: MouseEvent) => {
      const target = e.target as Node;
      if (menuRef.current?.contains(target)) return;
      if (triggerRef.current?.contains(target)) return;
      setMenuOpen(false);
    };
    const close = () => setMenuOpen(false);
    document.addEventListener("mousedown", onClick);
    window.addEventListener("scroll", close, true);
    window.addEventListener("resize", close);
    return () => {
      document.removeEventListener("mousedown", onClick);
      window.removeEventListener("scroll", close, true);
      window.removeEventListener("resize", close);
    };
  }, [menuOpen]);

  useEffect(() => {
    if (!isBusy) return;
    const unlisten = listen<string>(`docker-project-log-${project.id}`, (event) => {
      if (event.payload === "[done]") {
        setIsBusy(false);
        setLastLog(null);
      } else {
        setLastLog(event.payload);
      }
    });
    return () => {
      unlisten.then((fn) => fn());
    };
  }, [isBusy, project.id]);

  const handleAction = (type: "up" | "stop" | "rebuild", e?: React.MouseEvent) => {
    e?.stopPropagation();
    if (type === "up" || type === "rebuild") setIsBusy(true);
    action.mutate(
      { id: project.id, action: type },
      { onError: () => setIsBusy(false) },
    );
  };

  const handleRemove = (e?: React.MouseEvent) => {
    e?.stopPropagation();
    remove.mutate({
      id: project.id,
      stopContainers: project.status === "running",
    });
  };

  const handleRemoveConfirm = () => {
    setRemoveDialogOpen(true);
  };

  const handleReveal = (e?: React.MouseEvent) => {
    e?.stopPropagation();
    revealItemInDir(project.workspace_path);
  };

  const handleCopyPath = () => {
    navigator.clipboard.writeText(project.workspace_path);
  };

  const handleSwitchProfile = (e: React.MouseEvent) => {
    e.stopPropagation();
    const idx = project.profiles.indexOf(project.active_profile);
    const next = project.profiles[(idx + 1) % project.profiles.length];
    switchProfile.mutate({ projectId: project.id, profileName: next });
  };

  const disabled = action.isPending || remove.isPending || isBusy;

  // Ratio colour — muted when stopped, green when all running, default otherwise.
  const ratioColor =
    rollup.kind === "all_running"
      ? "text-[var(--status-running-text)]"
      : rollup.kind === "stopped" || rollup.kind === "not_created"
        ? "text-muted-foreground/60"
        : "text-foreground";

  const labelColor =
    rollup.kind === "all_running"
      ? "text-[var(--status-running-text)]"
      : "text-muted-foreground";

  return (
    <div
      role="button"
      tabIndex={0}
      onClick={onSelect}
      onKeyDown={(e) => {
        if (e.key === "Enter" || e.key === " ") {
          e.preventDefault();
          onSelect();
        }
      }}
      className="group glass-card relative flex cursor-pointer flex-col gap-3 rounded-xl p-4 transition-shadow hover:shadow-[0_4px_14px_rgba(0,0,0,0.06)] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-primary"
    >
      {/* Head: name + meta + hover actions */}
      <div className="flex items-start gap-3">
        <div className="min-w-0 flex-1">
          <div className="flex min-w-0 items-center gap-2">
            <span className="truncate text-[15px] font-semibold leading-tight tracking-tight">
              {project.name}
            </span>
            {rollup.kind === "partial" && (
              <span className="shrink-0 rounded-md bg-amber-500/10 px-1.5 py-0.5 text-[10px] font-medium text-amber-600 dark:text-amber-400">
                {rollup.total - rollup.running} down
              </span>
            )}
            {project.status === "path_missing" && (
              <AlertTriangle className="h-3.5 w-3.5 shrink-0 text-destructive" />
            )}
          </div>
          {/* Meta row */}
          <div className="mt-1 flex min-w-0 flex-wrap items-center gap-1.5 font-mono text-[10.5px] text-muted-foreground">
            <span className="truncate" title={project.workspace_path}>
              {project.dockerfile || "Dockerfile"}
            </span>
            {project.profiles.length > 1 && (
              <>
                <span className="text-muted-foreground/40">·</span>
                <button
                  type="button"
                  onClick={handleSwitchProfile}
                  className="rounded px-1 text-primary hover:bg-primary/10"
                  title="Switch profile"
                >
                  profile: {project.active_profile}
                </button>
              </>
            )}
            {project.watch_mode && (
              <>
                <span className="text-muted-foreground/40">·</span>
                <span>watch</span>
              </>
            )}
            {project.remote_debug && (
              <>
                <span className="text-muted-foreground/40">·</span>
                <span className="text-[#a855f7]">debug:{project.debug_port}</span>
              </>
            )}
          </div>
          {validDomain && (
            <div className="mt-1 flex items-center gap-1 font-mono text-[10px]">
              <Globe className="h-2.5 w-2.5 shrink-0 text-primary" />
              <span className="truncate text-primary">{domainUrl}</span>
            </div>
          )}
        </div>

        {/* Project-scope quick actions — always visible */}
        <div className="flex shrink-0 items-center gap-1">
          {isBusy ? (
            <Loader2 className="h-4 w-4 animate-spin text-muted-foreground" />
          ) : (
            <>
              {project.status === "running" ? (
                <>
                  <Button
                    size="sm"
                    variant="outline"
                    className="h-7 gap-1 px-2.5 text-[11px]"
                    onClick={(e) => handleAction("rebuild", e)}
                    disabled={disabled}
                    title="Rebuild images then restart containers"
                  >
                    <RotateCw className="h-3 w-3" />
                    Rebuild
                  </Button>
                  <Button
                    size="sm"
                    variant="outline"
                    className="h-7 gap-1 px-2.5 text-[11px]"
                    onClick={(e) => handleAction("stop", e)}
                    disabled={disabled}
                    title="Stop containers (network & volumes kept)"
                  >
                    <Square className="h-3 w-3" />
                    Stop
                  </Button>
                </>
              ) : project.status === "path_missing" ? (
                <Button
                  size="sm"
                  variant="destructive"
                  className="h-7 gap-1 px-2.5 text-[11px]"
                  onClick={(e) => {
                    e.stopPropagation();
                    handleRemoveConfirm();
                  }}
                  disabled={disabled}
                >
                  <Trash2 className="h-3 w-3" />
                  Remove
                </Button>
              ) : (
                <Button
                  size="sm"
                  className="h-7 gap-1 px-2.5 text-[11px]"
                  onClick={(e) => handleAction("up", e)}
                  disabled={disabled}
                  title="Start all containers"
                >
                  <Play className="h-3 w-3" />
                  {project.services.length > 0 ? "Up all" : "Up"}
                </Button>
              )}
              <button
                ref={triggerRef}
                type="button"
                aria-haspopup="menu"
                aria-expanded={menuOpen}
                onClick={(e) => {
                  e.stopPropagation();
                  setMenuOpen((v) => !v);
                }}
                className={cn(
                  "flex h-7 w-7 items-center justify-center rounded-md text-muted-foreground",
                  "hover:bg-black/[0.05] hover:text-foreground dark:hover:bg-white/[0.08]",
                  menuOpen && "bg-black/[0.06] text-foreground dark:bg-white/[0.1]",
                )}
                title="More actions"
              >
                <MoreHorizontal className="h-3.5 w-3.5" />
              </button>
            </>
          )}
        </div>
      </div>

      {/* Rollup: ratio + meter */}
      <div className="flex items-center gap-4">
        <div className="shrink-0">
          <div
            className={`font-mono text-[22px] font-semibold leading-none tracking-tight tabular-nums ${ratioColor}`}
          >
            {rollup.running}
            <span className="font-medium text-muted-foreground/40">/{rollup.total}</span>
          </div>
          <div className={`mt-1 text-[10px] font-semibold uppercase tracking-wider ${labelColor}`}>
            {rollup.label}
          </div>
        </div>
        <RollupMeter rollup={rollup} />
      </div>

      {/* Foot: topology + live log/status */}
      <div className="flex min-w-0 items-center gap-3 border-t border-[var(--glass-border)] pt-3 text-[11px] text-muted-foreground">
        <div className="min-w-0 flex-1">
          <TopologyHint project={project} />
        </div>
        {isBusy && lastLog ? (
          <span className="shrink-0 truncate font-mono text-[10px] text-muted-foreground/70">
            {lastLog}
          </span>
        ) : rollup.total > 0 && rollup.running > 0 ? (
          <span className="shrink-0 text-muted-foreground">
            {project.container_ids.length > 0
              ? `${project.container_ids.length} container${project.container_ids.length !== 1 ? "s" : ""}`
              : ""}
          </span>
        ) : null}
      </div>

      {/* Overflow menu — portal so the popover escapes the glass card surface */}
      {menuOpen && menuPos &&
        createPortal(
          <div
            ref={menuRef}
            role="menu"
            style={{ position: "fixed", top: menuPos.top, left: menuPos.left, width: MENU_WIDTH }}
            className={cn(
              "z-[1000] overflow-hidden rounded-lg py-1",
              "border border-[var(--glass-border)] bg-[var(--popover)] backdrop-blur-xl",
              "shadow-[0_12px_32px_rgba(0,0,0,0.12)]",
            )}
            onClick={(e) => e.stopPropagation()}
          >
            <MenuItem
              icon={<SettingsIcon className="h-3.5 w-3.5" />}
              label="Open settings…"
              shortcut="⏎"
              onClick={() => {
                setMenuOpen(false);
                onSelect();
              }}
            />
            <MenuItem
              icon={<FolderOpen className="h-3.5 w-3.5" />}
              label="Reveal in Finder"
              shortcut="⌘R"
              onClick={() => {
                setMenuOpen(false);
                handleReveal();
              }}
            />
            <MenuItem
              icon={<Copy className="h-3.5 w-3.5" />}
              label="Copy project path"
              onClick={() => {
                setMenuOpen(false);
                handleCopyPath();
              }}
            />
            {project.status === "running" && (
              <>
                <MenuSeparator />
                <MenuItem
                  icon={<RotateCw className="h-3.5 w-3.5" />}
                  label="Rebuild"
                  onClick={() => {
                    setMenuOpen(false);
                    handleAction("rebuild");
                  }}
                  disabled={disabled}
                />
                <MenuItem
                  icon={<Square className="h-3.5 w-3.5" />}
                  label="Stop containers"
                  onClick={() => {
                    setMenuOpen(false);
                    handleAction("stop");
                  }}
                  disabled={disabled}
                />
              </>
            )}
            <MenuSeparator />
            <MenuItem
              icon={<Trash2 className="h-3.5 w-3.5" />}
              label="Remove project…"
              shortcut="files kept"
              destructive
              onClick={() => {
                setMenuOpen(false);
                handleRemoveConfirm();
              }}
              disabled={remove.isPending}
            />
          </div>,
          document.body,
        )}

      <AlertDialog
        open={removeDialogOpen}
        onOpenChange={setRemoveDialogOpen}
        title={`Remove project "${project.name}"?`}
        description={
          project.status === "running"
            ? "Containers will be stopped and removed. Files on disk are kept."
            : "Files on disk are kept. You can re-add this folder later."
        }
        confirmLabel="Remove"
        destructive
        confirming={remove.isPending}
        onConfirm={() => {
          setRemoveDialogOpen(false);
          handleRemove();
        }}
      />
    </div>
  );
}

interface MenuItemProps {
  icon: React.ReactNode;
  label: string;
  shortcut?: string;
  destructive?: boolean;
  disabled?: boolean;
  onClick: () => void;
}

function MenuItem({ icon, label, shortcut, destructive, disabled, onClick }: MenuItemProps) {
  return (
    <button
      type="button"
      role="menuitem"
      onClick={onClick}
      disabled={disabled}
      className={cn(
        "flex w-full items-center gap-2 px-3 py-1.5 text-left text-[12.5px] outline-none",
        "hover:bg-[var(--glass-bg-hover)] disabled:pointer-events-none disabled:opacity-50",
        destructive ? "text-destructive" : "text-foreground",
      )}
    >
      <span className="flex h-4 w-4 shrink-0 items-center justify-center opacity-80">
        {icon}
      </span>
      <span className="flex-1 truncate">{label}</span>
      {shortcut && (
        <span className="ml-auto shrink-0 font-mono text-[10.5px] text-muted-foreground">
          {shortcut}
        </span>
      )}
    </button>
  );
}

function MenuSeparator() {
  return <div className="my-1 h-px bg-[var(--glass-border)]" />;
}
