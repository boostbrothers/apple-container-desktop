import { useRef, useState } from "react";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Plus, Pencil, Trash2, Check, X } from "lucide-react";
import { Tooltip } from "@/components/ui/tooltip";
import { cn } from "@/lib/utils";
import type { EnvProfile } from "../../types";
import {
  useCreateEnvProfile,
  useDeleteEnvProfile,
  useRenameEnvProfile,
} from "../../hooks/useEnvStore";

interface GlobalProfileSelectorProps {
  profiles: EnvProfile[];
  activeProfileId: string;
  onProfileChange: (profileId: string) => void;
}

export function GlobalProfileSelector({
  profiles,
  activeProfileId,
  onProfileChange,
}: GlobalProfileSelectorProps) {
  const [isAdding, setIsAdding] = useState(false);
  const [newName, setNewName] = useState("");
  const [editingId, setEditingId] = useState<string | null>(null);
  const [editName, setEditName] = useState("");
  const createProfile = useCreateEnvProfile();
  const deleteProfile = useDeleteEnvProfile();
  const renameProfile = useRenameEnvProfile();
  const scrollRef = useRef<HTMLDivElement>(null);

  const handleCreate = () => {
    if (!newName.trim()) return;
    createProfile.mutate(newName.trim(), {
      onSuccess: (profile) => {
        setNewName("");
        setIsAdding(false);
        onProfileChange(profile.id);
      },
    });
  };

  const handleDelete = (id: string) => {
    deleteProfile.mutate(id, {
      onSuccess: () => {
        if (activeProfileId === id && profiles.length > 1) {
          const fallback = profiles.find((p) => p.id !== id);
          if (fallback) onProfileChange(fallback.id);
        }
      },
    });
  };

  const handleRename = (id: string) => {
    if (!editName.trim()) return;
    renameProfile.mutate(
      { profileId: id, newName: editName.trim() },
      { onSuccess: () => setEditingId(null) }
    );
  };

  return (
    <div className="flex flex-col gap-2">
      <div className="flex items-center justify-between">
        <h2 className="hig-section-header">Profiles</h2>
        {isAdding ? (
          <div className="flex items-center gap-1">
            <Input
              placeholder="Profile name"
              value={newName}
              onChange={(e) => setNewName(e.target.value)}
              className="h-7 w-36"
              onKeyDown={(e) => {
                if (e.key === "Enter") handleCreate();
                if (e.key === "Escape") setIsAdding(false);
              }}
              autoFocus
            />
            <Tooltip label="Add">
              <Button variant="ghost" size="icon-xs" onClick={handleCreate} aria-label="Add profile">
                <Check className="h-3.5 w-3.5" />
              </Button>
            </Tooltip>
            <Tooltip label="Cancel">
              <Button variant="ghost" size="icon-xs" onClick={() => setIsAdding(false)} aria-label="Cancel">
                <X className="h-3.5 w-3.5" />
              </Button>
            </Tooltip>
          </div>
        ) : (
          <Button variant="ghost" size="sm" onClick={() => setIsAdding(true)}>
            <Plus className="mr-1 h-3 w-3" />
            New profile
          </Button>
        )}
      </div>

      <div
        ref={scrollRef}
        role="tablist"
        aria-label="Environment profiles"
        className="flex items-center gap-1 overflow-x-auto rounded-lg border border-[var(--glass-border)] bg-[var(--glass-bg)] p-1"
      >
        {profiles.map((p) => {
          const active = p.id === activeProfileId;
          const isEditing = editingId === p.id;
          const isProtected = p.name === "default";

          if (isEditing) {
            return (
              <div
                key={p.id}
                className="flex shrink-0 items-center gap-1 rounded-md bg-[var(--glass-bg-active)] px-2 py-1"
              >
                <Input
                  value={editName}
                  onChange={(e) => setEditName(e.target.value)}
                  className="h-6 w-28"
                  onKeyDown={(e) => {
                    if (e.key === "Enter") handleRename(p.id);
                    if (e.key === "Escape") setEditingId(null);
                  }}
                  autoFocus
                />
                <button
                  type="button"
                  onClick={() => handleRename(p.id)}
                  className="hig-focus-ring inline-flex h-6 w-6 items-center justify-center rounded text-[var(--status-running-text)] hover:bg-[var(--glass-bg-hover)]"
                  aria-label="Save name"
                >
                  <Check className="h-3 w-3" />
                </button>
                <button
                  type="button"
                  onClick={() => setEditingId(null)}
                  className="hig-focus-ring inline-flex h-6 w-6 items-center justify-center rounded text-muted-foreground hover:bg-[var(--glass-bg-hover)]"
                  aria-label="Cancel rename"
                >
                  <X className="h-3 w-3" />
                </button>
              </div>
            );
          }

          return (
            <div
              key={p.id}
              role="tab"
              aria-selected={active}
              className={cn(
                "group/tab hig-hover-transition flex shrink-0 items-center gap-1.5 rounded-md px-2.5 py-1",
                active
                  ? "bg-[var(--glass-bg-active)] text-foreground shadow-sm"
                  : "text-muted-foreground hover:bg-[var(--glass-bg-hover)] hover:text-foreground"
              )}
            >
              <button
                type="button"
                onClick={() => onProfileChange(p.id)}
                className="hig-focus-ring flex items-center gap-1.5 rounded hig-body font-medium"
              >
                <span>{p.name}</span>
                <span className="rounded bg-[var(--glass-bg)] px-1.5 py-0.5 text-[10px] tabular-nums text-muted-foreground">
                  {p.env_vars.length}
                </span>
              </button>
              {!isProtected && (
                <div className="flex items-center opacity-0 transition-opacity group-hover/tab:opacity-100">
                  <Tooltip label="Rename">
                    <button
                      type="button"
                      onClick={() => {
                        setEditingId(p.id);
                        setEditName(p.name);
                      }}
                      aria-label={`Rename ${p.name}`}
                      className="hig-focus-ring inline-flex h-5 w-5 items-center justify-center rounded text-muted-foreground hover:bg-[var(--glass-bg-hover)] hover:text-foreground"
                    >
                      <Pencil className="h-3 w-3" />
                    </button>
                  </Tooltip>
                  <Tooltip label="Delete profile">
                    <button
                      type="button"
                      onClick={() => handleDelete(p.id)}
                      aria-label={`Delete ${p.name}`}
                      className="hig-focus-ring inline-flex h-5 w-5 items-center justify-center rounded text-muted-foreground hover:bg-destructive/10 hover:text-destructive"
                    >
                      <Trash2 className="h-3 w-3" />
                    </button>
                  </Tooltip>
                </div>
              )}
            </div>
          );
        })}
      </div>
    </div>
  );
}
