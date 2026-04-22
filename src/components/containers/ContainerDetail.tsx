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
  FileText,
  KeyRound,
  HardDrive,
  Network as NetworkIcon,
  Code2,
} from "lucide-react";
import { useContainerDetail, useContainerStats } from "../../hooks/useContainerDetail";
import { useOpenTerminalExec, useProjects } from "../../hooks/useProjects";
import { useDnsList } from "../../hooks/useDns";
import { ContainerHeader } from "./ContainerHeader";
import { parseEnvEntry } from "@/lib/env-secret";
import { StatusBadge as SharedStatusBadge } from "@/components/ui/status-badge";
import { SectionCard } from "@/components/ui/section-card";
import { EmptyState } from "@/components/ui/empty-state";
import { Tooltip } from "@/components/ui/tooltip";
import { Inspector, type InspectorTab } from "@/components/ui/inspector";
import type { ContainerDetail as ContainerDetailType } from "@/types";

interface ContainerDetailProps {
  containerId: string;
  onBack: () => void;
  onViewLogs?: () => void;
  onNavigateToProject?: (projectId: string) => void;
}

type InspectTab = "overview" | "environment" | "mounts" | "network" | "raw";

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
        <p className="hig-callout text-muted-foreground">Loading container details…</p>
      </div>
    );
  }

  if (error || !detail) {
    return (
      <div>
        <Button variant="ghost" size="sm" onClick={onBack} className="mb-4">
          <ArrowLeft className="mr-1 h-4 w-4" /> Back
        </Button>
        <p className="hig-callout text-destructive">Failed to load container details.</p>
      </div>
    );
  }

  const isRunning = detail.state === "running";

  const tabs: InspectorTab<InspectTab>[] = [
    { value: "overview", label: "Overview", icon: <FileText /> },
    { value: "environment", label: "Environment", icon: <KeyRound />, count: detail.env_vars.length || undefined },
    { value: "mounts", label: "Mounts", icon: <HardDrive />, count: detail.mounts.length || undefined },
    { value: "network", label: "Network", icon: <NetworkIcon />, count: detail.networks.length || undefined },
    { value: "raw", label: "Raw JSON", icon: <Code2 /> },
  ];

  return (
    <div className="flex h-full min-w-0 flex-col gap-4">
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

      <div className="min-h-0 flex-1">
        <Inspector tabs={tabs} activeTab={tab} onTabChange={setTab}>
          <div className="py-4">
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
        </Inspector>
      </div>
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
    <section className="glass-section flex items-center gap-3.5 rounded-xl p-4">
      <div
        aria-hidden
        className="flex h-11 w-11 shrink-0 items-center justify-center rounded-[10px] bg-gradient-to-br from-primary to-[color-mix(in_oklch,var(--primary)_65%,#000)] font-mono text-[11px] font-semibold text-primary-foreground"
      >
        {avatarChar}
      </div>
      <div className="min-w-0 flex-1">
        <div className="flex flex-wrap items-center gap-2">
          <h2 className="hig-title-2 truncate">{detail.name || shortId}</h2>
          <StatusPill state={detail.state} />
          {detail.pid != null && (
            <span className="hig-footnote text-muted-foreground">
              PID <span className="font-mono text-foreground/70">{detail.pid}</span>
            </span>
          )}
          {detail.restart_policy && (
            <span className="hig-footnote text-muted-foreground">· {detail.restart_policy}</span>
          )}
        </div>
        <div className="mt-1 flex flex-wrap items-center gap-x-2 gap-y-1 hig-footnote text-muted-foreground">
          <span className="max-w-[280px] truncate font-mono text-foreground/70" title={detail.image}>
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
            <span className="font-mono">id {shortId}</span>
            <CopyIconButton value={containerId} label="Copy full container id" />
          </span>
          {domainUrl && (
            <>
              <span className="text-muted-foreground/60">·</span>
              <a
                href={`http://${domainUrl}`}
                target="_blank"
                rel="noopener noreferrer"
                className="hig-focus-ring inline-flex items-center gap-1 rounded font-mono text-primary hover:underline"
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

function StatusPill({ state }: { state: string }) {
  const running = state === "running";
  return (
    <SharedStatusBadge variant={running ? "running" : "stopped"}>
      {state || "unknown"}
    </SharedStatusBadge>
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
  return (
    <div className="grid items-start gap-4 lg:grid-cols-[minmax(0,1fr)_320px]">
      <div className="flex flex-col gap-4">
        {detail.ports.length > 0 && <PortsCard detail={detail} />}
        <MetadataCard detail={detail} />
        {(detail.restart_policy || detail.cmd || detail.entrypoint || detail.working_dir || detail.user) && (
          <CommandCard detail={detail} />
        )}
        {stats && <ResourceCard stats={stats} />}
      </div>

      <aside className="flex flex-col gap-4">
        {isRunning && <TerminalCard containerId={containerId} />}
        {detail.labels.length > 0 && <LabelsCard detail={detail} />}
      </aside>
    </div>
  );
}

function TerminalCard({ containerId }: { containerId: string }) {
  const openTerminal = useOpenTerminalExec();
  return (
    <SectionCard title="Terminal" divided={false}>
      <div className="flex flex-col gap-2 p-4">
        <div className="flex items-center gap-1.5">
          <code className="flex-1 truncate rounded bg-black/25 px-2 py-1 font-mono hig-footnote text-foreground/80">
            exec -it {containerId.slice(0, 12)} /bin/sh
          </code>
          <Tooltip label="Copy command">
            <Button
              variant="ghost"
              size="icon"
              className="h-7 w-7 shrink-0"
              onClick={() =>
                navigator.clipboard.writeText(`container exec -it ${containerId} /bin/sh`)
              }
              aria-label="Copy command"
            >
              <Copy className="h-3 w-3" />
            </Button>
          </Tooltip>
          <Tooltip label="Open in terminal">
            <Button
              variant="ghost"
              size="icon"
              className="h-7 w-7 shrink-0"
              onClick={() => openTerminal.mutate(containerId)}
              disabled={openTerminal.isPending}
              aria-label="Open in external terminal"
            >
              <SquareTerminal className="h-3.5 w-3.5" />
            </Button>
          </Tooltip>
        </div>
        {openTerminal.isError && (
          <p className="hig-footnote text-destructive">
            Failed to open terminal. Check Settings &gt; Terminal.
          </p>
        )}
      </div>
    </SectionCard>
  );
}

function PortsCard({ detail }: { detail: ContainerDetailType }) {
  return (
    <SectionCard
      title="Ports"
      badge={
        <span className="hig-footnote text-muted-foreground">
          {detail.ports.length} {detail.ports.length === 1 ? "mapping" : "mappings"}
        </span>
      }
    >
      {detail.ports.map((port, i) => (
        <div
          key={i}
          className="grid grid-cols-[1fr_auto_1fr] items-center gap-3 px-4 py-2.5"
        >
          <div>
            <div className="hig-section-header">Host</div>
            <div className="mt-0.5 font-mono hig-body text-primary">
              {port.host_port ? `localhost:${port.host_port}` : "—"}
            </div>
          </div>
          <ArrowRight className="h-3.5 w-3.5 text-muted-foreground/50" aria-hidden />
          <div>
            <div className="hig-section-header">Container</div>
            <div className="mt-0.5 font-mono hig-body">
              :{port.container_port}
              <span className="text-muted-foreground/70">/{port.protocol}</span>
            </div>
          </div>
        </div>
      ))}
    </SectionCard>
  );
}

function MetadataCard({ detail }: { detail: ContainerDetailType }) {
  const rows: [string, string | null | undefined][] = [
    ["Image", detail.image],
    ["Hostname", detail.hostname || null],
    ["Platform", detail.platform || "—"],
    ["Created", detail.created],
    ["Status", detail.status],
  ];
  return (
    <SectionCard title="Overview" divided={false}>
      <dl className="grid grid-cols-[minmax(110px,auto)_1fr] gap-x-4 gap-y-1.5 px-4 py-3 hig-body">
        {rows.map(([k, v]) =>
          v == null ? null : (
            <FragmentDD key={k} k={k} v={v} mono={k === "Image" || k === "Hostname"} />
          )
        )}
      </dl>
    </SectionCard>
  );
}

function CommandCard({ detail }: { detail: ContainerDetailType }) {
  const cards: { label: string; value: string }[] = [];
  if (detail.restart_policy) cards.push({ label: "Restart policy", value: detail.restart_policy });
  const cmd = [detail.entrypoint, detail.cmd].filter(Boolean).join(" ");
  if (cmd) cards.push({ label: "Command", value: `$ ${cmd}` });
  if (detail.working_dir) cards.push({ label: "Working dir", value: detail.working_dir });
  if (detail.user) cards.push({ label: "User", value: detail.user });

  return (
    <div className="grid gap-3 sm:grid-cols-2">
      {cards.map(({ label, value }) => (
        <div
          key={label}
          className="rounded-xl border border-black/[0.06] bg-white/70 p-3 dark:border-white/10 dark:bg-white/[0.04]"
        >
          <div className="hig-section-header">{label}</div>
          <div className="mt-1 truncate font-mono hig-body" title={value}>
            {value}
          </div>
        </div>
      ))}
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
    <SectionCard title="Resource usage" divided={false}>
      <dl className="grid grid-cols-[minmax(110px,auto)_1fr] gap-x-4 gap-y-1.5 px-4 py-3 hig-body">
        {rows.map(([k, v]) => (
          <FragmentDD key={k} k={k} v={v} mono />
        ))}
      </dl>
    </SectionCard>
  );
}

function FragmentDD({ k, v, mono }: { k: string; v: string; mono?: boolean }) {
  return (
    <>
      <dt className="text-muted-foreground">{k}</dt>
      <dd className={mono ? "truncate font-mono" : "truncate"} title={v}>
        {v}
      </dd>
    </>
  );
}

function LabelsCard({ detail }: { detail: ContainerDetailType }) {
  return (
    <SectionCard
      title="Labels"
      badge={<span className="hig-footnote text-muted-foreground tabular-nums">{detail.labels.length}</span>}
    >
      <div className="max-h-[420px] overflow-y-auto">
        {detail.labels.map((label, i) => (
          <div
            key={i}
            className="grid grid-cols-[minmax(0,40%)_minmax(0,60%)] gap-2 px-4 py-1.5 hig-footnote"
          >
            <span className="truncate font-mono text-muted-foreground" title={label.key}>
              {label.key}
            </span>
            <span className="break-all font-mono">{label.value}</span>
          </div>
        ))}
      </div>
    </SectionCard>
  );
}

function EnvironmentTab({ detail }: { detail: ContainerDetailType }) {
  if (detail.env_vars.length === 0) {
    return (
      <EmptyState
        icon={<KeyRound />}
        title="No environment variables"
        description="This container doesn't declare any environment variables."
      />
    );
  }
  const rows = detail.env_vars.map((raw, i) => ({ idx: i, ...parseEnvEntry(raw) }));
  return (
    <SectionCard
      title="Environment"
      badge={<span className="hig-footnote text-muted-foreground">{rows.length} variables</span>}
      actions={<span className="hig-footnote text-muted-foreground">Secrets are masked by default</span>}
    >
      <div className="max-h-[520px] overflow-y-auto">
        {rows.map((row) => (
          <EnvRow key={row.idx} row={row} />
        ))}
      </div>
    </SectionCard>
  );
}

function EnvRow({ row }: { row: ReturnType<typeof parseEnvEntry> & { idx: number } }) {
  const [revealed, setRevealed] = useState(false);
  const shown = row.isSecret && !revealed ? row.displayValue : row.rawValue;
  return (
    <div className="grid grid-cols-[minmax(140px,220px)_1fr_auto] items-center gap-x-4 px-4 py-2 hover:bg-[var(--glass-bg-hover)]">
      <div className="flex min-w-0 items-center gap-2">
        <span className="truncate font-mono hig-footnote text-muted-foreground" title={row.key}>
          {row.key}
        </span>
        {row.isSecret && (
          <span className="rounded bg-rose-500/15 px-1.5 py-0.5 text-[9px] font-semibold uppercase tracking-wider text-rose-500">
            Secret
          </span>
        )}
      </div>
      <div className="min-w-0 break-all font-mono hig-footnote">
        {shown || <span className="text-muted-foreground/60">(empty)</span>}
      </div>
      <div className="flex items-center gap-0.5">
        {row.isSecret && (
          <Tooltip label={revealed ? "Hide value" : "Reveal value"}>
            <Button
              variant="ghost"
              size="icon"
              className="h-7 w-7"
              onClick={() => setRevealed((v) => !v)}
              aria-label={revealed ? "Hide value" : "Reveal value"}
            >
              {revealed ? <EyeOff className="h-3.5 w-3.5" /> : <Eye className="h-3.5 w-3.5" />}
            </Button>
          </Tooltip>
        )}
        <CopyIconButton value={row.rawValue} label="Copy value" />
      </div>
    </div>
  );
}

function MountsTab({ detail }: { detail: ContainerDetailType }) {
  if (detail.mounts.length === 0) {
    return (
      <EmptyState
        icon={<HardDrive />}
        title="No mounts"
        description="This container has no volumes or bind mounts."
      />
    );
  }
  return (
    <SectionCard
      title="Mounts"
      badge={
        <span className="hig-footnote text-muted-foreground">
          {detail.mounts.length} {detail.mounts.length === 1 ? "mount" : "mounts"}
        </span>
      }
    >
      {detail.mounts.map((m, i) => (
        <div
          key={i}
          className="grid grid-cols-[1fr_auto_1fr_auto] items-center gap-3 px-4 py-3 hover:bg-[var(--glass-bg-hover)]"
        >
          <div className="min-w-0">
            <div className="hig-section-header">
              Host {m.mount_type === "volume" ? "volume" : "path"}
            </div>
            <div className="mt-0.5 break-all font-mono hig-footnote">{m.source}</div>
          </div>
          <ArrowRight className="h-3.5 w-3.5 text-muted-foreground/50" aria-hidden />
          <div className="min-w-0">
            <div className="hig-section-header">Container</div>
            <div className="mt-0.5 break-all font-mono hig-footnote">{m.destination}</div>
          </div>
          <div className="flex flex-wrap justify-end gap-1">
            <MountChip label={m.mount_type} />
            {m.mode && <MountChip label={m.mode} />}
          </div>
        </div>
      ))}
    </SectionCard>
  );
}

function MountChip({ label }: { label: string }) {
  return (
    <span className="inline-flex items-center rounded bg-black/5 px-1.5 py-0.5 font-mono text-[10.5px] text-foreground/70 dark:bg-white/10">
      {label}
    </span>
  );
}

function NetworkTab({ detail }: { detail: ContainerDetailType }) {
  if (detail.networks.length === 0) {
    return (
      <EmptyState
        icon={<NetworkIcon />}
        title="Not attached to a network"
        description="This container doesn't belong to any Apple Container network."
      />
    );
  }
  return (
    <div className="flex flex-col gap-3">
      {detail.networks.map((net, i) => {
        const rows: [string, string | null][] = [
          ["Hostname", net.hostname || null],
          ["IPv4", net.ip_address || "—"],
          ["Gateway", net.gateway || null],
          ["MAC", net.mac_address || null],
        ];
        return (
          <SectionCard key={i} title={net.name} divided={false}>
            <dl className="grid grid-cols-[minmax(110px,auto)_1fr] gap-x-4 gap-y-1.5 px-4 py-3 hig-body">
              {rows.map(([k, v]) => (v == null ? null : <FragmentDD key={k} k={k} v={v} mono />))}
            </dl>
          </SectionCard>
        );
      })}
    </div>
  );
}

function RawTab({ detail }: { detail: ContainerDetailType }) {
  const [copied, setCopied] = useState(false);
  if (!detail.raw_json) {
    return (
      <EmptyState
        icon={<Code2 />}
        title="No raw JSON available"
        description="Inspect output is not available for this container."
      />
    );
  }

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
    <SectionCard
      title="Raw JSON"
      actions={
        <Button variant="ghost" size="sm" onClick={handleCopy} className="h-7">
          {copied ? "Copied" : "Copy"}
        </Button>
      }
    >
      <pre className="max-h-[640px] overflow-auto whitespace-pre-wrap break-all bg-black/85 p-4 font-mono text-[11px] leading-relaxed text-zinc-200">
        {detail.raw_json}
      </pre>
    </SectionCard>
  );
}

function CopyIconButton({ value, label }: { value: string; label: string }) {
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
    <Tooltip label={label}>
      <button
        type="button"
        onClick={handle}
        aria-label={label}
        className="hig-focus-ring hig-hover-transition inline-flex h-5 w-5 items-center justify-center rounded text-muted-foreground hover:bg-[var(--glass-bg-hover)] hover:text-foreground"
      >
        <Copy className={copied ? "h-3 w-3 text-primary" : "h-3 w-3"} />
      </button>
    </Tooltip>
  );
}
