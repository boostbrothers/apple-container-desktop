import { useState, useEffect } from "react";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Loader2 } from "lucide-react";
import { PageHeader } from "@/components/ui/page-header";
import { FormSection } from "@/components/ui/form-section";
import { FormRow } from "@/components/ui/form-row";
import { cn } from "@/lib/utils";
import { useAppSettings, useSaveAppSettings } from "@/hooks/useAppSettings";

const TERMINAL_PRESETS = [
  { label: "Terminal.app", value: "Terminal" },
  { label: "iTerm2", value: "iTerm" },
  { label: "Warp", value: "Warp" },
  { label: "Alacritty", value: "alacritty" },
  { label: "Kitty", value: "kitty" },
  { label: "WezTerm", value: "wezterm" },
  { label: "GNOME Terminal", value: "gnome-terminal" },
  { label: "Konsole", value: "konsole" },
];

const SHELL_PRESETS = [
  { label: "/bin/sh", value: "/bin/sh" },
  { label: "/bin/bash", value: "/bin/bash" },
  { label: "/bin/zsh", value: "/bin/zsh" },
];

function PresetPill({
  label,
  selected,
  onClick,
}: {
  label: string;
  selected: boolean;
  onClick: () => void;
}) {
  return (
    <button
      type="button"
      onClick={onClick}
      aria-pressed={selected}
      className={cn(
        "hig-focus-ring hig-hover-transition rounded-md border px-2.5 py-1 hig-callout",
        selected
          ? "border-primary bg-primary text-primary-foreground"
          : "border-[var(--glass-border)] bg-[var(--glass-bg)] text-muted-foreground hover:bg-[var(--glass-bg-hover)] hover:text-foreground",
      )}
    >
      {label}
    </button>
  );
}

export function TerminalSettings() {
  const { data: settings, isLoading, error } = useAppSettings();
  const saveMutation = useSaveAppSettings();

  const [terminal, setTerminal] = useState("");
  const [shell, setShell] = useState("/bin/sh");

  useEffect(() => {
    if (settings) {
      setTerminal(settings.terminal);
      setShell(settings.shell);
    }
  }, [settings]);

  const hasChanges = settings && (terminal !== settings.terminal || shell !== settings.shell);

  const handleSave = () => saveMutation.mutate({ terminal, shell });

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
        Failed to load settings.
      </div>
    );
  }

  return (
    <div className="mx-auto max-w-lg flex flex-col gap-5">
      <PageHeader title="Terminal" subtitle="Default terminal app & container shell" />

      <FormSection title="Terminal application" description="macOS: app name (Terminal, iTerm, Warp). Linux: binary name or full path.">
        <FormRow label="Preset">
          <div className="flex flex-wrap gap-1.5">
            {TERMINAL_PRESETS.map((p) => (
              <PresetPill
                key={p.value}
                label={p.label}
                selected={terminal === p.value}
                onClick={() => setTerminal(p.value)}
              />
            ))}
          </div>
        </FormRow>
        <FormRow label="Custom" htmlFor="terminal-custom">
          <Input
            id="terminal-custom"
            placeholder="Custom terminal app name or path"
            value={terminal}
            onChange={(e) => setTerminal(e.target.value)}
          />
        </FormRow>
      </FormSection>

      <FormSection title="Container shell" description="Shell to use when attaching to a container via `container exec`.">
        <FormRow label="Preset">
          <div className="flex flex-wrap gap-1.5">
            {SHELL_PRESETS.map((p) => (
              <PresetPill
                key={p.value}
                label={p.label}
                selected={shell === p.value}
                onClick={() => setShell(p.value)}
              />
            ))}
          </div>
        </FormRow>
        <FormRow label="Custom" htmlFor="shell-custom">
          <Input
            id="shell-custom"
            placeholder="Shell path inside the container"
            value={shell}
            onChange={(e) => setShell(e.target.value)}
          />
        </FormRow>
      </FormSection>

      <div className="flex items-center justify-end gap-2">
        {saveMutation.isSuccess && (
          <span className="hig-footnote text-[var(--status-running-text)]">Saved</span>
        )}
        {saveMutation.isError && (
          <span className="hig-footnote text-destructive">Failed to save</span>
        )}
        <Button onClick={handleSave} disabled={!hasChanges || saveMutation.isPending}>
          {saveMutation.isPending ? (
            <>
              <Loader2 className="mr-2 h-3.5 w-3.5 animate-spin" />
              Saving…
            </>
          ) : (
            "Save"
          )}
        </Button>
      </div>
    </div>
  );
}
