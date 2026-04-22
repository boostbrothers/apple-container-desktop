import { Trash2 } from "lucide-react";
import { ListRow } from "@/components/ui/list-row";
import { Badge } from "@/components/ui/badge";
import { OverflowMenu } from "@/components/ui/overflow-menu";
import type { Network } from "../../types";
import { useRemoveNetwork } from "../../hooks/useNetworks";

interface NetworkRowProps {
  network: Network;
  compact?: boolean;
}

const DEFAULT_NETWORKS = ["bridge", "host", "none"];

export function NetworkRow({ network, compact }: NetworkRowProps) {
  const remove = useRemoveNetwork();
  const isDefault = DEFAULT_NETWORKS.includes(network.name);

  return (
    <ListRow
      compact={compact}
      title={network.name}
      badges={
        <>
          <Badge variant="outline" className="text-[10px]">{network.driver}</Badge>
          {network.internal && <Badge variant="secondary" className="text-[10px]">Internal</Badge>}
          {network.ipv6 && <Badge variant="secondary" className="text-[10px]">IPv6</Badge>}
          {isDefault && <Badge variant="secondary" className="text-[10px]">Default</Badge>}
        </>
      }
      meta={
        <>
          <span>{network.scope}</span>
          <span className="font-mono">{network.id.slice(0, 12)}</span>
        </>
      }
      actions={
        <OverflowMenu
          items={[
            {
              label: "Remove",
              icon: <Trash2 />,
              destructive: true,
              disabled: remove.isPending || isDefault,
              onSelect: () => remove.mutate(network.id),
            },
          ]}
        />
      }
    />
  );
}
