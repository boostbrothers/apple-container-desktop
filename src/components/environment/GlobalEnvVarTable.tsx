import { useState, useCallback } from "react";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import {
  Plus,
  Trash2,
  Eye,
  EyeOff,
  Lock,
  Search,
  ToggleLeft,
  ToggleRight,
  RefreshCw,
  Pencil,
  Check,
  KeyRound,
} from "lucide-react";
import { SectionCard } from "@/components/ui/section-card";
import { EmptyState } from "@/components/ui/empty-state";
import { Tooltip } from "@/components/ui/tooltip";
import { cn } from "@/lib/utils";
import type { GlobalEnvVar, EnvProfile } from "../../types";
import {
  useAddGlobalEnvVar,
  useRemoveGlobalEnvVar,
  useToggleGlobalEnvVar,
  useReimportDotenv,
} from "../../hooks/useEnvStore";
import { api } from "../../lib/tauri";

interface GlobalEnvVarTableProps {
  profile: EnvProfile;
}

function sourceBadgeClass(source: string): string {
  switch (source) {
    case "infisical":
      return "border-[var(--status-running-border)] bg-[var(--status-running-bg)] text-[var(--status-running-text)]";
    case "dotenv":
      return "border-[var(--status-info-border)] bg-[var(--status-info-bg)] text-[var(--status-info-text)]";
    default:
      return "border-[var(--glass-border)] bg-[var(--glass-bg)] text-muted-foreground";
  }
}

export function GlobalEnvVarTable({ profile }: GlobalEnvVarTableProps) {
  const [search, setSearch] = useState("");
  const [newKey, setNewKey] = useState("");
  const [newValue, setNewValue] = useState("");
  const [newSecret, setNewSecret] = useState(false);
  const [revealedKeys, setRevealedKeys] = useState<Map<string, string>>(new Map());
  const [editingKey, setEditingKey] = useState<string | null>(null);
  const [editValue, setEditValue] = useState("");
  const [editSecret, setEditSecret] = useState(false);
  const addEnvVar = useAddGlobalEnvVar();
  const removeEnvVar = useRemoveGlobalEnvVar();
  const toggleEnvVar = useToggleGlobalEnvVar();
  const reimportDotenv = useReimportDotenv();

  const filteredVars = profile.env_vars
    .filter(
      (v) =>
        !search ||
        v.key.toLowerCase().includes(search.toLowerCase()) ||
        v.value.toLowerCase().includes(search.toLowerCase())
    )
    .sort((a, b) => a.key.localeCompare(b.key));

  const keyGroups = new Map<string, GlobalEnvVar[]>();
  for (const v of filteredVars) {
    const existing = keyGroups.get(v.key) || [];
    existing.push(v);
    keyGroups.set(v.key, existing);
  }

  const handleAdd = () => {
    if (!newKey.trim()) return;
    addEnvVar.mutate({
      profileId: profile.id,
      entry: {
        key: newKey.trim(),
        value: newValue,
        source: "manual",
        secret: newSecret,
        source_file: null,
        enabled: true,
      },
    });
    setNewKey("");
    setNewValue("");
    setNewSecret(false);
  };

  const handleRemove = (key: string, source: string) => {
    removeEnvVar.mutate({ profileId: profile.id, key, source });
  };

  const startEdit = async (v: GlobalEnvVar) => {
    setEditingKey(v.key);
    setEditSecret(v.secret);
    if (v.secret) {
      try {
        const decrypted = await api.decryptGlobalEnvSecret(profile.id, v.key);
        setEditValue(decrypted);
      } catch {
        setEditValue("");
      }
    } else {
      setEditValue(v.value);
    }
  };

  const saveEdit = (key: string) => {
    addEnvVar.mutate({
      profileId: profile.id,
      entry: {
        key,
        value: editValue,
        source: "manual",
        secret: editSecret,
        source_file: null,
        enabled: true,
      },
    });
    setEditingKey(null);
  };

  const cancelEdit = () => setEditingKey(null);

  const handleToggle = (key: string, source: string, enabled: boolean) => {
    toggleEnvVar.mutate({ profileId: profile.id, key, source, enabled });
  };

  const toggleReveal = useCallback(
    async (key: string) => {
      if (revealedKeys.has(key)) {
        setRevealedKeys((prev) => {
          const next = new Map(prev);
          next.delete(key);
          return next;
        });
      } else {
        try {
          const decrypted = await api.decryptGlobalEnvSecret(profile.id, key);
          setRevealedKeys((prev) => new Map(prev).set(key, decrypted));
        } catch {
          setRevealedKeys((prev) => new Map(prev).set(key, "[decrypt error]"));
        }
      }
    },
    [revealedKeys, profile.id]
  );

  const dotenvSources = [
    ...new Set(
      profile.env_vars.filter((v) => v.source === "dotenv" && v.source_file).map((v) => v.source_file!)
    ),
  ];

  return (
    <div className="flex flex-col gap-3">
      <div className="flex flex-col gap-2 sm:flex-row sm:items-center">
        <div className="relative flex-1">
          <Search
            className="pointer-events-none absolute left-2.5 top-1/2 h-3.5 w-3.5 -translate-y-1/2 text-muted-foreground"
            aria-hidden
          />
          <Input
            placeholder="Search variables"
            value={search}
            onChange={(e) => setSearch(e.target.value)}
            className="pl-8"
          />
        </div>
        {dotenvSources.length > 0 && (
          <div className="flex flex-wrap gap-1">
            {dotenvSources.map((src) => (
              <Button
                key={src}
                variant="outline"
                size="xs"
                onClick={() => reimportDotenv.mutate({ profileId: profile.id, filePath: src })}
              >
                <RefreshCw className="mr-1 h-3 w-3" />
                Reload {src.split("/").pop()}
              </Button>
            ))}
          </div>
        )}
      </div>

      {filteredVars.length > 0 ? (
        <SectionCard
          title="Variables"
          badge={
            <span className="hig-footnote text-muted-foreground tabular-nums">
              {filteredVars.length}
            </span>
          }
        >
          <div className="max-h-[calc(100vh-420px)] overflow-y-auto">
            {filteredVars.map((v) => {
              const siblings = keyGroups.get(v.key) || [];
              const hasConflict = siblings.length > 1;
              const isEditing = v.source === "manual" && editingKey === v.key;

              return (
                <div
                  key={`${v.key}-${v.source}`}
                  className={cn(
                    "flex items-center gap-2 px-3 py-1.5 hover:bg-[var(--glass-bg-hover)]",
                    !v.enabled && "opacity-50"
                  )}
                >
                  {hasConflict && (
                    <Tooltip label={v.enabled ? "Disable this source" : "Enable this source"}>
                      <Button
                        variant="ghost"
                        size="icon-xs"
                        onClick={() => handleToggle(v.key, v.source, !v.enabled)}
                        aria-label={v.enabled ? "Disable source" : "Enable source"}
                      >
                        {v.enabled ? (
                          <ToggleRight className="h-3.5 w-3.5 text-[var(--status-running-text)]" />
                        ) : (
                          <ToggleLeft className="h-3.5 w-3.5" />
                        )}
                      </Button>
                    </Tooltip>
                  )}

                  {v.secret && (
                    <Lock className="h-3 w-3 shrink-0 text-[var(--status-paused-text)]" aria-hidden />
                  )}

                  <span
                    className={cn(
                      "inline-flex shrink-0 items-center rounded border px-1.5 py-px hig-footnote font-medium",
                      sourceBadgeClass(v.source)
                    )}
                  >
                    {v.source}
                  </span>

                  {isEditing ? (
                    <>
                      <code className="w-32 shrink-0 truncate font-mono hig-footnote">{v.key}</code>
                      <Input
                        value={editValue}
                        onChange={(e) => setEditValue(e.target.value)}
                        className="h-6 flex-1 font-mono"
                        onKeyDown={(e) => {
                          if (e.key === "Enter") saveEdit(v.key);
                          if (e.key === "Escape") cancelEdit();
                        }}
                        autoFocus
                      />
                      <Tooltip label="Save">
                        <Button
                          variant="ghost"
                          size="icon-xs"
                          onClick={() => saveEdit(v.key)}
                          aria-label="Save value"
                        >
                          <Check className="h-3 w-3 text-[var(--status-running-text)]" />
                        </Button>
                      </Tooltip>
                    </>
                  ) : (
                    <>
                      <code className="w-32 shrink-0 truncate font-mono hig-footnote" title={v.key}>
                        {v.key}
                      </code>
                      <code
                        className={cn(
                          "flex-1 truncate font-mono hig-footnote text-muted-foreground",
                          v.source === "manual" && "cursor-pointer hover:text-foreground"
                        )}
                        onClick={() => v.source === "manual" && startEdit(v)}
                        title={v.source === "manual" ? "Click to edit" : undefined}
                      >
                        {v.secret && !revealedKeys.has(v.key)
                          ? "••••••••"
                          : revealedKeys.get(v.key) ?? v.value}
                      </code>
                    </>
                  )}

                  <div className="flex items-center gap-0.5">
                    {v.secret && !isEditing && (
                      <Tooltip label={revealedKeys.has(v.key) ? "Hide value" : "Reveal value"}>
                        <Button
                          variant="ghost"
                          size="icon-xs"
                          onClick={() => toggleReveal(v.key)}
                          aria-label={revealedKeys.has(v.key) ? "Hide value" : "Reveal value"}
                        >
                          {revealedKeys.has(v.key) ? (
                            <EyeOff className="h-3 w-3" />
                          ) : (
                            <Eye className="h-3 w-3" />
                          )}
                        </Button>
                      </Tooltip>
                    )}
                    {v.source === "manual" && !isEditing && (
                      <>
                        <Tooltip label="Edit">
                          <Button
                            variant="ghost"
                            size="icon-xs"
                            onClick={() => startEdit(v)}
                            aria-label="Edit variable"
                          >
                            <Pencil className="h-3 w-3" />
                          </Button>
                        </Tooltip>
                        <Tooltip label="Remove">
                          <Button
                            variant="ghost"
                            size="icon-xs"
                            onClick={() => handleRemove(v.key, v.source)}
                            aria-label="Remove variable"
                            className="hover:text-destructive"
                          >
                            <Trash2 className="h-3 w-3" />
                          </Button>
                        </Tooltip>
                      </>
                    )}
                  </div>
                </div>
              );
            })}
          </div>
        </SectionCard>
      ) : (
        <EmptyState
          icon={<KeyRound />}
          title={search ? "No matches" : "No environment variables"}
          description={
            search
              ? "Try a different search term."
              : "Add manually below, or import from a .env file or an Infisical project."
          }
        />
      )}

      <div className="flex items-center gap-2 rounded-lg border border-[var(--glass-border)] bg-[var(--glass-bg)] p-2">
        <Input
          placeholder="KEY"
          value={newKey}
          onChange={(e) => setNewKey(e.target.value)}
          className="flex-1 font-mono"
          onKeyDown={(e) => e.key === "Enter" && handleAdd()}
        />
        <Input
          placeholder="VALUE"
          value={newValue}
          onChange={(e) => setNewValue(e.target.value)}
          className="flex-1 font-mono"
          onKeyDown={(e) => e.key === "Enter" && handleAdd()}
        />
        <Tooltip label={newSecret ? "Encrypted secret" : "Plain value (click to mark as secret)"}>
          <Button
            variant={newSecret ? "default" : "outline"}
            size="icon-sm"
            onClick={() => setNewSecret(!newSecret)}
            aria-label={newSecret ? "Secret" : "Not secret"}
            aria-pressed={newSecret}
            className={cn(
              newSecret &&
                "border-[var(--status-paused-border)] bg-[var(--status-paused-bg)] text-[var(--status-paused-text)] hover:bg-[var(--status-paused-bg)]"
            )}
          >
            <Lock className="h-3.5 w-3.5" />
          </Button>
        </Tooltip>
        <Button
          size="sm"
          onClick={handleAdd}
          disabled={!newKey.trim() || addEnvVar.isPending}
        >
          <Plus className="mr-1 h-3 w-3" />
          Add
        </Button>
      </div>
    </div>
  );
}
