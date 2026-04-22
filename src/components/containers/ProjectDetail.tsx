import { useState, useEffect } from "react";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Badge } from "@/components/ui/badge";
import {
  ArrowLeft,
  Plus,
  Trash2,
  Save,
  Loader2,
  Bug,
  Play,
  Square,
  RotateCw,
  Copy,
  SquareTerminal,
  Image as ImageIcon,
  Network,
  Terminal,
  HardDrive,
  Eye,
  FolderOpen,
  ChevronDown,
  Layers,
  Upload,
  Download,
  Globe,
  ExternalLink,
  Cpu,
  Tag,
} from "lucide-react";
import { listen } from "@tauri-apps/api/event";
import { open, save } from "@tauri-apps/plugin-dialog";
import { revealItemInDir } from "@tauri-apps/plugin-opener";
import type { Project, VolumeMount, Service, ProjectNetwork, NamedVolume, ProjectEnvBinding } from "../../types";
import {
  useUpdateProject,
  useProjectAction,
  useOpenTerminalExec,
  useAddService,
  useUpdateService,
  useRemoveService,
  useImportCompose,
  useExportCompose,
} from "../../hooks/useProjects";
import { useNetworks, useCreateNetwork } from "../../hooks/useNetworks";
import { useVolumes } from "../../hooks/useVolumes";
import { useDnsList } from "../../hooks/useDns";
import { EnvironmentTab } from "../env/EnvironmentTab";
import { EnvBindingSelector } from "../environment/EnvBindingSelector";
import { CpuSlider, MemorySlider } from "@/components/ui/resource-slider";
import { useHostInfo } from "@/hooks/useResourceSettings";

interface ProjectDetailProps {
  project: Project;
  onBack: () => void;
}

export function ProjectDetail({ project, onBack }: ProjectDetailProps) {
  const updateProject = useUpdateProject();
  const action = useProjectAction();
  const openTerminal = useOpenTerminalExec();
  const { data: networkList = [] } = useNetworks();
  const { data: volumeList = [] } = useVolumes();
  const { data: dnsList } = useDnsList();
  const createNetwork = useCreateNetwork();
  const addServiceMut = useAddService();
  const updateServiceMut = useUpdateService();
  const removeServiceMut = useRemoveService();
  const importComposeMut = useImportCompose();
  const exportComposeMut = useExportCompose();
  // Default to the first service (typically "default"). Services are the
  // primary unit of configuration; there's no longer a separate project-level
  // tab with inheritable defaults.
  const defaultServiceId = project.services[0]?.id || "";
  const [activeTab, setActiveTab] = useState<string>(defaultServiceId);

  const [dotenvPath, setDotenvPath] = useState(project.dotenv_path || "");
  const [envCommand, setEnvCommand] = useState(project.env_command || "");
  const [dnsDomain, setDnsDomain] = useState(project.dns_domain || "");
  const [dnsHostname, setDnsHostname] = useState(project.dns_hostname || "");
  const [hasChanges, setHasChanges] = useState(false);
  const [logs, setLogs] = useState<string[]>([]);
  const [isRunning, setIsRunning] = useState(false);

  // Project-wide shared resources (not inherited — explicit shared state).
  const [initCommands, setInitCommands] = useState<string[]>(
    project.init_commands.length > 0 ? project.init_commands : [""]
  );
  const [projectNetworks, setProjectNetworks] = useState<ProjectNetwork[]>(project.project_networks || []);
  const [namedVolumes, setNamedVolumes] = useState<NamedVolume[]>(project.named_volumes || []);

  // Track changes to project-wide settings only. Per-service settings are
  // saved through their own ServiceTabContent.
  useEffect(() => {
    const changed =
      dotenvPath !== (project.dotenv_path || "") ||
      envCommand !== (project.env_command || "") ||
      dnsDomain !== (project.dns_domain || "") ||
      dnsHostname !== (project.dns_hostname || "") ||
      JSON.stringify(initCommands.filter(Boolean)) !== JSON.stringify(project.init_commands) ||
      JSON.stringify(projectNetworks) !== JSON.stringify(project.project_networks || []) ||
      JSON.stringify(namedVolumes) !== JSON.stringify(project.named_volumes || []);
    setHasChanges(changed);
  }, [dotenvPath, envCommand, dnsDomain, dnsHostname, initCommands, projectNetworks, namedVolumes, project]);

  // Listen for logs
  useEffect(() => {
    const unlisten = listen<string>(
      `docker-project-log-${project.id}`,
      (event) => {
        if (event.payload === "[done]") {
          setIsRunning(false);
        } else {
          setLogs((prev) => [...prev.slice(-500), event.payload]);
        }
      }
    );
    return () => {
      unlisten.then((fn) => fn());
    };
  }, [project.id]);

  // Redirect to the first service if the active one was removed, or if
  // the stale "default" sentinel is still stored from an older build.
  useEffect(() => {
    const exists = project.services.some((s) => s.id === activeTab);
    if (!exists && project.services.length > 0) {
      setActiveTab(project.services[0].id);
    }
  }, [project.services, activeTab]);

  const buildSaveData = () => ({
    id: project.id,
    name: project.name,
    workspace_path: project.workspace_path,
    project_type: project.project_type,
    env_vars: project.env_vars,
    dotenv_path: dotenvPath || null,
    env_command: envCommand || null,
    // Inheritable runtime settings are configured per-service now. Preserve
    // whatever is on the project record for storage compatibility.
    remote_debug: project.remote_debug,
    debug_port: project.debug_port,
    dockerfile: project.dockerfile,
    ports: project.ports,
    startup_command: project.startup_command,
    active_profile: project.active_profile,
    profiles: project.profiles,
    infisical_config: project.infisical_config,
    env_binding: project.env_binding,
    dns_domain: dnsDomain || null,
    dns_hostname: dnsHostname || null,
    image: project.image,
    network: project.network,
    init_commands: initCommands.filter(Boolean),
    volumes: project.volumes,
    working_dir: project.working_dir,
    cpus: project.cpus,
    memory: project.memory,
    services: project.services,
    project_networks: projectNetworks.filter((n) => n.name.trim()),
    named_volumes: namedVolumes.filter((v) => v.name.trim()),
  });

  const handleSave = () => {
    updateProject.mutate(buildSaveData());
  };

  const handleAction = async (type: "up" | "stop" | "rebuild") => {
    // Auto-save pending changes before starting/rebuilding
    if ((type === "up" || type === "rebuild") && hasChanges) {
      try {
        await updateProject.mutateAsync(buildSaveData());
      } catch {
        return;
      }
    }
    if (type === "up" || type === "rebuild") {
      setIsRunning(true);
      setLogs([]);
    }
    action.mutate(
      { id: project.id, action: type },
      { onError: () => setIsRunning(false) }
    );
  };

  const typeLabel = "Dockerfile";

  const disabled = action.isPending || isRunning;

  // Rollup: services ratio + status summary for head area.
  const servicesRollup = (() => {
    if (project.services.length > 0) {
      const running = project.service_statuses.filter((s) => s.status === "running").length;
      return { running, total: project.services.length };
    }
    return { running: project.status === "running" ? 1 : 0, total: 1 };
  })();

  const composePath = `${project.workspace_path}/${project.dockerfile || "Dockerfile"}`;

  return (
    <div className="space-y-4">
      {/* Header -- sticky */}
      <div className="sticky -top-4 z-20 -mx-4 -mt-4 px-4 pt-4 pb-3 glass-panel border-b border-[var(--glass-border)]">
        <div className="flex items-center gap-3">
          <Button variant="ghost" size="icon" onClick={onBack} className="h-8 w-8">
            <ArrowLeft className="h-4 w-4" />
          </Button>
          <div className="flex-1 min-w-0">
            <div className="flex items-center gap-2">
              <h1 className="hig-title-2 truncate">{project.name}</h1>
              <Badge variant="outline" className="shrink-0 hig-footnote">
                {typeLabel}
              </Badge>
              {project.status === "running" && (
                <Badge
                  variant="default"
                  className="shrink-0 hig-footnote border border-[var(--status-running-border)] bg-[var(--status-running-bg)] text-[var(--status-running-text)]"
                >
                  Running
                </Badge>
              )}
              <span className="hidden shrink-0 items-center gap-1 hig-footnote text-muted-foreground md:flex">
                <span className="font-mono tabular-nums text-foreground">
                  {servicesRollup.running}/{servicesRollup.total}
                </span>
                <span>{servicesRollup.total === 1 ? "container" : "services"}</span>
                {project.profiles.length > 1 && (
                  <>
                    <span className="text-muted-foreground/40">·</span>
                    <span>profile <span className="text-foreground">{project.active_profile}</span></span>
                  </>
                )}
              </span>
            </div>
            <div className="mt-0.5 flex items-center gap-1 min-w-0">
              <span className="truncate font-mono hig-footnote text-muted-foreground" title={composePath}>
                {composePath}
              </span>
              <Button
                variant="ghost"
                size="icon"
                className="h-5 w-5 shrink-0"
                onClick={() => navigator.clipboard.writeText(project.workspace_path)}
                title="Copy path"
              >
                <Copy className="h-3 w-3" />
              </Button>
              <Button
                variant="ghost"
                size="icon"
                className="h-5 w-5 shrink-0"
                onClick={() => revealItemInDir(project.workspace_path)}
                title="Reveal in Finder"
              >
                <FolderOpen className="h-3 w-3" />
              </Button>
            </div>
          </div>
          <div className="flex gap-1 shrink-0">
            {project.status === "running" ? (
              <>
                <Button
                  size="sm"
                  variant={hasChanges ? "default" : "outline"}
                  onClick={() => handleAction("rebuild")}
                  disabled={disabled}
                >
                  {hasChanges ? (
                    <Save className="h-3.5 w-3.5 mr-1" />
                  ) : (
                    <RotateCw className="h-3.5 w-3.5 mr-1" />
                  )}
                  {hasChanges ? "Save & Rebuild" : "Rebuild"}
                </Button>
                <Button
                  size="sm"
                  variant="outline"
                  onClick={() => handleAction("stop")}
                  disabled={disabled}
                  title="Stop containers (network & volumes kept)"
                >
                  <Square className="h-3.5 w-3.5 mr-1" />
                  Stop
                </Button>
              </>
            ) : (
              <Button size="sm" onClick={() => handleAction("up")} disabled={disabled}>
                <Play className="h-3.5 w-3.5 mr-1" />
                Up all
              </Button>
            )}
          </div>
        </div>
      </div>

      {/* Service tab bar */}
      {project.services.length > 0 && (
        <div className="sticky top-[52px] z-10 -mx-4 px-4 py-1.5 glass-panel border-b border-[var(--glass-border)] flex items-center gap-1 overflow-x-auto">
          {project.services.map((svc) => {
            const svcStatus = project.service_statuses?.find((s) => s.service_id === svc.id);
            const statusVariant: "running" | "paused" | "stopped" =
              svcStatus?.status === "running"
                ? "running"
                : svcStatus?.status === "stopped"
                  ? "paused"
                  : "stopped";
            return (
              <button
                key={svc.id}
                role="tab"
                aria-selected={activeTab === svc.id}
                className={`hig-focus-ring hig-hover-transition flex shrink-0 items-center gap-1.5 rounded-md px-3 py-1 hig-body font-medium ${
                  activeTab === svc.id
                    ? "bg-primary text-primary-foreground"
                    : "text-muted-foreground hover:bg-[var(--glass-bg-hover)] hover:text-foreground"
                }`}
                onClick={() => setActiveTab(svc.id)}
                title={svc.is_default ? "Default service" : undefined}
              >
                <span
                  aria-hidden
                  className="h-1.5 w-1.5 rounded-full"
                  style={{
                    background:
                      statusVariant === "running"
                        ? "var(--status-running-text)"
                        : statusVariant === "paused"
                          ? "var(--status-paused-text)"
                          : "rgba(156,163,175,0.4)",
                    boxShadow:
                      statusVariant === "running" ? "var(--status-running-glow)" : undefined,
                  }}
                />
                {svc.name}
                {svc.is_default && (
                  <span
                    className={`rounded px-1 py-0.5 text-[9px] uppercase tracking-wide ${
                      activeTab === svc.id
                        ? "bg-primary-foreground/20 text-primary-foreground"
                        : "bg-[var(--glass-bg)] text-muted-foreground"
                    }`}
                  >
                    default
                  </span>
                )}
              </button>
            );
          })}
          <button
            className="hig-focus-ring hig-hover-transition shrink-0 rounded-md px-2 py-1 hig-body text-muted-foreground hover:bg-[var(--glass-bg-hover)] hover:text-foreground"
            onClick={() => {
              const id = crypto.randomUUID();
              addServiceMut.mutate({
                projectId: project.id,
                service: {
                  id,
                  name: `service-${project.services.length + 1}`,
                  is_default: false,
                  image: null, dockerfile: null, ports: [], volumes: null,
                  working_dir: null, startup_command: null, remote_debug: null,
                  debug_port: null, env_vars: [],
                  env_binding: { profile_id: null, select_all: true, selected_keys: [], excluded_keys: [] },
                  network: null, restart: null,
                  depends_on: [], cpus: null, memory: null,
                },
              });
              setActiveTab(id);
            }}
            disabled={addServiceMut.isPending}
            title="Add service"
          >
            <Plus className="h-3 w-3" />
          </button>

          {/* Compose import/export (right side of tab bar) */}
          <div className="ml-auto flex items-center gap-1 shrink-0">
            <Button
              variant="ghost"
              size="sm"
              className="h-7 text-xs"
              onClick={async () => {
                const filePath = await open({
                  filters: [{ name: "Compose", extensions: ["yml", "yaml"] }],
                });
                if (filePath) {
                  importComposeMut.mutate({ projectId: project.id, filePath: filePath as string });
                }
              }}
              disabled={importComposeMut.isPending}
              title="Import docker-compose.yml"
            >
              <Upload className="h-3 w-3 mr-1" /> Import
            </Button>
            {project.services.length > 0 && (
              <Button
                variant="ghost"
                size="sm"
                className="h-7 text-xs"
                onClick={async () => {
                  const filePath = await save({
                    defaultPath: "docker-compose.yml",
                    filters: [{ name: "Compose", extensions: ["yml", "yaml"] }],
                  });
                  if (filePath) {
                    exportComposeMut.mutate({ projectId: project.id, filePath });
                  }
                }}
                disabled={exportComposeMut.isPending}
                title="Export to docker-compose.yml"
              >
                <Download className="h-3 w-3 mr-1" /> Export
              </Button>
            )}
          </div>
        </div>
      )}

      {/* Config sections */}
      <div className="grid gap-4 [&>*]:min-w-0">
        {/* ─── Project-wide shared settings ────────────────────────────── */}
        {/* DNS Domain */}
        <div className="glass-panel rounded-lg p-4 space-y-3">
          <div className="flex items-center gap-2">
            <Globe className="h-4 w-4 text-muted-foreground" />
            <h3 className="text-sm font-semibold">DNS Domain</h3>
          </div>
          <div className="space-y-2">
            <div className="relative">
              <select
                value={dnsDomain}
                onChange={(e) => setDnsDomain(e.target.value)}
                className="w-full h-7 text-xs font-mono bg-transparent border border-[var(--glass-border)] rounded-md px-2 pr-7 appearance-none cursor-pointer hig-focus-ring"
              >
                <option value="">
                  {dnsList?.default_domain
                    ? `Default (${dnsList.default_domain})`
                    : "Default"}
                </option>
                {dnsList?.domains
                  .filter((d) => d !== dnsList.default_domain)
                  .map((d) => (
                    <option key={d} value={d}>
                      {d}
                    </option>
                  ))}
              </select>
              <ChevronDown className="absolute right-2 top-1/2 -translate-y-1/2 h-3 w-3 text-muted-foreground pointer-events-none" />
            </div>
            <Input
              placeholder="e.g. my-app"
              value={dnsHostname}
              onChange={(e) => setDnsHostname(e.target.value)}
              className="h-7 text-xs font-mono"
            />
            <p className="hig-footnote text-muted-foreground">
              {dnsHostname
                ? <>Access via <code className="hig-footnote">http://{dnsHostname}.{dnsDomain || dnsList?.default_domain || "container.local"}</code></>
                : "Set a hostname to access this project via DNS"}
            </p>
          </div>
        </div>

        {/* Project Networks (shared resources) */}
        <div className="glass-panel rounded-lg p-4 space-y-3">
          <div className="flex items-center justify-between">
            <div className="flex items-center gap-2">
              <Network className="h-4 w-4 text-muted-foreground" />
              <h3 className="text-sm font-semibold">Shared Networks</h3>
            </div>
            <Button
              variant="ghost"
              size="sm"
              className="h-6 text-xs"
              onClick={() =>
                setProjectNetworks([...projectNetworks, { name: "", driver: null }])
              }
            >
              <Plus className="h-3 w-3 mr-1" /> Add Network
            </Button>
          </div>
          <p className="hig-footnote text-muted-foreground">
            Networks created on project start. Services can attach via their own Network setting.
          </p>
          {projectNetworks.length === 0 && (
            <p className="hig-footnote text-muted-foreground">
              No shared networks defined.
            </p>
          )}
          {projectNetworks.map((net, i) => (
            <div key={i} className="flex items-center gap-2">
              <Input
                placeholder="Network name"
                value={net.name}
                onChange={(e) => {
                  const next = [...projectNetworks];
                  next[i] = { ...net, name: e.target.value };
                  setProjectNetworks(next);
                }}
                className="h-7 text-xs font-mono flex-1"
              />
              <select
                value={net.driver || "bridge"}
                onChange={(e) => {
                  const next = [...projectNetworks];
                  next[i] = { ...net, driver: e.target.value === "bridge" ? null : e.target.value };
                  setProjectNetworks(next);
                }}
                className="h-7 hig-footnote bg-transparent border border-[var(--glass-border)] rounded-md px-1 appearance-none cursor-pointer hig-focus-ring"
              >
                <option value="bridge">bridge</option>
                <option value="host">host</option>
              </select>
              <Button
                variant="ghost"
                size="icon"
                className="h-7 w-7 shrink-0"
                onClick={() => setProjectNetworks(projectNetworks.filter((_, j) => j !== i))}
              >
                <Trash2 className="h-3 w-3" />
              </Button>
            </div>
          ))}
        </div>

        {/* Initialize Commands */}
        <div className="glass-panel rounded-lg p-4 space-y-3">
          <div className="flex items-center justify-between">
            <div className="flex items-center gap-2">
              <Terminal className="h-4 w-4 text-muted-foreground" />
              <h3 className="text-sm font-semibold">Initialize Commands</h3>
            </div>
            <Button
              variant="ghost"
              size="sm"
              className="h-6 text-xs"
              onClick={() => setInitCommands([...initCommands, ""])}
            >
              <Plus className="h-3 w-3 mr-1" /> Add
            </Button>
          </div>
          <p className="hig-footnote text-muted-foreground">
            Commands run sequentially on the host before container start.
          </p>
          {initCommands.map((cmd, i) => (
            <div key={i} className="flex items-center gap-2">
              <span className="hig-footnote text-muted-foreground w-4 text-right shrink-0">
                {i + 1}.
              </span>
              <Input
                placeholder="e.g. npm install, make build"
                value={cmd}
                onChange={(e) => {
                  const next = [...initCommands];
                  next[i] = e.target.value;
                  setInitCommands(next);
                }}
                className="h-7 text-xs font-mono flex-1"
              />
              <Button
                variant="ghost"
                size="icon"
                className="h-7 w-7 shrink-0"
                onClick={() => setInitCommands(initCommands.filter((_, j) => j !== i))}
                disabled={initCommands.length <= 1}
              >
                <Trash2 className="h-3 w-3" />
              </Button>
            </div>
          ))}
        </div>

        {/* ─── Active service configuration ────────────────────────────── */}
        {project.services.find((s) => s.id === activeTab) ? (
          <ServiceTabContent
            project={project}
            serviceId={activeTab}
            onUpdate={(updated) => updateServiceMut.mutate({ projectId: project.id, service: updated })}
            onRemove={(serviceId) => {
              removeServiceMut.mutate({ projectId: project.id, serviceId });
              const next = project.services.find((s) => s.id !== serviceId);
              setActiveTab(next?.id || "");
            }}
            onOpenTerminal={(cid) => openTerminal.mutate(cid)}
            onCreateNetwork={(name, cb) => createNetwork.mutate({ name }, { onSuccess: cb })}
            networkList={networkList.map((n) => n.name)}
            volumeList={volumeList}
            namedVolumes={namedVolumes}
            onNamedVolumesChange={setNamedVolumes}
          />
        ) : (
          <div className="glass-panel rounded-lg p-4 text-center">
            <p className="text-xs text-muted-foreground">
              No service selected. Click <code className="font-mono">+</code> on the tab bar above to add one.
            </p>
          </div>
        )}

        {/* Save / Rebuild notice */}
        {hasChanges && project.status === "running" && (
          <div className="rounded-lg border border-amber-500/30 bg-amber-500/10 px-4 py-3 flex items-center justify-between gap-3">
            <p className="text-xs text-amber-200/90">
              Settings changed -- rebuild required to apply.
            </p>
            <Button
              size="sm"
              onClick={() => handleAction("rebuild")}
              disabled={disabled}
            >
              {disabled ? (
                <Loader2 className="h-3.5 w-3.5 animate-spin mr-1" />
              ) : (
                <Save className="h-3.5 w-3.5 mr-1" />
              )}
              Save & Rebuild
            </Button>
          </div>
        )}
        {hasChanges && project.status !== "running" && (
          <Button
            onClick={handleSave}
            disabled={updateProject.isPending}
            className="w-full"
          >
            {updateProject.isPending ? (
              <Loader2 className="h-4 w-4 animate-spin mr-1" />
            ) : (
              <Save className="h-4 w-4 mr-1" />
            )}
            Save Settings
          </Button>
        )}

        {/* Logs */}
        {(isRunning || logs.length > 0) && (
          <div className="glass-panel rounded-lg p-4 space-y-2">
            <div className="flex items-center justify-between">
              <h3 className="text-sm font-semibold">Build Log</h3>
              {isRunning && (
                <Loader2 className="h-3.5 w-3.5 animate-spin text-muted-foreground" />
              )}
            </div>
            <div className="rounded-md bg-black/40 p-2 max-h-64 overflow-y-auto font-mono hig-subheadline text-muted-foreground">
              {logs.map((line, i) => (
                <div key={i}>{line}</div>
              ))}
              {logs.length === 0 && isRunning && (
                <div className="text-muted-foreground/50">
                  Waiting for output...
                </div>
              )}
            </div>
          </div>
        )}

        {/* Container Info & Terminal */}
        {project.status === "running" && project.container_ids.length > 0 && (
          <div className="glass-panel rounded-lg p-4 space-y-3">
            <h3 className="text-sm font-semibold">Running Containers</h3>
            <div className="space-y-2">
              {project.container_ids.map((cid) => {
                const execCmd = `docker exec -it ${cid} /bin/sh`;
                return (
                  <div key={cid} className="space-y-1.5">
                    <div className="rounded-md bg-muted/20 px-3 py-2 flex items-center gap-2">
                      <div className="h-2 w-2 rounded-full bg-[var(--status-running-text)] shrink-0" />
                      <code className="hig-subheadline font-mono flex-1 truncate">{cid}</code>
                      <Button
                        variant="ghost"
                        size="icon"
                        className="h-6 w-6 shrink-0"
                        onClick={() => openTerminal.mutate(cid)}
                        disabled={openTerminal.isPending}
                        title="Open in external terminal"
                      >
                        <SquareTerminal className="h-3.5 w-3.5" />
                      </Button>
                    </div>
                    <div className="flex items-center gap-1.5 pl-4">
                      <code className="hig-footnote font-mono bg-black/30 px-2 py-1 rounded flex-1 truncate text-muted-foreground">
                        {execCmd}
                      </code>
                      <Button
                        variant="ghost"
                        size="icon"
                        className="h-6 w-6 shrink-0"
                        onClick={() => navigator.clipboard.writeText(execCmd)}
                        title="Copy command"
                      >
                        <Copy className="h-3 w-3" />
                      </Button>
                    </div>
                  </div>
                );
              })}
            </div>
            {openTerminal.isError && (
              <p className="hig-subheadline text-destructive">
                {openTerminal.error instanceof Error ? openTerminal.error.message : "Failed to open terminal. Check Settings > Terminal."}
              </p>
            )}
          </div>
        )}
      </div>
    </div>
  );
}

// ─── ServiceTabContent ──────────────────────────────────────────────────────

interface ServiceTabContentProps {
  project: Project;
  serviceId: string;
  onUpdate: (service: Service) => void;
  onRemove: (serviceId: string) => void;
  onOpenTerminal: (containerId: string) => void;
  onCreateNetwork: (name: string, cb: () => void) => void;
  networkList: string[];
  volumeList: { name: string }[];
  namedVolumes: NamedVolume[];
  onNamedVolumesChange: (volumes: NamedVolume[]) => void;
}

function ServiceTabContent({ project, serviceId, onUpdate, onRemove, onOpenTerminal, onCreateNetwork, networkList, volumeList, namedVolumes, onNamedVolumesChange }: ServiceTabContentProps) {
  const service = project.services.find((s) => s.id === serviceId);
  const svcStatus = project.service_statuses?.find((s) => s.service_id === serviceId);

  if (!service) return null;

  const [name, setName] = useState(service.name);
  const [imageSource, setImageSource] = useState<"dockerfile" | "image">(service.image ? "image" : "dockerfile");
  const [imageName, setImageName] = useState(service.image || "");
  const [dockerfile, setDockerfile] = useState(service.dockerfile || "");
  const [ports, setPorts] = useState<string[]>(service.ports.length > 0 ? service.ports : [""]);
  const [startupCmd, setStartupCmd] = useState(service.startup_command || "");
  const [network, setNetwork] = useState(service.network || "");
  const [restart, setRestart] = useState(service.restart || "no");
  const [dependsOn, setDependsOn] = useState<string[]>(service.depends_on || []);
  const [volumes, setVolumes] = useState<VolumeMount[]>(service.volumes || []);
  const [envVars, setEnvVars] = useState(service.env_vars);
  const [cpus, setCpus] = useState(service.cpus || "");
  const [memory, setMemory] = useState(service.memory || "");
  const [workingDir, setWorkingDir] = useState(service.working_dir || "");
  const [remoteDebug, setRemoteDebug] = useState<boolean>(service.remote_debug ?? false);
  const [debugPort, setDebugPort] = useState<number>(service.debug_port ?? 9229);
  const [envBinding, setEnvBinding] = useState<ProjectEnvBinding>(
    service.env_binding || {
      profile_id: null,
      select_all: true,
      selected_keys: [],
      excluded_keys: [],
    }
  );

  useEffect(() => {
    setName(service.name);
    setImageSource(service.image ? "image" : "dockerfile");
    setImageName(service.image || "");
    setDockerfile(service.dockerfile || "");
    setPorts(service.ports.length > 0 ? service.ports : [""]);
    setStartupCmd(service.startup_command || "");
    setNetwork(service.network || "");
    setRestart(service.restart || "no");
    setDependsOn(service.depends_on || []);
    setVolumes(service.volumes || []);
    setEnvVars(service.env_vars);
    setCpus(service.cpus || "");
    setMemory(service.memory || "");
    setWorkingDir(service.working_dir || "");
    setRemoteDebug(service.remote_debug ?? false);
    setDebugPort(service.debug_port ?? 9229);
    setEnvBinding(
      service.env_binding || {
        profile_id: null,
        select_all: true,
        selected_keys: [],
        excluded_keys: [],
      }
    );
  }, [service]);

  const handleSave = () => {
    onUpdate({
      ...service,
      name,
      image: imageSource === "image" ? imageName || null : null,
      dockerfile: imageSource === "dockerfile" ? dockerfile || null : null,
      ports: ports.filter(Boolean),
      startup_command: startupCmd || null,
      network: network || null,
      restart: restart === "no" ? null : restart,
      depends_on: dependsOn.filter(Boolean),
      volumes: volumes.length > 0 ? volumes : null,
      env_vars: envVars,
      cpus: cpus || null,
      memory: memory || null,
      working_dir: workingDir.trim() || null,
      remote_debug: remoteDebug,
      debug_port: debugPort,
      env_binding: envBinding,
    });
  };

  return (
    <>
      {/* Service Name */}
      <div className="glass-panel rounded-lg p-4 space-y-3">
        <div className="flex items-center justify-between">
          <div className="flex items-center gap-2">
            <Tag className="h-4 w-4 text-muted-foreground" />
            <h3 className="text-sm font-semibold">Service Name</h3>
          </div>
          {service.is_default && (
            <Badge variant="outline" className="text-[9px] uppercase tracking-wide">
              default
            </Badge>
          )}
        </div>
        <Input value={name} onChange={(e) => setName(e.target.value)} className="h-7 text-xs font-mono" />
        <p className="hig-footnote text-muted-foreground">
          {service.is_default
            ? "This is the project's default service. It cannot be removed, but the name is yours to change."
            : "This name is used as the container name."}
        </p>
      </div>

      {/* Dependencies */}
      {project.services.length > 1 && (
        <div className="glass-panel rounded-lg p-4 space-y-3">
          <h3 className="text-sm font-semibold">Depends On</h3>
          <p className="hig-footnote text-muted-foreground">
            Services that must start before this one.
          </p>
          <div className="flex flex-wrap gap-1.5">
            {project.services
              .filter((s) => s.id !== serviceId)
              .map((s) => {
                const isSelected = dependsOn.includes(s.name);
                return (
                  <button
                    key={s.id}
                    className={`px-2 py-0.5 rounded hig-footnote font-medium border transition-colors ${
                      isSelected
                        ? "bg-primary text-primary-foreground border-primary"
                        : "bg-muted/30 text-muted-foreground border-[var(--glass-border)] hover:border-primary/50"
                    }`}
                    onClick={() =>
                      setDependsOn(
                        isSelected
                          ? dependsOn.filter((d) => d !== s.name)
                          : [...dependsOn, s.name]
                      )
                    }
                  >
                    {s.name}
                  </button>
                );
              })}
          </div>
        </div>
      )}

      {/* Image Source */}
      <div className="glass-panel rounded-lg p-4 space-y-3">
        <div className="flex items-center gap-2">
          <ImageIcon className="h-4 w-4 text-muted-foreground" />
          <h3 className="text-sm font-semibold">Image Source</h3>
        </div>
        <div className="flex gap-1" role="tablist" aria-label="Image source">
          <button
            role="tab"
            aria-selected={imageSource === "dockerfile"}
            className={`hig-focus-ring hig-hover-transition flex-1 rounded border px-2 py-1 hig-body ${
              imageSource === "dockerfile"
                ? "border-primary bg-primary text-primary-foreground"
                : "border-[var(--glass-border)] bg-[var(--glass-bg)] text-muted-foreground hover:bg-[var(--glass-bg-hover)] hover:text-foreground"
            }`}
            onClick={() => setImageSource("dockerfile")}
          >
            Dockerfile
          </button>
          <button
            role="tab"
            aria-selected={imageSource === "image"}
            className={`hig-focus-ring hig-hover-transition flex-1 rounded border px-2 py-1 hig-body ${
              imageSource === "image"
                ? "border-primary bg-primary text-primary-foreground"
                : "border-[var(--glass-border)] bg-[var(--glass-bg)] text-muted-foreground hover:bg-[var(--glass-bg-hover)] hover:text-foreground"
            }`}
            onClick={() => setImageSource("image")}
          >
            Image
          </button>
        </div>
        {imageSource === "dockerfile" ? (
          <Input placeholder="Dockerfile (inherit from project)" value={dockerfile} onChange={(e) => setDockerfile(e.target.value)} className="h-7 text-xs font-mono" />
        ) : (
          <Input placeholder="e.g. postgres:16, redis:7-alpine" value={imageName} onChange={(e) => setImageName(e.target.value)} className="h-7 text-xs font-mono" />
        )}
      </div>

      {/* Network */}
      {(() => {
        const networkMissing = network !== "" && !networkList.includes(network);
        return (
          <div className={`glass-panel rounded-lg p-4 space-y-3 ${networkMissing ? "ring-1 ring-amber-500/50" : ""}`}>
            <div className="flex items-center gap-2">
              <Network className="h-4 w-4 text-muted-foreground" />
              <h3 className="text-sm font-semibold">Network</h3>
            </div>
            <div className="relative">
              <select
                value={networkList.includes(network) || network === "" ? network : "__missing__"}
                onChange={(e) => { if (e.target.value !== "__missing__") setNetwork(e.target.value); }}
                className={`w-full h-7 text-xs font-mono bg-transparent border rounded-md px-2 pr-7 appearance-none cursor-pointer hig-focus-ring ${
                  networkMissing ? "border-amber-500 text-amber-400" : "border-[var(--glass-border)]"
                }`}
              >
                <option value="">Inherit from project</option>
                {networkList.map((n) => <option key={n} value={n}>{n}</option>)}
                {networkMissing && (
                  <option value="__missing__" disabled className="text-amber-400">
                    {network} (not found)
                  </option>
                )}
              </select>
              <ChevronDown className="absolute right-2 top-1/2 -translate-y-1/2 h-3 w-3 text-muted-foreground pointer-events-none" />
            </div>
            {networkMissing && (
              <div className="flex items-center gap-2 rounded-md bg-amber-500/10 border border-amber-500/30 px-3 py-2">
                <p className="hig-footnote text-amber-200/90 flex-1">
                  Network <code className="font-mono font-semibold">{network}</code> does not exist. Create it or select another.
                </p>
                <Button
                  size="sm"
                  className="h-6 hig-footnote shrink-0 bg-amber-600 hover:bg-amber-500 text-white"
                  onClick={() => onCreateNetwork(network, () => {})}
                >
                  <Plus className="h-3 w-3 mr-1" /> Create
                </Button>
              </div>
            )}
          </div>
        );
      })()}

      {/* Ports */}
      <div className="glass-panel rounded-lg p-4 space-y-3">
        <div className="flex items-center justify-between">
          <h3 className="text-sm font-semibold">Ports</h3>
          <Button variant="ghost" size="sm" className="h-6 text-xs" onClick={() => setPorts([...ports, ""])}><Plus className="h-3 w-3 mr-1" /> Add</Button>
        </div>
        {ports.map((port, i) => (
          <div key={i} className="flex items-center gap-2">
            <Input placeholder="8080:8080" value={port} onChange={(e) => { const next = [...ports]; next[i] = e.target.value; setPorts(next); }} className="h-7 text-xs font-mono flex-1" />
            <Button variant="ghost" size="icon" className="h-7 w-7" onClick={() => setPorts(ports.filter((_, j) => j !== i))} disabled={ports.length <= 1}><Trash2 className="h-3 w-3" /></Button>
          </div>
        ))}
        <p className="hig-footnote text-muted-foreground">host:container (e.g. 3000:3000)</p>
      </div>

      {/* Volumes (shared + per-service mounts) */}
      <div className="glass-panel rounded-lg p-4 space-y-4">
        <div className="flex items-center gap-2">
          <HardDrive className="h-4 w-4 text-muted-foreground" />
          <h3 className="text-sm font-semibold">Volumes</h3>
        </div>

        {/* Shared Volumes — project-wide named volumes editable from any service tab. */}
        <div className="space-y-2">
          <div className="flex items-center justify-between">
            <h4 className="text-xs font-semibold">Shared Volumes</h4>
            <Button
              variant="ghost"
              size="sm"
              className="h-6 text-xs"
              onClick={() =>
                onNamedVolumesChange([...namedVolumes, { name: "", driver: null }])
              }
            >
              <Plus className="h-3 w-3 mr-1" /> Add
            </Button>
          </div>
          <p className="hig-footnote text-muted-foreground">
            Project-wide named volumes created on start. Visible from every service tab.
          </p>
          {namedVolumes.length === 0 && (
            <p className="hig-footnote text-muted-foreground">No shared volumes defined.</p>
          )}
          {namedVolumes.map((vol, i) => (
            <div key={i} className="flex items-center gap-2">
              <Input
                placeholder="Volume name"
                value={vol.name}
                onChange={(e) => {
                  const next = [...namedVolumes];
                  next[i] = { ...vol, name: e.target.value };
                  onNamedVolumesChange(next);
                }}
                className="h-7 text-xs font-mono flex-1"
              />
              <Button
                variant="ghost"
                size="icon"
                className="h-7 w-7 shrink-0"
                onClick={() => onNamedVolumesChange(namedVolumes.filter((_, j) => j !== i))}
              >
                <Trash2 className="h-3 w-3" />
              </Button>
            </div>
          ))}
        </div>

        <div className="border-t border-[var(--glass-border)]" />

        {/* Mounts — this service's mount points. */}
        <div className="space-y-2">
          <div className="flex items-center justify-between">
            <h4 className="text-xs font-semibold">Mounts</h4>
            <Button
              variant="ghost"
              size="sm"
              className="h-6 text-xs"
              onClick={() =>
                setVolumes([
                  ...volumes,
                  { mount_type: "bind", source: "", target: "", readonly: false },
                ])
              }
            >
              <Plus className="h-3 w-3 mr-1" /> Add
            </Button>
          </div>
          {volumes.length === 0 && (
            <p className="hig-footnote text-muted-foreground">No mounts configured for this service.</p>
          )}
          {volumes.map((vol, i) => (
            <div key={i} className="flex items-center gap-2">
              <select
                value={vol.mount_type}
                onChange={(e) => {
                  const next = [...volumes];
                  next[i] = { ...vol, mount_type: e.target.value as "bind" | "volume" };
                  setVolumes(next);
                }}
                className="h-7 hig-footnote bg-transparent border border-[var(--glass-border)] rounded-md px-1"
              >
                <option value="bind">Bind</option>
                <option value="volume">Volume</option>
              </select>
              {vol.mount_type === "volume" ? (
                <div className="flex-1 relative">
                  <select
                    value={vol.source}
                    onChange={(e) => {
                      const next = [...volumes];
                      next[i] = { ...vol, source: e.target.value };
                      setVolumes(next);
                    }}
                    className="w-full h-7 text-xs font-mono bg-transparent border border-[var(--glass-border)] rounded-md px-2 pr-7 appearance-none cursor-pointer hig-focus-ring"
                  >
                    <option value="">Select volume...</option>
                    {namedVolumes
                      .filter((v) => v.name.trim())
                      .map((v) => (
                        <option key={`shared-${v.name}`} value={v.name}>
                          {v.name} (shared)
                        </option>
                      ))}
                    {volumeList
                      .filter(
                        (v) => !namedVolumes.some((nv) => nv.name === v.name)
                      )
                      .map((v) => (
                        <option key={v.name} value={v.name}>
                          {v.name}
                        </option>
                      ))}
                  </select>
                  <ChevronDown className="absolute right-2 top-1/2 -translate-y-1/2 h-3 w-3 text-muted-foreground pointer-events-none" />
                </div>
              ) : (
                <Input
                  placeholder="source (host path)"
                  value={vol.source}
                  onChange={(e) => {
                    const next = [...volumes];
                    next[i] = { ...vol, source: e.target.value };
                    setVolumes(next);
                  }}
                  className="h-7 text-xs font-mono flex-1"
                />
              )}
              <span className="hig-footnote text-muted-foreground shrink-0">→</span>
              <Input
                placeholder="target (container path)"
                value={vol.target}
                onChange={(e) => {
                  const next = [...volumes];
                  next[i] = { ...vol, target: e.target.value };
                  setVolumes(next);
                }}
                className="h-7 text-xs font-mono flex-1"
              />
              <Button
                variant="ghost"
                size="icon"
                className="h-7 w-7"
                onClick={() => setVolumes(volumes.filter((_, j) => j !== i))}
              >
                <Trash2 className="h-3 w-3" />
              </Button>
            </div>
          ))}
        </div>
      </div>

      {/* Runtime */}
      <div className="glass-panel rounded-lg p-4 space-y-3">
        <div className="flex items-center gap-2">
          <Eye className="h-4 w-4 text-muted-foreground" />
          <h3 className="text-sm font-semibold">Runtime</h3>
        </div>

        <div className="space-y-1">
          <label className="text-sm">Working Directory</label>
          <Input
            placeholder="e.g. /app (empty = image default)"
            value={workingDir}
            onChange={(e) => setWorkingDir(e.target.value)}
            className="h-7 text-xs font-mono"
          />
          <p className="hig-footnote text-muted-foreground">
            Passed as <code>-w</code> to container run.
          </p>
        </div>

        <div className="border-t border-[var(--glass-border)]" />

        <label className="flex items-center justify-between">
          <div className="flex items-center gap-2">
            <Bug className="h-4 w-4 text-muted-foreground" />
            <div>
              <span className="text-sm">Remote Debug</span>
              <p className="hig-subheadline text-muted-foreground">
                Expose a debug port for remote debugging tools.
              </p>
            </div>
          </div>
          <button
            className={`relative h-5 w-9 rounded-full transition-colors ${
              remoteDebug ? "bg-primary" : "bg-muted"
            }`}
            onClick={() => setRemoteDebug(!remoteDebug)}
          >
            <span
              className={`absolute top-0.5 left-0.5 h-4 w-4 rounded-full bg-white transition-transform ${
                remoteDebug ? "translate-x-4" : ""
              }`}
            />
          </button>
        </label>
        {remoteDebug && (
          <div className="pl-6 flex items-center gap-2">
            <label className="text-xs text-muted-foreground">Port:</label>
            <Input
              type="number"
              value={debugPort}
              onChange={(e) => setDebugPort(parseInt(e.target.value) || 9229)}
              className="w-24 h-7 text-xs"
            />
          </div>
        )}
      </div>

      {/* Startup Command */}
      <div className="glass-panel rounded-lg p-4 space-y-3">
        <div className="flex items-center gap-2">
          <Terminal className="h-4 w-4 text-muted-foreground" />
          <h3 className="text-sm font-semibold">Startup Command</h3>
        </div>
        <Input placeholder="Override CMD" value={startupCmd} onChange={(e) => setStartupCmd(e.target.value)} className="h-7 text-xs font-mono" />
      </div>

      {/* Restart Policy */}
      <div className="glass-panel rounded-lg p-4 space-y-3">
        <div className="flex items-center gap-2">
          <RotateCw className="h-4 w-4 text-muted-foreground" />
          <h3 className="text-sm font-semibold">Restart Policy</h3>
        </div>
        <div className="relative">
          <select value={restart} onChange={(e) => setRestart(e.target.value)} className="w-full h-7 text-xs font-mono bg-transparent border border-[var(--glass-border)] rounded-md px-2 pr-7 appearance-none cursor-pointer hig-focus-ring">
            <option value="no">no (default)</option>
            <option value="always">always</option>
            <option value="on-failure">on-failure</option>
            <option value="unless-stopped">unless-stopped</option>
          </select>
          <ChevronDown className="absolute right-2 top-1/2 -translate-y-1/2 h-3 w-3 text-muted-foreground pointer-events-none" />
        </div>
        <p className="hig-footnote text-muted-foreground">Container restart behavior when it exits.</p>
      </div>

      {/* Resource Limits */}
      <ServiceResourceSliders cpus={cpus} setCpus={setCpus} memory={memory} setMemory={setMemory} />

      {/* Environment */}
      <div className="glass-panel rounded-lg p-4 space-y-4">
        <h3 className="text-sm font-semibold">Environment</h3>

        {/* Global profile binding */}
        <EnvBindingSelector
          binding={envBinding}
          onBindingChange={setEnvBinding}
          title="Global Profile"
          hint="Select a global profile to inject environment variables into this service's container."
        />

        <div className="border-t border-[var(--glass-border)]" />

        {/* Inline per-service env vars */}
        <div className="space-y-2">
          <div className="flex items-center justify-between">
            <h4 className="text-xs font-semibold">Inline Variables</h4>
            <Button
              variant="ghost"
              size="sm"
              className="h-6 text-xs"
              onClick={() =>
                setEnvVars([
                  ...envVars,
                  { key: "", value: "", source: "manual" as const, secret: false, profile: "default" },
                ])
              }
            >
              <Plus className="h-3 w-3 mr-1" /> Add
            </Button>
          </div>
          <p className="hig-footnote text-muted-foreground">
            Inline variables override matching keys from the global profile.
          </p>
          {envVars.length === 0 && (
            <p className="hig-footnote text-muted-foreground">No inline variables defined.</p>
          )}
          {envVars.map((v, i) => (
            <div key={i} className="flex items-center gap-2">
              <Input
                placeholder="KEY"
                value={v.key}
                onChange={(e) => {
                  const next = [...envVars];
                  next[i] = { ...v, key: e.target.value };
                  setEnvVars(next);
                }}
                className="h-7 text-xs font-mono flex-1"
              />
              <Input
                placeholder="value"
                value={v.value}
                onChange={(e) => {
                  const next = [...envVars];
                  next[i] = { ...v, value: e.target.value };
                  setEnvVars(next);
                }}
                className="h-7 text-xs font-mono flex-1"
              />
              <Button
                variant="ghost"
                size="icon"
                className="h-7 w-7"
                onClick={() => setEnvVars(envVars.filter((_, j) => j !== i))}
              >
                <Trash2 className="h-3 w-3" />
              </Button>
            </div>
          ))}
        </div>
      </div>

      {/* Container Info */}
      {svcStatus?.container_id && svcStatus.status === "running" && (
        <div className="glass-panel rounded-lg p-4 space-y-3">
          <h3 className="text-sm font-semibold">Running Container</h3>
          <div className="flex items-center gap-2 rounded bg-muted/20 px-3 py-2">
            <div className="h-2 w-2 rounded-full bg-[var(--status-running-text)]" />
            <code className="hig-subheadline font-mono flex-1 truncate">{svcStatus.container_id}</code>
            <Button variant="ghost" size="icon" className="h-6 w-6" onClick={() => onOpenTerminal(svcStatus.container_id!)}><SquareTerminal className="h-3.5 w-3.5" /></Button>
          </div>
        </div>
      )}

      {/* Actions */}
      <div className="flex gap-2">
        <Button size="sm" className="flex-1" onClick={handleSave}>
          <Save className="h-3.5 w-3.5 mr-1" /> Save Service
        </Button>
        <Button
          size="sm"
          variant="destructive"
          onClick={() => onRemove(serviceId)}
          disabled={service.is_default}
          title={service.is_default ? "The default service cannot be removed" : "Remove this service"}
        >
          <Trash2 className="h-3.5 w-3.5 mr-1" /> Remove
        </Button>
      </div>
    </>
  );
}

// ─── ServiceResourceSliders (shared between ServiceTabContent) ─────────────

function ServiceResourceSliders({ cpus, setCpus, memory, setMemory }: {
  cpus: string; setCpus: (v: string) => void;
  memory: string; setMemory: (v: string) => void;
}) {
  const { data: hostInfo } = useHostInfo();
  return (
    <div className="glass-panel rounded-lg p-4 space-y-3">
      <div className="flex items-center gap-2">
        <Cpu className="h-4 w-4 text-muted-foreground" />
        <h3 className="text-sm font-semibold">Resource Limits</h3>
      </div>
      <div className="grid grid-cols-2 gap-4">
        <CpuSlider value={cpus} onChange={setCpus} maxCpus={hostInfo?.cpus ?? 16} />
        <MemorySlider value={memory} onChange={setMemory} maxMemoryGiB={hostInfo ? Math.floor(hostInfo.memory_gib) : 64} />
      </div>
    </div>
  );
}
