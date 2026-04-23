import { HardDrive, Sparkles } from "lucide-react";
import { useVolumes, usePruneVolumes } from "../../hooks/useVolumes";
import { VolumeRow } from "./VolumeRow";
import { VolumeCreate } from "./VolumeCreate";
import { PageHeader } from "@/components/ui/page-header";
import { SectionCard } from "@/components/ui/section-card";
import { EmptyState } from "@/components/ui/empty-state";
import { OverflowMenu } from "@/components/ui/overflow-menu";

export function VolumeList() {
  const { data: volumes, isLoading, error } = useVolumes();
  const prune = usePruneVolumes();

  const subtitle = volumes ? `${volumes.length} volumes` : undefined;

  return (
    <div className="flex flex-col gap-5">
      <PageHeader
        title="Volumes"
        subtitle={subtitle}
        actions={
          <OverflowMenu
            items={[
              {
                label: prune.isPending ? "Pruning…" : "Prune unused",
                icon: <Sparkles />,
                destructive: true,
                disabled: prune.isPending,
                onSelect: () => prune.mutate(),
              },
            ]}
          />
        }
      />

      <VolumeCreate />

      {isLoading && <p className="hig-callout text-muted-foreground">Loading…</p>}
      {error && <p className="hig-callout text-destructive">Failed to load volumes.</p>}

      {volumes && volumes.length > 0 && (
        <SectionCard>
          {volumes.map((volume) => (
            <VolumeRow key={volume.name} volume={volume} compact />
          ))}
        </SectionCard>
      )}

      {volumes && volumes.length === 0 && !isLoading && (
        <EmptyState
          icon={<HardDrive />}
          title="No volumes yet"
          description="Create a named volume above to persist container data across restarts."
        />
      )}
    </div>
  );
}
