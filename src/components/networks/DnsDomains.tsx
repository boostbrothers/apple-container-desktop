import { useState } from "react";
import { Globe, Plus, Trash2, Loader2 } from "lucide-react";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Badge } from "@/components/ui/badge";
import { PageHeader } from "@/components/ui/page-header";
import { EmptyState } from "@/components/ui/empty-state";
import { SectionCard } from "@/components/ui/section-card";
import { Tooltip } from "@/components/ui/tooltip";
import {
  useDnsList,
  useDnsCreate,
  useDnsDelete,
  useDnsSetDefault,
} from "../../hooks/useDns";

export function DnsDomains() {
  const { data: dnsList, isLoading, error } = useDnsList();
  const create = useDnsCreate();
  const remove = useDnsDelete();
  const setDefault = useDnsSetDefault();

  const [newDomain, setNewDomain] = useState("");

  const handleCreate = () => {
    const trimmed = newDomain.trim();
    if (!trimmed) return;
    create.mutate(trimmed, { onSuccess: () => setNewDomain("") });
  };

  const subtitle = dnsList
    ? `${dnsList.domains.length} domain${dnsList.domains.length !== 1 ? "s" : ""}`
    : "Container DNS routing";

  return (
    <div className="mx-auto max-w-2xl flex flex-col gap-5">
      <PageHeader title="Domains" subtitle={subtitle} />

      <p className="hig-callout text-muted-foreground">
        Apple Container routes requests to containers by the hostname suffix you pick here.
        The default domain is used whenever a container doesn't specify one of its own.
      </p>

      <div className="flex items-center gap-2">
        <Input
          placeholder="e.g. dev, test, my-project"
          value={newDomain}
          onChange={(e) => setNewDomain(e.target.value)}
          onKeyDown={(e) => e.key === "Enter" && handleCreate()}
          className="h-8 font-mono hig-callout flex-1"
        />
        <Button size="sm" disabled={!newDomain.trim() || create.isPending} onClick={handleCreate}>
          {create.isPending ? (
            <Loader2 className="h-3.5 w-3.5 animate-spin" />
          ) : (
            <>
              <Plus className="h-3.5 w-3.5" /> Add domain
            </>
          )}
        </Button>
      </div>
      {create.isError && <p className="hig-footnote text-destructive">{String(create.error)}</p>}
      {setDefault.isError && (
        <p className="hig-footnote text-destructive">{String(setDefault.error)}</p>
      )}

      {isLoading && <p className="hig-callout text-muted-foreground">Loading DNS domains…</p>}
      {error && (
        <p className="hig-callout text-destructive">
          Failed to load DNS domains: {String(error)}
        </p>
      )}

      {dnsList && dnsList.domains.length > 0 && (
        <SectionCard>
          {dnsList.domains.map((domain) => {
            const isDefault = domain === dnsList.default_domain;
            return (
              <div
                key={domain}
                className="flex items-center gap-3 px-4 py-2 hover:bg-[var(--glass-bg-hover)]"
              >
                <input
                  type="radio"
                  name="dns-default-domain"
                  checked={isDefault}
                  onChange={() => !isDefault && setDefault.mutate(domain)}
                  disabled={setDefault.isPending}
                  aria-label={isDefault ? `${domain} is the default domain` : `Set ${domain} as default`}
                  className="h-3 w-3 accent-primary"
                />
                <Globe className="h-3.5 w-3.5 text-muted-foreground" />
                <code className="flex-1 truncate font-mono hig-body">{domain}</code>
                {isDefault && <Badge variant="outline" className="hig-footnote">Default</Badge>}
                <Tooltip label="Delete domain">
                  <Button
                    variant="ghost"
                    size="icon-xs"
                    aria-label="Delete domain"
                    onClick={() => remove.mutate(domain)}
                    disabled={remove.isPending}
                    className="text-destructive hover:text-destructive"
                  >
                    <Trash2 className="h-3 w-3" />
                  </Button>
                </Tooltip>
              </div>
            );
          })}
        </SectionCard>
      )}

      {dnsList && dnsList.domains.length === 0 && (
        <EmptyState
          icon={<Globe />}
          title="No DNS domains configured"
          description="Add a domain above to route containers via short hostnames."
        />
      )}

      {setDefault.isError && (
        <p className="hig-footnote text-destructive">{String(setDefault.error)}</p>
      )}
      {remove.isError && <p className="hig-footnote text-destructive">{String(remove.error)}</p>}
    </div>
  );
}
