import { useState } from "react";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Loader2, LogIn, LogOut, Server } from "lucide-react";
import { PageHeader } from "@/components/ui/page-header";
import { FormSection } from "@/components/ui/form-section";
import { FormRow } from "@/components/ui/form-row";
import { SectionCard } from "@/components/ui/section-card";
import { EmptyState } from "@/components/ui/empty-state";
import { ListRow } from "@/components/ui/list-row";
import { OverflowMenu } from "@/components/ui/overflow-menu";
import {
  useRegistrySettings,
  useRegistryLogin,
  useRegistryLogout,
} from "@/hooks/useRegistrySettings";

export function RegistrySettingsPanel() {
  const { data: settings, isLoading, error } = useRegistrySettings();
  const loginMutation = useRegistryLogin();
  const logoutMutation = useRegistryLogout();

  const [registry, setRegistry] = useState("");
  const [username, setUsername] = useState("");
  const [password, setPassword] = useState("");

  const handleLogin = () => {
    if (!registry.trim() || !username.trim() || !password.trim()) return;
    loginMutation.mutate(
      { registry: registry.trim(), username: username.trim(), password },
      {
        onSuccess: () => {
          setRegistry("");
          setUsername("");
          setPassword("");
        },
      }
    );
  };

  const canSubmit =
    registry.trim() && username.trim() && password.trim() && !loginMutation.isPending;

  if (isLoading) {
    return (
      <div className="flex h-full items-center justify-center">
        <Loader2 className="h-6 w-6 animate-spin text-muted-foreground" />
      </div>
    );
  }

  if (error) {
    return (
      <div className="flex h-full items-center justify-center hig-callout text-muted-foreground">
        Failed to load registry settings.
      </div>
    );
  }

  const registries = settings?.registries ?? [];
  const subtitle = registries.length
    ? `${registries.length} signed in`
    : "Manage registry sign-ins";

  return (
    <div className="mx-auto flex max-w-xl flex-col gap-5">
      <PageHeader title="Registries" subtitle={subtitle} />

      {settings?.default_domain && (
        <FormSection title="Default registry" description="Used when an image reference omits a registry host.">
          <FormRow label="Host" layout="inline">
            <code className="font-mono hig-body">{settings.default_domain}</code>
          </FormRow>
        </FormSection>
      )}

      <section className="flex flex-col gap-3">
        <header>
          <h2 className="hig-title-3">Authenticated registries</h2>
          <p className="mt-1 hig-callout text-muted-foreground">
            Credentials stored by <code className="font-mono">container registry login</code>.
          </p>
        </header>
        {registries.length > 0 ? (
          <SectionCard>
            {registries.map((entry) => (
              <ListRow
                key={entry.registry}
                compact
                leading={<Server className="h-4 w-4 text-muted-foreground" aria-hidden />}
                title={<span className="font-mono">{entry.registry}</span>}
                actions={
                  <OverflowMenu
                    items={[
                      {
                        label: logoutMutation.isPending ? "Signing out…" : "Sign out",
                        icon: <LogOut />,
                        destructive: true,
                        disabled: logoutMutation.isPending,
                        onSelect: () => logoutMutation.mutate(entry.registry),
                      },
                    ]}
                  />
                }
              />
            ))}
          </SectionCard>
        ) : (
          <EmptyState
            icon={<Server />}
            title="No registries signed in"
            description="Sign in to a private registry below to pull images that require authentication."
          />
        )}
        {logoutMutation.isError && (
          <p className="hig-footnote text-destructive">{String(logoutMutation.error)}</p>
        )}
      </section>

      <FormSection
        title="Sign in to a registry"
        description="Credentials are stored in the Apple Container CLI keychain, not in this app."
      >
        <FormRow label="Registry host" htmlFor="reg-host" description="Hostname, e.g. ghcr.io or 123456.dkr.ecr.us-east-1.amazonaws.com">
          <Input
            id="reg-host"
            placeholder="ghcr.io"
            value={registry}
            onChange={(e) => setRegistry(e.target.value)}
            disabled={loginMutation.isPending}
          />
        </FormRow>
        <FormRow label="Username" htmlFor="reg-user">
          <Input
            id="reg-user"
            placeholder="username"
            value={username}
            onChange={(e) => setUsername(e.target.value)}
            disabled={loginMutation.isPending}
            autoComplete="username"
          />
        </FormRow>
        <FormRow
          label="Password or access token"
          htmlFor="reg-pass"
          description="Personal access tokens are recommended over account passwords."
        >
          <Input
            id="reg-pass"
            type="password"
            placeholder="••••••••"
            value={password}
            onChange={(e) => setPassword(e.target.value)}
            disabled={loginMutation.isPending}
            onKeyDown={(e) => e.key === "Enter" && handleLogin()}
            autoComplete="current-password"
          />
        </FormRow>

        <div className="flex items-center justify-end gap-3">
          {loginMutation.isSuccess && (
            <span className="hig-footnote text-[var(--status-running-text)]">Signed in</span>
          )}
          {loginMutation.isError && (
            <span className="hig-footnote text-destructive">
              {loginMutation.error?.message ?? "Sign-in failed"}
            </span>
          )}
          <Button onClick={handleLogin} disabled={!canSubmit}>
            {loginMutation.isPending ? (
              <>
                <Loader2 className="mr-2 h-3.5 w-3.5 animate-spin" />
                Signing in…
              </>
            ) : (
              <>
                <LogIn className="mr-1.5 h-3.5 w-3.5" />
                Sign in
              </>
            )}
          </Button>
        </div>
      </FormSection>
    </div>
  );
}
