import { Network as NetworkIcon, Sparkles } from "lucide-react";
import { useNetworks, usePruneNetworks } from "../../hooks/useNetworks";
import { NetworkRow } from "./NetworkRow";
import { NetworkCreate } from "./NetworkCreate";
import { PageHeader } from "@/components/ui/page-header";
import { SectionCard } from "@/components/ui/section-card";
import { EmptyState } from "@/components/ui/empty-state";
import { OverflowMenu } from "@/components/ui/overflow-menu";

export function NetworkList() {
  const { data: networks, isLoading, error } = useNetworks();
  const prune = usePruneNetworks();

  const subtitle = networks ? `${networks.length} networks` : undefined;

  return (
    <div className="flex flex-col gap-5">
      <PageHeader
        title="Networks"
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

      <NetworkCreate />

      {isLoading && <p className="hig-callout text-muted-foreground">Loading…</p>}
      {error && <p className="hig-callout text-destructive">Failed to load networks.</p>}

      {networks && networks.length > 0 && (
        <SectionCard>
          {networks.map((network) => (
            <NetworkRow key={network.id} network={network} compact />
          ))}
        </SectionCard>
      )}

      {networks && networks.length === 0 && !isLoading && (
        <EmptyState
          icon={<NetworkIcon />}
          title="No networks yet"
          description="Default networks (bridge / host / none) are managed by Apple Container."
        />
      )}
    </div>
  );
}
