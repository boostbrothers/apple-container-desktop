import { openUrl } from "@tauri-apps/plugin-opener";
import {
  Square,
  Play,
  RotateCcw,
  ScrollText,
  Search,
  Trash2,
  Globe,
  Copy,
  SquareTerminal,
} from "lucide-react";
import { Button } from "@/components/ui/button";
import { ListRow } from "@/components/ui/list-row";
import { StatusDot } from "@/components/ui/status-dot";
import { OverflowMenu, type OverflowMenuItem } from "@/components/ui/overflow-menu";
import type { Container } from "../../types";
import { useContainerAction } from "../../hooks/useContainers";
import { useOpenTerminalExec } from "../../hooks/useProjects";

function parseHostPorts(ports: string): string[] {
  if (!ports) return [];
  return ports
    .split(",")
    .map((p) => p.trim().match(/:(\d+)->/))
    .map((m) => (m ? m[1] : null))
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
  const hostPorts = parseHostPorts(container.ports);
  const domainVisible = domainUrl && domainUrl.includes(".");

  const menuItems: OverflowMenuItem[] = [];
  if (isRunning) {
    menuItems.push({
      label: "Open terminal",
      icon: <SquareTerminal />,
      onSelect: () => openTerminal.mutate(container.id),
      disabled: openTerminal.isPending,
    });
  }
  menuItems.push({
    label: "View logs",
    icon: <ScrollText />,
    onSelect: () => onViewLogs(container.id),
  });
  if (onInspect) {
    menuItems.push({
      label: "Inspect",
      icon: <Search />,
      shortcut: "⌘↵",
      onSelect: () => onInspect(container.id),
    });
  }
  menuItems.push({
    label: "Restart",
    icon: <RotateCcw />,
    onSelect: () => action.mutate({ id: container.id, action: "restart" }),
    disabled: action.isPending,
  });
  menuItems.push({
    label: "Remove",
    icon: <Trash2 />,
    destructive: true,
    separator: true,
    shortcut: "⌘⌫",
    onSelect: () => action.mutate({ id: container.id, action: "remove" }),
    disabled: action.isPending,
  });

  return (
    <ListRow
      compact={compact}
      leading={<StatusDot variant={isRunning ? "running" : "stopped"} glow={isRunning} />}
      title={container.name}
      badges={
        <span className="truncate font-mono text-[10.5px] text-muted-foreground">
          {abbreviateImage(container.image)}
        </span>
      }
      onTitleClick={onInspect ? () => onInspect(container.id) : undefined}
      meta={
        hostPorts.length > 0 || domainVisible ? (
          <>
            {hostPorts.slice(0, 3).map((port, i) => (
              <span key={i} className="font-mono text-primary">
                :{port}
              </span>
            ))}
            {hostPorts.length > 3 && (
              <span className="text-muted-foreground">+{hostPorts.length - 3}</span>
            )}
            {hostPorts.length > 0 && domainVisible && (
              <span className="text-muted-foreground/50">→</span>
            )}
            {domainVisible && (
              <span className="flex items-center gap-1">
                <Globe className="h-2.5 w-2.5 shrink-0 text-primary" />
                <button
                  type="button"
                  className="hig-focus-ring cursor-pointer text-primary hover:underline"
                  onClick={(e) => {
                    e.stopPropagation();
                    openUrl(`http://${domainUrl}`);
                  }}
                  title={`http://${domainUrl}`}
                >
                  {domainUrl}
                </button>
                <button
                  type="button"
                  className="inline-flex h-4 w-4 shrink-0 items-center justify-center rounded text-muted-foreground opacity-0 hig-hover-transition hover:text-foreground group-hover/row:opacity-100"
                  onClick={(e) => {
                    e.stopPropagation();
                    navigator.clipboard.writeText(domainUrl!);
                  }}
                  title="Copy domain"
                >
                  <Copy className="h-2.5 w-2.5" />
                </button>
              </span>
            )}
          </>
        ) : null
      }
      actions={
        <>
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
          <OverflowMenu items={menuItems} />
        </>
      }
    />
  );
}
