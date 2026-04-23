import { useState, useEffect } from "react";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Loader2, CheckCircle, XCircle, RefreshCw, Shield } from "lucide-react";
import { FormSection } from "@/components/ui/form-section";
import { FormRow } from "@/components/ui/form-row";
import type { InfisicalConfig as InfisicalConfigType } from "../../types";
import { useCheckInfisicalInstalled } from "../../hooks/useEnvSecrets";
import {
  useConfigureProfileInfisical,
  useSyncProfileInfisical,
  useTestProfileInfisical,
} from "../../hooks/useEnvStore";

interface GlobalInfisicalConfigProps {
  profileId: string;
  config: InfisicalConfigType | null;
}

export function GlobalInfisicalConfig({ profileId, config }: GlobalInfisicalConfigProps) {
  const { data: isInstalled } = useCheckInfisicalInstalled();
  const configureInfisical = useConfigureProfileInfisical();
  const syncInfisical = useSyncProfileInfisical();
  const testConnection = useTestProfileInfisical();

  const [projectIdInput, setProjectIdInput] = useState(config?.project_id ?? "");
  const [environment, setEnvironment] = useState(config?.environment ?? "dev");
  const [secretPath, setSecretPath] = useState(config?.secret_path ?? "/");
  const [autoSync, setAutoSync] = useState(config?.auto_sync ?? false);
  const [token, setToken] = useState(config?.token ?? "");

  useEffect(() => {
    setProjectIdInput(config?.project_id ?? "");
    setEnvironment(config?.environment ?? "dev");
    setSecretPath(config?.secret_path ?? "/");
    setAutoSync(config?.auto_sync ?? false);
    setToken(config?.token ?? "");
  }, [config]);

  const buildConfig = (): InfisicalConfigType => ({
    project_id: projectIdInput,
    environment,
    secret_path: secretPath,
    auto_sync: autoSync,
    profile_mapping: {},
    token: token || null,
  });

  const handleSave = () => {
    configureInfisical.mutate({ profileId, config: buildConfig() });
  };

  const saveAndThen = (action: () => void) => {
    configureInfisical.mutate(
      { profileId, config: buildConfig() },
      { onSuccess: () => action() }
    );
  };

  const handleSync = () => saveAndThen(() => syncInfisical.mutate(profileId));
  const handleTest = () => saveAndThen(() => testConnection.mutate(profileId));

  if (isInstalled === false) {
    return (
      <FormSection
        title="Infisical"
        description="Sync secrets from an Infisical project into this profile."
      >
        <div className="flex items-start gap-2 rounded-md bg-[var(--status-info-bg)] px-3 py-2 hig-footnote text-[var(--status-info-text)]">
          <Shield className="mt-0.5 h-3.5 w-3.5 shrink-0" aria-hidden />
          <span>
            Infisical CLI not found. Install it (<code className="font-mono">brew install infisical/get-cli/infisical</code>)
            to enable secret syncing.
          </span>
        </div>
      </FormSection>
    );
  }

  const testIcon = testConnection.isPending ? (
    <Loader2 className="mr-1 h-3 w-3 animate-spin" />
  ) : testConnection.data === true ? (
    <CheckCircle className="mr-1 h-3 w-3 text-[var(--status-running-text)]" />
  ) : testConnection.data === false ? (
    <XCircle className="mr-1 h-3 w-3 text-destructive" />
  ) : null;

  return (
    <FormSection
      title="Infisical"
      description="Sync secrets from an Infisical project into this profile."
      aside={
        <div className="flex gap-1">
          <Button
            variant="outline"
            size="sm"
            onClick={handleTest}
            disabled={testConnection.isPending || !projectIdInput}
          >
            {testIcon}
            Test
          </Button>
          <Button
            variant="outline"
            size="sm"
            onClick={handleSync}
            disabled={syncInfisical.isPending || !projectIdInput}
          >
            {syncInfisical.isPending ? (
              <Loader2 className="mr-1 h-3 w-3 animate-spin" />
            ) : (
              <RefreshCw className="mr-1 h-3 w-3" />
            )}
            Sync now
          </Button>
        </div>
      }
    >
      <div className="grid grid-cols-1 gap-4 sm:grid-cols-2">
        <FormRow label="Project ID" htmlFor="infi-project">
          <Input
            id="infi-project"
            value={projectIdInput}
            onChange={(e) => setProjectIdInput(e.target.value)}
            className="font-mono"
            placeholder="Infisical project id"
          />
        </FormRow>
        <FormRow label="Environment" htmlFor="infi-env">
          <Input
            id="infi-env"
            value={environment}
            onChange={(e) => setEnvironment(e.target.value)}
            className="font-mono"
            placeholder="dev"
          />
        </FormRow>
        <FormRow label="Secret path" htmlFor="infi-path">
          <Input
            id="infi-path"
            value={secretPath}
            onChange={(e) => setSecretPath(e.target.value)}
            className="font-mono"
            placeholder="/"
          />
        </FormRow>
        <FormRow label="Auto-sync on start" layout="inline">
          <input
            type="checkbox"
            checked={autoSync}
            onChange={(e) => setAutoSync(e.target.checked)}
            className="hig-focus-ring h-4 w-4 accent-primary"
            aria-label="Auto-sync on start"
          />
        </FormRow>
      </div>

      <FormRow
        label="Service token"
        htmlFor="infi-token"
        description="Service Token or Machine Identity Access Token. Stored encrypted."
      >
        <Input
          id="infi-token"
          type="password"
          value={token}
          onChange={(e) => setToken(e.target.value)}
          className="font-mono"
          placeholder="st.xxx…"
        />
      </FormRow>

      <div className="flex items-center justify-end gap-2">
        {configureInfisical.isSuccess && (
          <span className="hig-footnote text-[var(--status-running-text)]">Saved</span>
        )}
        <Button
          variant="outline"
          size="sm"
          onClick={handleSave}
          disabled={configureInfisical.isPending || !projectIdInput}
        >
          {configureInfisical.isPending ? (
            <>
              <Loader2 className="mr-1 h-3 w-3 animate-spin" /> Saving…
            </>
          ) : (
            "Save configuration"
          )}
        </Button>
      </div>
    </FormSection>
  );
}
