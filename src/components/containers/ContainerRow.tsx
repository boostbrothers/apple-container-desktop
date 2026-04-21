import { useEffect, useLayoutEffect, useRef, useState } from "react";
import { createPortal } from "react-dom";
import { Button } from "@/components/ui/button";
import {
  SquareTerminal,
  Square,
  Play,
  RotateCcw,
  ScrollText,
  Search,
  Trash2,
  Globe,
  Copy,
  MoreHorizontal,
} from "lucide-react";
import { openUrl } from "@tauri-apps/plugin-opener";
import type { Container } from "../../types";
import { useContainerAction } from "../../hooks/useContainers";
import { useOpenTerminalExec } from "../../hooks/useProjects";
import { cn } from "@/lib/utils";

function parseHostPorts(ports: string): string[] {
  if (!ports) return [];
  return ports
    .split(",")
    .map((p) => {
      const match = p.trim().match(/:(\d+)->/);
      return match ? match[1] : null;
    })
    .filter((p): p is string => p !== null);
}

function abbreviateImage(image: string): string {
  const parts = image.split("/");
  return parts.length > 2 ? parts.slice(-2).join("/") : image;
}

interface ContainerRowProps {
  container: Container;
  onViewLogs: (id: string) => void;
  onInspect?: (id: string) => void;
  showServiceName?: boolean;
  compact?: boolean;
  domainUrl?: string | null;
}

export function ContainerRow({
  container,
  onViewLogs,
  onInspect,
  compact,
  domainUrl,
}: ContainerRowProps) {
  const action = useContainerAction();
  const openTerminal = useOpenTerminalExec();
  const isRunning = container.state === "running";
  const displayName = container.name;
  const hostPorts = parseHostPorts(container.ports);

  const [menuOpen, setMenuOpen] = useState(false);
  const [menuPos, setMenuPos] = useState<{ top: number; left: number } | null>(null);
  const triggerRef = useRef<HTMLButtonElement | null>(null);
  const menuRef = useRef<HTMLDivElement | null>(null);
  const MENU_WIDTH = 180;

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

  const menuItem = (
    label: string,
    icon: React.ReactNode,
    onClick: () => void,
    opts?: { destructive?: boolean; disabled?: boolean }
  ) => (
    <button
      role="menuitem"
      onClick={() => {
        setMenuOpen(false);
        onClick();
      }}
      disabled={opts?.disabled}
      className={cn(
        "flex w-full items-center gap-2 px-3 py-1.5 text-left text-[12.5px]",
        "hover:bg-[var(--glass-bg-hover)] disabled:pointer-events-none disabled:opacity-50",
        opts?.destructive ? "text-destructive" : "text-foreground"
      )}
    >
      {icon}
      <span>{label}</span>
    </button>
  );

  return (
    <div
      className={cn(
        "group/row flex items-center gap-3 transition-colors",
        compact
          ? "px-4 py-2 hover:bg-black/[0.025] dark:hover:bg-white/[0.04]"
          : "glass-card px-4 py-2.5"
      )}
    >
      {/* Status dot */}
      <div
        className={cn(
          "h-2 w-2 shrink-0 rounded-full",
          isRunning
            ? "bg-[var(--status-running-text)] shadow-[var(--status-running-glow)]"
            : "bg-[var(--status-stopped-text)]"
        )}
      />

      {/* Container info */}
      <div className="flex-1 min-w-0">
        <div className="flex items-baseline gap-1.5">
          {onInspect ? (
            <button
              type="button"
              onClick={() => onInspect(container.id)}
              className="truncate text-left text-[13px] font-semibold leading-tight hover:text-primary"
              title="Inspect container"
            >
              {displayName}
            </button>
          ) : (
            <span className="truncate text-[13px] font-semibold leading-tight">{displayName}</span>
          )}
          <span className="truncate font-mono text-[11px] text-muted-foreground">
            {abbreviateImage(container.image)}
          </span>
        </div>
        {(hostPorts.length > 0 || (domainUrl && domainUrl.includes("."))) && (
          <div className="mt-1 flex items-center gap-2 font-mono text-[10.5px] text-muted-foreground">
            {hostPorts.slice(0, 3).map((port, i) => (
              <span key={i} className="text-primary">
                :{port}
              </span>
            ))}
            {hostPorts.length > 3 && (
              <span className="text-muted-foreground">+{hostPorts.length - 3}</span>
            )}
            {hostPorts.length > 0 && domainUrl && domainUrl.includes(".") && (
              <span className="text-muted-foreground/50">→</span>
            )}
            {domainUrl && domainUrl.includes(".") && (
              <span className="flex items-center gap-1">
                <Globe className="h-2.5 w-2.5 text-primary shrink-0" />
                <span
                  className="cursor-pointer text-primary hover:underline"
                  onClick={(e) => {
                    e.stopPropagation();
                    openUrl(`http://${domainUrl}`);
                  }}
                  title={`http://${domainUrl}`}
                >
                  {domainUrl}
                </span>
                <button
                  className="flex h-4 w-4 shrink-0 items-center justify-center rounded text-muted-foreground opacity-0 transition-opacity hover:text-foreground group-hover/row:opacity-100"
                  onClick={(e) => {
                    e.stopPropagation();
                    navigator.clipboard.writeText(domainUrl);
                  }}
                  title="Copy domain"
                >
                  <Copy className="h-2.5 w-2.5" />
                </button>
              </span>
            )}
          </div>
        )}
      </div>

      {/* Primary action (labeled) + overflow menu */}
      <div className="flex shrink-0 items-center gap-1">
        {isRunning ? (
          <Button
            variant="outline"
            size="xs"
            onClick={() => action.mutate({ id: container.id, action: "stop" })}
            disabled={action.isPending}
          >
            <Square className="h-3 w-3" />
            Stop
          </Button>
        ) : (
          <Button
            variant="outline"
            size="xs"
            onClick={() => action.mutate({ id: container.id, action: "start" })}
            disabled={action.isPending}
          >
            <Play className="h-3 w-3" />
            Start
          </Button>
        )}

        <button
          ref={triggerRef}
          aria-haspopup="menu"
          aria-expanded={menuOpen}
          onClick={() => setMenuOpen((v) => !v)}
          className={cn(
            "flex h-6 w-6 items-center justify-center rounded-md text-muted-foreground",
            "hover:bg-black/[0.05] hover:text-foreground dark:hover:bg-white/[0.08]"
          )}
          title="More actions"
        >
          <MoreHorizontal className="h-3.5 w-3.5" />
        </button>
        {menuOpen && menuPos &&
          createPortal(
            <div
              ref={menuRef}
              role="menu"
              style={{
                position: "fixed",
                top: menuPos.top,
                left: menuPos.left,
                width: MENU_WIDTH,
              }}
              className={cn(
                "z-[1000] overflow-hidden rounded-lg",
                "border border-[var(--glass-border)] bg-[var(--popover)] backdrop-blur-xl",
                "shadow-[0_8px_24px_rgba(0,0,0,0.12)]"
              )}
            >
              {isRunning &&
                menuItem(
                  "Open terminal",
                  <SquareTerminal className="h-3.5 w-3.5" />,
                  () => openTerminal.mutate(container.id),
                  { disabled: openTerminal.isPending }
                )}
              {menuItem("View logs", <ScrollText className="h-3.5 w-3.5" />, () => onViewLogs(container.id))}
              {onInspect && menuItem("Inspect", <Search className="h-3.5 w-3.5" />, () => onInspect(container.id))}
              {menuItem(
                "Restart",
                <RotateCcw className="h-3.5 w-3.5" />,
                () => action.mutate({ id: container.id, action: "restart" }),
                { disabled: action.isPending }
              )}
              <div className="my-1 h-px bg-[var(--glass-border)]" />
              {menuItem(
                "Remove",
                <Trash2 className="h-3.5 w-3.5" />,
                () => action.mutate({ id: container.id, action: "remove" }),
                { destructive: true, disabled: action.isPending }
              )}
            </div>,
            document.body
          )}
      </div>
    </div>
  );
}
