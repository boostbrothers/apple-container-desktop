import { useState, useEffect } from "react";
import { Badge } from "@/components/ui/badge";
import { PageHeader } from "@/components/ui/page-header";
import { EmptyState } from "@/components/ui/empty-state";
import { KeyRound } from "lucide-react";
import { useEnvProfiles } from "../../hooks/useEnvStore";
import { GlobalProfileSelector } from "./GlobalProfileSelector";
import { GlobalEnvVarTable } from "./GlobalEnvVarTable";
import { DotenvImport } from "./DotenvImport";
import { GlobalInfisicalConfig } from "./GlobalInfisicalConfig";

export function EnvironmentPage() {
  const { data: profiles, isLoading } = useEnvProfiles();
  const [activeProfileId, setActiveProfileId] = useState<string>("");

  // Set default profile on first load
  useEffect(() => {
    if (profiles && profiles.length > 0 && !activeProfileId) {
      setActiveProfileId(profiles[0].id);
    }
  }, [profiles, activeProfileId]);

  if (isLoading) {
    return <p className="hig-callout text-muted-foreground">Loading…</p>;
  }

  if (!profiles || profiles.length === 0) {
    return (
      <EmptyState
        icon={<KeyRound />}
        title="No environment profiles"
        description="Create a profile to manage shared environment variables and Infisical integrations."
      />
    );
  }

  const activeProfile = profiles.find((p) => p.id === activeProfileId);
  if (!activeProfile) return null;

  const envCount = activeProfile.env_vars.filter((v) => !v.secret && v.enabled).length;
  const secretCount = activeProfile.env_vars.filter((v) => v.secret && v.enabled).length;
  const conflictCount = (() => {
    const keyCounts = new Map<string, number>();
    for (const v of activeProfile.env_vars) {
      keyCounts.set(v.key, (keyCounts.get(v.key) || 0) + 1);
    }
    return [...keyCounts.values()].filter((c) => c > 1).length;
  })();

  const subtitle = [
    `${envCount} env vars`,
    secretCount > 0 && `${secretCount} secrets`,
  ]
    .filter(Boolean)
    .join(" · ");

  return (
    <div className="mx-auto max-w-2xl flex flex-col gap-4">
      <PageHeader
        title="Environment"
        subtitle={subtitle}
        actions={
          <>
            {conflictCount > 0 && (
              <Badge variant="outline" className="hig-footnote bg-amber-500/10 text-amber-500 border-amber-500/20">
                {conflictCount} conflicts
              </Badge>
            )}
            <DotenvImport profileId={activeProfile.id} />
          </>
        }
      />
      <GlobalProfileSelector
        profiles={profiles}
        activeProfileId={activeProfileId}
        onProfileChange={setActiveProfileId}
      />
      <GlobalEnvVarTable profile={activeProfile} />
      <GlobalInfisicalConfig profileId={activeProfile.id} config={activeProfile.infisical_config} />
    </div>
  );
}
