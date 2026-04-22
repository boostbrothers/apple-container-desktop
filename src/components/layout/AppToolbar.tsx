import type { ReactNode } from "react";
import { cn } from "@/lib/utils";

interface AppToolbarProps {
  /** Shown in the leftmost section (e.g., sidebar toggle). */
  leading?: ReactNode;
  /** Current section title. SF Pro Display 15pt semibold per DESIGN.md §13.1. */
  title?: ReactNode;
  /** Optional subtitle — rendered under the title in muted body size. */
  subtitle?: ReactNode;
  /** Right-aligned action cluster (search, create, inspector toggle). */
  actions?: ReactNode;
  className?: string;
}

/**
 * Unified title bar + toolbar (HIG §10.2 + §13.1). Height is compact
 * (40pt) to stay within the Tauri traffic-light overlay region. Uses
 * Liquid Glass (`glass-panel`) and reserves the leftmost 78pt for
 * macOS window controls (close/minimize/zoom).
 */
export function AppToolbar({ leading, title, subtitle, actions, className }: AppToolbarProps) {
  return (
    <header
      data-tauri-drag-region
      className={cn(
        "glass-panel relative z-20 flex h-10 shrink-0 items-center gap-3 rounded-none border-0",
        "border-b border-[var(--glass-border)] pr-3",
        // Reserve the traffic-light zone on the left
        "pl-[calc(var(--traffic-light-zone)+4px)]",
        className,
      )}
    >
      {leading && <div className="flex shrink-0 items-center gap-1">{leading}</div>}

      <div data-tauri-drag-region className="flex-1 min-w-0 flex items-baseline gap-2">
        {title && <span className="hig-title-3 truncate">{title}</span>}
        {subtitle && (
          <span className="hig-callout text-muted-foreground truncate">{subtitle}</span>
        )}
      </div>

      {actions && <div className="flex shrink-0 items-center gap-1">{actions}</div>}
    </header>
  );
}
