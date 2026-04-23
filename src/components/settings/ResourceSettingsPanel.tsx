import { useState, useEffect } from "react";
import { Button } from "@/components/ui/button";
import { Badge } from "@/components/ui/badge";
import { Loader2 } from "lucide-react";
import { CpuSlider, MemorySlider } from "@/components/ui/resource-slider";
import { PageHeader } from "@/components/ui/page-header";
import { FormSection } from "@/components/ui/form-section";
import { useResourceSettings, useHostInfo, useApplyResourceSettings } from "@/hooks/useResourceSettings";
import { useSystemStatus } from "@/hooks/useSystemStatus";

export function ResourceSettingsPanel() {
  const { data: settings, isLoading: settingsLoading, error: settingsError } = useResourceSettings();
  const { data: hostInfo } = useHostInfo();
  const { data: status } = useSystemStatus();
  const applyMutation = useApplyResourceSettings();

  const [containerCpus, setContainerCpus] = useState("");
  const [containerMemory, setContainerMemory] = useState("");
  const [buildCpus, setBuildCpus] = useState("");
  const [buildMemory, setBuildMemory] = useState("");

  useEffect(() => {
    if (settings) {
      setContainerCpus(settings.container_cpus);
      setContainerMemory(settings.container_memory);
      setBuildCpus(settings.build_cpus);
      setBuildMemory(settings.build_memory);
    }
  }, [settings]);

  const hasChanges =
    settings &&
    (containerCpus !== settings.container_cpus ||
      containerMemory !== settings.container_memory ||
      buildCpus !== settings.build_cpus ||
      buildMemory !== settings.build_memory);

  const handleApply = () => {
    applyMutation.mutate({
      containerCpus,
      containerMemory,
      buildCpus,
      buildMemory,
    });
  };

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

      <FormSection
        title="Container Defaults"
        description="Default resource limits for running containers."
      >
        <CpuSlider value={containerCpus} onChange={setContainerCpus} maxCpus={maxCpus} />
        <MemorySlider value={containerMemory} onChange={setContainerMemory} maxMemoryGiB={maxMemoryGib} />
      </FormSection>

      <FormSection
        title="Builder Defaults"
        description="Default resource limits for building images."
      >
        <CpuSlider value={buildCpus} onChange={setBuildCpus} maxCpus={maxCpus} />
        <MemorySlider value={buildMemory} onChange={setBuildMemory} maxMemoryGiB={maxMemoryGib} />
      </FormSection>

      <div className="space-y-2">
        <Button
          onClick={handleApply}
          disabled={!hasChanges || applyMutation.isPending}
          className="w-full"
        >
          {applyMutation.isPending ? (
            <>
              <Loader2 className="mr-2 h-4 w-4 animate-spin" />
              Applying...
            </>
          ) : (
            "Apply Settings"
          )}
        </Button>

        {applyMutation.isError && (
          <p className="text-center text-xs text-destructive">
            {applyMutation.error?.message ?? "Failed to apply settings"}
          </p>
        )}

        {applyMutation.isSuccess && (
          <p className="text-center text-xs text-green-600">
            Settings applied successfully
          </p>
        )}
      </div>
    </div>
  );
}
