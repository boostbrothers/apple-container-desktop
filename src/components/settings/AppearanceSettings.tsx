import { Sun, Moon, Monitor } from "lucide-react";
import { useTheme } from "@/hooks/useTheme";
import { cn } from "@/lib/utils";
import { PageHeader } from "@/components/ui/page-header";
import { FormSection } from "@/components/ui/form-section";

const themes = [
  { value: "light" as const, label: "Light", icon: Sun },
  { value: "dark" as const, label: "Dark", icon: Moon },
  { value: "auto" as const, label: "Auto", icon: Monitor },
];

export function AppearanceSettings() {
  const { theme, setTheme } = useTheme();

  return (
    <div className="mx-auto max-w-lg flex flex-col gap-5">
      <PageHeader title="Appearance" subtitle="Choose a theme for the application" />
      <FormSection title="Theme" description="Changes apply immediately. System materials adapt to the active mode.">
        <div className="grid grid-cols-3 gap-3">
          {themes.map(({ value, label, icon: Icon }) => {
            const active = theme === value;
            return (
              <button
                key={value}
                type="button"
                onClick={() => setTheme(value)}
                aria-pressed={active}
                className={cn(
                  "hig-focus-ring hig-hover-transition flex flex-col items-center gap-2 rounded-xl px-4 py-4",
                  "border bg-[var(--glass-bg)]",
                  active
                    ? "border-primary/40 bg-[var(--glass-bg-active)] ring-2 ring-[var(--focus-ring-color)]/30"
                    : "border-[var(--glass-border)] hover:bg-[var(--glass-bg-hover)]",
                )}
              >
                <Icon className="h-5 w-5" />
                <span className="hig-body font-medium">{label}</span>
              </button>
            );
          })}
        </div>
      </FormSection>
    </div>
  );
}
