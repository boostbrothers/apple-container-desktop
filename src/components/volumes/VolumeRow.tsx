import { Trash2 } from "lucide-react";
import { ListRow } from "@/components/ui/list-row";
import { Badge } from "@/components/ui/badge";
import { OverflowMenu } from "@/components/ui/overflow-menu";
import type { Volume } from "../../types";
import { useRemoveVolume } from "../../hooks/useVolumes";

interface VolumeRowProps {
  volume: Volume;
  compact?: boolean;
}

export function VolumeRow({ volume, compact }: VolumeRowProps) {
  const remove = useRemoveVolume();

  return (
    <ListRow
      compact={compact}
      title={volume.name}
      badges={<Badge variant="outline" className="text-[10px]">{volume.driver}</Badge>}
      meta={
        <>
          {volume.format && <span>{volume.format}</span>}
          {volume.size && <span>{volume.size}</span>}
          <span className="truncate font-mono">{volume.source}</span>
        </>
      }
      actions={
        <OverflowMenu
          items={[
            {
              label: "Remove",
              icon: <Trash2 />,
              destructive: true,
              disabled: remove.isPending,
              onSelect: () => remove.mutate(volume.name),
            },
          ]}
        />
      }
    />
  );
}
