import { Loader2 } from "lucide-react";
import { useContainerVersion } from "@/hooks/useContainerVersion";
import { PageHeader } from "@/components/ui/page-header";
import { FormSection } from "@/components/ui/form-section";
import { FormRow } from "@/components/ui/form-row";

export function UpdatePanel() {
  const { data: version, isLoading, error } = useContainerVersion();

  if (isLoading) {
    return (
      <div className="mx-auto flex max-w-lg items-center justify-center py-12">
        <Loader2 className="h-6 w-6 animate-spin text-muted-foreground" />
      </div>
    );
  }

  return (
    <div className="mx-auto flex max-w-lg flex-col gap-5">
      <PageHeader title="Update" subtitle="Apple Container runtime and app versions" />

      <FormSection
        title="Runtime version"
        description="The Apple Container CLI resolved from /opt/homebrew/bin or /usr/local/bin."
      >
        <FormRow label="Installed version" layout="inline">
          {error ? (
            <span className="hig-footnote text-destructive">Failed to read version</span>
          ) : (
            <span className="font-mono tabular-nums hig-body">{version?.version ?? "—"}</span>
          )}
        </FormRow>
      </FormSection>
    </div>
  );
}
