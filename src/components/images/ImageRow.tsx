import { Trash2 } from "lucide-react";
import { ListRow } from "@/components/ui/list-row";
import { StatusBadge } from "@/components/ui/status-badge";
import { OverflowMenu } from "@/components/ui/overflow-menu";
import type { Image } from "../../types";
import { useRemoveImage } from "../../hooks/useImages";

interface ImageRowProps {
  image: Image;
  compact?: boolean;
}

export function ImageRow({ image, compact }: ImageRowProps) {
  const remove = useRemoveImage();

  return (
    <ListRow
      compact={compact}
      title={
        <span className="font-mono">
          {image.repository}
          <span className="text-muted-foreground">:{image.tag}</span>
        </span>
      }
      badges={image.in_use ? <StatusBadge variant="info">In use</StatusBadge> : null}
      meta={
        <>
          <span>{image.size}</span>
          <span className="font-mono">{image.id.slice(0, 12)}</span>
        </>
      }
      actions={
        <OverflowMenu
          items={[
            {
              label: "Remove",
              icon: <Trash2 />,
              destructive: true,
              disabled: remove.isPending || image.in_use,
              onSelect: () => remove.mutate(image.id),
            },
          ]}
        />
      }
    />
  );
}
