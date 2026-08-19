import { Badge } from "@/components/ui/badge";
import { Loader2 } from "lucide-react";
import { CpuSlider, MemorySlider } from "@/components/ui/resource-slider";
import { PageHeader } from "@/components/ui/page-header";
import { FormSection } from "@/components/ui/form-section";
import { useResourceSettings, useHostInfo } from "@/hooks/useResourceSettings";
import { useSystemStatus } from "@/hooks/useSystemStatus";

export function ResourceSettingsPanel() {
  const { data: settings, isLoading: settingsLoading, error: settingsError } = useResourceSettings();
  const { data: hostInfo } = useHostInfo();
  const { data: status } = useSystemStatus();

  const noop = () => {};

  const maxCpus = hostInfo?.cpus ?? 16;
  const maxMemoryGib = hostInfo ? Math.floor(hostInfo.memory_gib) : 64;

  if (settingsLoading) {
    return (
      <div className="flex h-full items-center justify-center">
        <Loader2 className="h-6 w-6 animate-spin text-muted-foreground" />
      </div>
    );
  }

  if (settingsError) {
    return (
      <div className="flex h-full items-center justify-center text-sm text-muted-foreground">
        Failed to load resource settings.
      </div>
    );
  }

  return (
    <div className="mx-auto max-w-lg space-y-6">
      <PageHeader
        title="Resources"
        subtitle={`Host: ${maxCpus} CPUs, ${maxMemoryGib} GiB memory`}
        actions={
          <Badge variant={status?.running ? "default" : "secondary"}>
            {status?.running ? "Running" : "Stopped"}
          </Badge>
        }
      />

      {/* Apple Container 1.0.0 removed `system property set`, so these values are
          read-only until the CLI offers a replacement. */}
      <div inert>
        <div className="space-y-6 opacity-60">
          <FormSection
            title="Container Defaults"
            description="Default resource limits for running containers."
          >
            <CpuSlider value={settings?.container_cpus ?? ""} onChange={noop} maxCpus={maxCpus} />
            <MemorySlider
              value={settings?.container_memory ?? ""}
              onChange={noop}
              maxMemoryGiB={maxMemoryGib}
            />
          </FormSection>

          <FormSection
            title="Builder Defaults"
            description="Default resource limits for building images."
          >
            <CpuSlider value={settings?.build_cpus ?? ""} onChange={noop} maxCpus={maxCpus} />
            <MemorySlider
              value={settings?.build_memory ?? ""}
              onChange={noop}
              maxMemoryGiB={maxMemoryGib}
            />
          </FormSection>
        </div>
      </div>

      <p className="hig-footnote text-muted-foreground">
        Apple Container 1.0.0 removed <code>container system property set</code>, so these
        defaults are read-only. Change them with the Apple Container CLI.
      </p>

    </div>
  );
}
