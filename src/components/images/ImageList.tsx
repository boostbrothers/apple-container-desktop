import { Layers, Sparkles } from "lucide-react";
import { useImages, usePruneImages } from "../../hooks/useImages";
import { ImageRow } from "./ImageRow";
import { ImagePull } from "./ImagePull";
import { PageHeader } from "@/components/ui/page-header";
import { SectionCard } from "@/components/ui/section-card";
import { EmptyState } from "@/components/ui/empty-state";
import { OverflowMenu } from "@/components/ui/overflow-menu";

function parseSizeGB(size: string): number {
  const match = size.match(/([\d.]+)(GB|MB|KB)/);
  if (!match) return 0;
  const v = parseFloat(match[1]);
  if (match[2] === "GB") return v;
  if (match[2] === "MB") return v / 1024;
  return v / 1_048_576;
}

export function ImageList() {
  const { data: images, isLoading, error } = useImages();
  const prune = usePruneImages();

  const totalGB = images?.reduce((sum, img) => sum + parseSizeGB(img.size), 0) ?? 0;
  const unusedCount = images?.filter((img) => !img.in_use).length ?? 0;

  const subtitle = images
    ? `${images.length} images · ${totalGB.toFixed(2)} GB · ${unusedCount} unused`
    : undefined;

  return (
    <div className="flex flex-col gap-5">
      <PageHeader
        title="Images"
        subtitle={subtitle}
        actions={
          <OverflowMenu
            items={[
              {
                label: prune.isPending ? "Pruning…" : "Prune unused",
                icon: <Sparkles />,
                destructive: true,
                disabled: prune.isPending || unusedCount === 0,
                onSelect: () => prune.mutate(),
              },
            ]}
          />
        }
      />

      <ImagePull />

      {isLoading && <p className="hig-callout text-muted-foreground">Loading…</p>}
      {error && <p className="hig-callout text-destructive">Failed to load images.</p>}

      {images && images.length > 0 && (
        <SectionCard>
          {images.map((image) => (
            <ImageRow key={image.id} image={image} compact />
          ))}
        </SectionCard>
      )}

      {images && images.length === 0 && !isLoading && (
        <EmptyState
          icon={<Layers />}
          title="No images yet"
          description="Pull an image above, or run a container — the first pull will populate this list."
        />
      )}
    </div>
  );
}
