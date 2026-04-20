import { useMemo, useState } from "react";
import { Button } from "@/components/ui/button";
import {
  ArrowLeft,
  SquareTerminal,
  Copy,
  Globe,
  Eye,
  EyeOff,
  ArrowRight,
} from "lucide-react";
import { useContainerDetail, useContainerStats } from "../../hooks/useContainerDetail";
import { useOpenTerminalExec, useProjects } from "../../hooks/useProjects";
import { useDnsList } from "../../hooks/useDns";
import { ContainerHeader } from "./ContainerHeader";
import { parseEnvEntry } from "@/lib/env-secret";
import type { ContainerDetail as ContainerDetailType } from "@/types";

interface ContainerDetailProps {
  containerId: string;
  onBack: () => void;
  onViewLogs?: () => void;
  onNavigateToProject?: (projectId: string) => void;
}

type InspectTab = "overview" | "environment" | "mounts" | "network" | "raw";

const TABS: { id: InspectTab; label: string }[] = [
  { id: "overview", label: "Overview" },
  { id: "environment", label: "Environment" },
  { id: "mounts", label: "Mounts" },
  { id: "network", label: "Network" },
  { id: "raw", label: "Raw JSON" },
];

export function ContainerDetail({ containerId, onBack, onViewLogs, onNavigateToProject }: ContainerDetailProps) {
  const { data: detail, isLoading, error } = useContainerDetail(containerId);
  const { data: stats } = useContainerStats(containerId);
  const { data: projects } = useProjects();
  const { data: dnsList } = useDnsList();
  const [tab, setTab] = useState<InspectTab>("overview");

  const project = useMemo(
    () => projects?.find((p) => p.container_ids.includes(containerId)) ?? null,
    [projects, containerId]
  );

  const domainUrl = useMemo(() => {
    if (!project || !project.dns_hostname) return null;
    const domain = project.dns_domain || dnsList?.default_domain;
    return domain ? `${project.dns_hostname}.${domain}` : null;
  }, [project, dnsList]);

  if (isLoading) {
    return (
      <div>
        <Button variant="ghost" size="sm" onClick={onBack} className="mb-4">
          <ArrowLeft className="mr-1 h-4 w-4" /> Back
        </Button>
        <p className="text-sm text-muted-foreground">Loading container details...</p>
      </div>
    );
  }

  if (error || !detail) {
    return (
      <div>
        <Button variant="ghost" size="sm" onClick={onBack} className="mb-4">
          <ArrowLeft className="mr-1 h-4 w-4" /> Back
        </Button>
        <p className="text-sm text-destructive">Failed to load container details.</p>
      </div>
    );
  }

  const isRunning = detail.state === "running";
  const tabCount = (id: InspectTab): number | null => {
    switch (id) {
      case "environment":
        return detail.env_vars.length;
      case "mounts":
        return detail.mounts.length;
      case "network":
        return detail.networks.length;
      default:
        return null;
    }
  };

  return (
    <div className="min-w-0 flex flex-col gap-4">
      <ContainerHeader
        containerId={containerId}
        view="inspect"
        onBack={onBack}
        onViewLogs={onViewLogs}
        onNavigateToProject={onNavigateToProject}
      />

      <SummaryHead
        detail={detail}
        containerId={containerId}
        projectName={project?.name ?? null}
        domainUrl={domainUrl}
      />

      <div className="flex items-center gap-0.5 border-b border-[var(--glass-border)] overflow-x-auto">
        {TABS.map((t) => {
          const count = tabCount(t.id);
          const active = tab === t.id;
          return (
            <button
              key={t.id}
              onClick={() => setTab(t.id)}
              className={
                active
                  ? "px-3.5 py-2 -mb-px border-b-2 border-primary text-sm font-semibold text-foreground inline-flex items-center gap-1.5 whitespace-nowrap"
                  : "px-3.5 py-2 -mb-px border-b-2 border-transparent text-sm font-medium text-muted-foreground hover:text-foreground transition-colors inline-flex items-center gap-1.5 whitespace-nowrap"
              }
              aria-current={active ? "page" : undefined}
            >
              {t.label}
              {count != null && count > 0 && (
                <span className="text-[10.5px] font-normal text-muted-foreground tabular-nums">
                  {count}
                </span>
              )}
            </button>
          );
        })}
      </div>

      {tab === "overview" && (
        <OverviewTab
          detail={detail}
          stats={stats}
          containerId={containerId}
          isRunning={isRunning}
        />
      )}
      {tab === "environment" && <EnvironmentTab detail={detail} />}
      {tab === "mounts" && <MountsTab detail={detail} />}
      {tab === "network" && <NetworkTab detail={detail} />}
      {tab === "raw" && <RawTab detail={detail} />}
    </div>
  );
}

function SummaryHead({
  detail,
  containerId,
  projectName,
  domainUrl,
}: {
  detail: ContainerDetailType;
  containerId: string;
  projectName: string | null;
  domainUrl: string | null;
}) {
  const shortId = containerId.slice(0, 12);
  const avatarChar = (detail.name || detail.image || "?")
    .replace(/[^a-z0-9]/gi, "")
    .slice(0, 3)
    .toLowerCase() || "ctr";
  const isRunning = detail.state === "running";

  return (
    <section className="glass-section p-4 flex items-center gap-3.5">
      <div
        aria-hidden
        className="flex h-11 w-11 shrink-0 items-center justify-center rounded-[10px] bg-gradient-to-br from-primary to-[color-mix(in_oklch,var(--primary)_65%,#000)] text-primary-foreground font-mono text-[11px] font-semibold"
      >
        {avatarChar}
      </div>
      <div className="min-w-0 flex-1">
        <div className="flex flex-wrap items-center gap-2">
          <h2 className="text-[17px] font-semibold tracking-tight truncate">
            {detail.name || shortId}
          </h2>
          <StatusBadge state={detail.state} />
          {detail.pid != null && (
            <span className="text-xs text-muted-foreground">
              PID <span className="font-mono text-foreground/70">{detail.pid}</span>
            </span>
          )}
          {detail.restart_policy && (
            <span className="text-xs text-muted-foreground">
              · {detail.restart_policy}
            </span>
          )}
        </div>
        <div className="mt-1 flex flex-wrap items-center gap-x-2 gap-y-1 text-[12px] text-muted-foreground">
          <span className="font-mono text-foreground/70 truncate max-w-[280px]" title={detail.image}>
            {detail.image}
          </span>
          {projectName && (
            <>
              <span className="text-muted-foreground/60">·</span>
              <span>
                project <span className="font-semibold text-foreground">{projectName}</span>
              </span>
            </>
          )}
          <span className="text-muted-foreground/60">·</span>
          <span className="inline-flex items-center gap-1">
            <span className="font-mono text-[11px]">id {shortId}</span>
            <CopyIconButton value={containerId} title="Copy full container id" />
          </span>
          {domainUrl && (
            <>
              <span className="text-muted-foreground/60">·</span>
              <a
                href={`http://${domainUrl}`}
                target="_blank"
                rel="noopener noreferrer"
                className="inline-flex items-center gap-1 font-mono text-[11px] text-primary hover:underline"
              >
                <Globe className="h-3 w-3" />
                {domainUrl}
              </a>
            </>
          )}
          {!isRunning && (
            <>
              <span className="text-muted-foreground/60">·</span>
              <span>{detail.status}</span>
            </>
          )}
        </div>
      </div>
    </section>
  );
}

function StatusBadge({ state }: { state: string }) {
  const running = state === "running";
  return (
    <span
      className={
        running
          ? "inline-flex items-center gap-1.5 rounded-full bg-[color:var(--status-running-bg)] px-2 py-0.5 text-[11px] font-medium text-[color:var(--status-running-text)] border border-[color:var(--status-running-border)]"
          : "inline-flex items-center gap-1.5 rounded-full bg-[color:var(--status-stopped-bg)] px-2 py-0.5 text-[11px] font-medium text-[color:var(--status-stopped-text)] border border-[color:var(--status-stopped-border)]"
      }
    >
      <span
        className={
          running
            ? "h-1.5 w-1.5 rounded-full bg-[color:var(--status-running-text)]"
            : "h-1.5 w-1.5 rounded-full bg-[color:var(--status-stopped-text)]"
        }
        style={running ? { boxShadow: "var(--status-running-glow)" } : undefined}
      />
      {state || "unknown"}
    </span>
  );
}

function OverviewTab({
  detail,
  stats,
  containerId,
  isRunning,
}: {
  detail: ContainerDetailType;
  stats: ReturnType<typeof useContainerStats>["data"];
  containerId: string;
  isRunning: boolean;
}) {
  const openTerminal = useOpenTerminalExec();

  return (
    <div className="grid gap-4 lg:grid-cols-[minmax(0,1fr)_320px] items-start glass-group p-3">
      <div className="flex flex-col gap-3">
        {detail.ports.length > 0 && <PortsCard detail={detail} />}
        <MetadataCard detail={detail} />
        {(detail.restart_policy || detail.cmd || detail.entrypoint || detail.working_dir || detail.user) && (
          <CommandCard detail={detail} />
        )}
        {stats && <ResourceCard stats={stats} />}
      </div>

      <aside className="flex flex-col gap-3">
        {isRunning && (
          <div className="glass-card p-3">
            <div className="text-[11px] font-semibold uppercase tracking-wider text-muted-foreground mb-2">
              Terminal
            </div>
            <div className="flex items-center gap-1.5">
              <code className="text-[11px] font-mono bg-black/25 px-2 py-1 rounded flex-1 truncate text-foreground/75">
                exec -it {containerId.slice(0, 12)} /bin/sh
              </code>
              <Button
                variant="ghost"
                size="icon"
                className="h-7 w-7 shrink-0"
                onClick={() => navigator.clipboard.writeText(`container exec -it ${containerId} /bin/sh`)}
                title="Copy command"
              >
                <Copy className="h-3 w-3" />
              </Button>
              <Button
                variant="ghost"
                size="icon"
                className="h-7 w-7 shrink-0"
                onClick={() => openTerminal.mutate(containerId)}
                disabled={openTerminal.isPending}
                title="Open in external terminal"
              >
                <SquareTerminal className="h-3.5 w-3.5" />
              </Button>
            </div>
            {openTerminal.isError && (
              <p className="text-[11px] text-destructive mt-1.5">
                Failed to open terminal. Check Settings &gt; Terminal.
              </p>
            )}
          </div>
        )}
        {detail.labels.length > 0 && <LabelsCard detail={detail} />}
      </aside>
    </div>
  );
}

function PortsCard({ detail }: { detail: ContainerDetailType }) {
  return (
    <div className="glass-card p-4">
      <div className="flex items-center justify-between mb-2.5">
        <h3 className="text-sm font-semibold">Ports</h3>
        <span className="text-[11px] text-muted-foreground">
          {detail.ports.length} {detail.ports.length === 1 ? "mapping" : "mappings"}
        </span>
      </div>
      <div className="flex flex-col gap-2">
        {detail.ports.map((port, i) => (
          <div
            key={i}
            className="grid grid-cols-[1fr_auto_1fr] items-center gap-3 rounded-lg bg-black/5 dark:bg-white/5 px-3 py-2"
          >
            <div>
              <div className="text-[10px] font-semibold uppercase tracking-wider text-muted-foreground">
                Host
              </div>
              <div className="mt-0.5 font-mono text-[12.5px] text-primary">
                {port.host_port ? `localhost:${port.host_port}` : "—"}
              </div>
            </div>
            <ArrowRight className="h-3.5 w-3.5 text-muted-foreground/50" aria-hidden />
            <div>
              <div className="text-[10px] font-semibold uppercase tracking-wider text-muted-foreground">
                Container
              </div>
              <div className="mt-0.5 font-mono text-[12.5px]">
                :{port.container_port}
                <span className="text-muted-foreground/70">/{port.protocol}</span>
              </div>
            </div>
          </div>
        ))}
      </div>
    </div>
  );
}

function MetadataCard({ detail }: { detail: ContainerDetailType }) {
  return (
    <div className="glass-card p-4">
      <h3 className="mb-2.5 text-sm font-semibold">Overview</h3>
      <dl className="grid grid-cols-[minmax(110px,auto)_1fr] gap-x-4 gap-y-1.5 text-[12.5px]">
        <dt className="text-muted-foreground">Image</dt>
        <dd className="font-mono text-[11.5px] truncate" title={detail.image}>{detail.image}</dd>
        {detail.hostname && (
          <>
            <dt className="text-muted-foreground">Hostname</dt>
            <dd className="font-mono text-[11.5px]">{detail.hostname}</dd>
          </>
        )}
        <dt className="text-muted-foreground">Platform</dt>
        <dd>{detail.platform || "—"}</dd>
        <dt className="text-muted-foreground">Created</dt>
        <dd>{detail.created}</dd>
        <dt className="text-muted-foreground">Status</dt>
        <dd>{detail.status}</dd>
      </dl>
    </div>
  );
}

function CommandCard({ detail }: { detail: ContainerDetailType }) {
  return (
    <div className="grid sm:grid-cols-2 gap-3">
      {detail.restart_policy && (
        <div className="glass-card p-3.5">
          <div className="text-[10.5px] font-semibold uppercase tracking-wider text-muted-foreground">
            Restart policy
          </div>
          <div className="mt-1 font-mono text-[12.5px]">{detail.restart_policy}</div>
        </div>
      )}
      {(detail.cmd || detail.entrypoint) && (
        <div className="glass-card p-3.5">
          <div className="text-[10.5px] font-semibold uppercase tracking-wider text-muted-foreground">
            Command
          </div>
          <div
            className="mt-1 font-mono text-[12.5px] truncate"
            title={[detail.entrypoint, detail.cmd].filter(Boolean).join(" ")}
          >
            <span className="text-muted-foreground">$</span>{" "}
            {[detail.entrypoint, detail.cmd].filter(Boolean).join(" ") || "—"}
          </div>
        </div>
      )}
      {detail.working_dir && (
        <div className="glass-card p-3.5">
          <div className="text-[10.5px] font-semibold uppercase tracking-wider text-muted-foreground">
            Working dir
          </div>
          <div className="mt-1 font-mono text-[12.5px] truncate" title={detail.working_dir}>
            {detail.working_dir}
          </div>
        </div>
      )}
      {detail.user && (
        <div className="glass-card p-3.5">
          <div className="text-[10.5px] font-semibold uppercase tracking-wider text-muted-foreground">
            User
          </div>
          <div className="mt-1 font-mono text-[12.5px]">{detail.user}</div>
        </div>
      )}
    </div>
  );
}

function ResourceCard({ stats }: { stats: NonNullable<ReturnType<typeof useContainerStats>["data"]> }) {
  const rows: [string, string][] = [
    ["CPU", stats.cpu_percent],
    ["Memory", `${stats.memory_usage} / ${stats.memory_limit} (${stats.memory_percent})`],
    ["Net I/O", stats.net_io],
    ["Block I/O", stats.block_io],
    ["PIDs", stats.pids],
  ];
  return (
    <div className="glass-card p-4">
      <h3 className="mb-2.5 text-sm font-semibold">Resource usage</h3>
      <dl className="grid grid-cols-[minmax(110px,auto)_1fr] gap-x-4 gap-y-1.5 text-[12.5px]">
        {rows.map(([k, v]) => (
          <FragmentDD key={k} k={k} v={v} />
        ))}
      </dl>
    </div>
  );
}

function FragmentDD({ k, v }: { k: string; v: string }) {
  return (
    <>
      <dt className="text-muted-foreground">{k}</dt>
      <dd className="font-mono text-[11.5px]">{v}</dd>
    </>
  );
}

function LabelsCard({ detail }: { detail: ContainerDetailType }) {
  return (
    <div className="glass-card p-3 flex flex-col gap-1.5 max-h-[400px] overflow-hidden">
      <div className="flex items-center justify-between">
        <h3 className="text-sm font-semibold">Labels</h3>
        <span className="text-[11px] text-muted-foreground tabular-nums">
          {detail.labels.length}
        </span>
      </div>
      <div className="overflow-y-auto -mx-1">
        <div className="flex flex-col">
          {detail.labels.map((label, i) => (
            <div
              key={i}
              className="grid grid-cols-[minmax(0,40%)_minmax(0,60%)] gap-2 px-1 py-1 border-b border-[var(--glass-border)]/60 last:border-0 text-[11px]"
            >
              <span className="font-mono text-muted-foreground truncate" title={label.key}>{label.key}</span>
              <span className="font-mono break-all">{label.value}</span>
            </div>
          ))}
        </div>
      </div>
    </div>
  );
}

function EnvironmentTab({ detail }: { detail: ContainerDetailType }) {
  if (detail.env_vars.length === 0) {
    return <EmptyCard message="This container has no environment variables." />;
  }
  const rows = detail.env_vars.map((raw, i) => ({ idx: i, ...parseEnvEntry(raw) }));
  return (
    <div className="glass-section p-0 overflow-hidden">
      <div className="flex items-center justify-between px-4 py-2.5 border-b border-[var(--glass-border)]">
        <h3 className="text-sm font-semibold">
          Environment
          <span className="ml-2 text-[11px] font-normal text-muted-foreground">
            {rows.length} variables
          </span>
        </h3>
        <span className="text-[10.5px] text-muted-foreground">
          Secrets are masked by default
        </span>
      </div>
      <div className="max-h-[520px] overflow-y-auto divide-y divide-[var(--glass-border)]/60">
        {rows.map((row) => (
          <EnvRow key={row.idx} row={row} />
        ))}
      </div>
    </div>
  );
}

function EnvRow({ row }: { row: ReturnType<typeof parseEnvEntry> & { idx: number } }) {
  const [revealed, setRevealed] = useState(false);
  const shown = row.isSecret && !revealed ? row.displayValue : row.rawValue;
  return (
    <div className="grid grid-cols-[minmax(140px,220px)_1fr_auto] gap-x-4 items-center px-4 py-2 hover:bg-[var(--glass-bg-hover)]">
      <div className="flex items-center gap-2 min-w-0">
        <span className="font-mono text-[12px] text-muted-foreground truncate" title={row.key}>
          {row.key}
        </span>
        {row.isSecret && (
          <span className="text-[9px] font-semibold tracking-wider uppercase rounded px-1.5 py-0.5 bg-rose-500/15 text-rose-500">
            Secret
          </span>
        )}
      </div>
      <div className="font-mono text-[11.5px] break-all min-w-0">
        {shown || <span className="text-muted-foreground/60">(empty)</span>}
      </div>
      <div className="flex items-center gap-0.5">
        {row.isSecret && (
          <Button
            variant="ghost"
            size="icon"
            className="h-7 w-7"
            onClick={() => setRevealed((v) => !v)}
            title={revealed ? "Hide value" : "Reveal value"}
            aria-label={revealed ? "Hide value" : "Reveal value"}
          >
            {revealed ? <EyeOff className="h-3.5 w-3.5" /> : <Eye className="h-3.5 w-3.5" />}
          </Button>
        )}
        <CopyIconButton value={row.rawValue} title="Copy value" />
      </div>
    </div>
  );
}

function MountsTab({ detail }: { detail: ContainerDetailType }) {
  if (detail.mounts.length === 0) {
    return <EmptyCard message="This container has no mounts." />;
  }
  return (
    <div className="glass-section p-0 overflow-hidden">
      <div className="flex items-center justify-between px-4 py-2.5 border-b border-[var(--glass-border)]">
        <h3 className="text-sm font-semibold">Mounts</h3>
        <span className="text-[11px] text-muted-foreground">
          {detail.mounts.length} {detail.mounts.length === 1 ? "mount" : "mounts"}
        </span>
      </div>
      <div className="divide-y divide-[var(--glass-border)]/60">
        {detail.mounts.map((m, i) => (
          <div
            key={i}
            className="grid grid-cols-[1fr_auto_1fr_auto] items-center gap-3 px-4 py-3 hover:bg-[var(--glass-bg-hover)]"
          >
            <div className="min-w-0">
              <div className="text-[10px] font-semibold uppercase tracking-wider text-muted-foreground">
                Host {m.mount_type === "volume" ? "volume" : "path"}
              </div>
              <div className="mt-0.5 font-mono text-[11.5px] break-all">{m.source}</div>
            </div>
            <ArrowRight className="h-3.5 w-3.5 text-muted-foreground/50" aria-hidden />
            <div className="min-w-0">
              <div className="text-[10px] font-semibold uppercase tracking-wider text-muted-foreground">
                Container
              </div>
              <div className="mt-0.5 font-mono text-[11.5px] break-all">{m.destination}</div>
            </div>
            <div className="flex flex-wrap gap-1 justify-end">
              <MountChip label={m.mount_type} />
              {m.mode && <MountChip label={m.mode} />}
            </div>
          </div>
        ))}
      </div>
    </div>
  );
}

function MountChip({ label }: { label: string }) {
  return (
    <span className="inline-flex items-center rounded px-1.5 py-0.5 bg-black/5 dark:bg-white/10 font-mono text-[10.5px] text-foreground/70">
      {label}
    </span>
  );
}

function NetworkTab({ detail }: { detail: ContainerDetailType }) {
  if (detail.networks.length === 0) {
    return <EmptyCard message="This container isn't attached to any network." />;
  }
  return (
    <div className="flex flex-col gap-3">
      {detail.networks.map((net, i) => (
        <div key={i} className="glass-section p-4">
          <div className="flex items-center justify-between mb-2.5">
            <h3 className="text-sm font-semibold">{net.name}</h3>
          </div>
          <dl className="grid grid-cols-[minmax(110px,auto)_1fr] gap-x-4 gap-y-1.5 text-[12.5px]">
            {net.hostname && (
              <>
                <dt className="text-muted-foreground">Hostname</dt>
                <dd className="font-mono text-[11.5px]">{net.hostname}</dd>
              </>
            )}
            <dt className="text-muted-foreground">IPv4</dt>
            <dd className="font-mono text-[11.5px]">{net.ip_address || "—"}</dd>
            {net.gateway && (
              <>
                <dt className="text-muted-foreground">Gateway</dt>
                <dd className="font-mono text-[11.5px]">{net.gateway}</dd>
              </>
            )}
            {net.mac_address && (
              <>
                <dt className="text-muted-foreground">MAC</dt>
                <dd className="font-mono text-[11.5px]">{net.mac_address}</dd>
              </>
            )}
          </dl>
        </div>
      ))}
    </div>
  );
}

function RawTab({ detail }: { detail: ContainerDetailType }) {
  const [copied, setCopied] = useState(false);
  if (!detail.raw_json) return <EmptyCard message="Raw inspect JSON is not available for this container." />;

  const handleCopy = async () => {
    try {
      await navigator.clipboard.writeText(detail.raw_json);
      setCopied(true);
      setTimeout(() => setCopied(false), 1500);
    } catch (e) {
      console.error("Copy failed:", e);
    }
  };

  return (
    <div className="glass-section p-0 overflow-hidden">
      <div className="flex items-center justify-between px-4 py-2.5 border-b border-[var(--glass-border)]">
        <h3 className="text-sm font-semibold">Raw JSON</h3>
        <Button variant="ghost" size="sm" onClick={handleCopy} className="h-7 text-xs">
          {copied ? "Copied" : "Copy"}
        </Button>
      </div>
      <pre className="max-h-[640px] overflow-auto bg-black/85 text-[11px] leading-relaxed text-zinc-200 font-mono p-4 whitespace-pre-wrap break-all">
        {detail.raw_json}
      </pre>
    </div>
  );
}

function EmptyCard({ message }: { message: string }) {
  return (
    <div className="glass-section p-8 text-center text-sm text-muted-foreground">{message}</div>
  );
}

function CopyIconButton({ value, title }: { value: string; title: string }) {
  const [copied, setCopied] = useState(false);
  const handle = async () => {
    try {
      await navigator.clipboard.writeText(value);
      setCopied(true);
      setTimeout(() => setCopied(false), 1200);
    } catch (e) {
      console.error("Copy failed:", e);
    }
  };
  return (
    <button
      type="button"
      onClick={handle}
      title={title}
      aria-label={title}
      className="inline-flex h-5 w-5 items-center justify-center rounded text-muted-foreground hover:bg-[var(--glass-bg-hover)] hover:text-foreground transition-colors"
    >
      <Copy className={copied ? "h-3 w-3 text-primary" : "h-3 w-3"} />
    </button>
  );
}
