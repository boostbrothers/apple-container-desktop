import type { ReactNode } from "react";
import { cn } from "@/lib/utils";

export interface InspectorTab<T extends string> {
  value: T;
  label: string;
  icon?: ReactNode;
  count?: number;
}

interface InspectorProps<T extends string> {
  header?: ReactNode;
  tabs: InspectorTab<T>[];
  activeTab: T;
  onTabChange: (value: T) => void;
  children: ReactNode;
  className?: string;
}

/**
 * Tabbed inspector shell used by ContainerDetail, ProjectDetail, and
 * other "header + tabs + scrollable content" detail views.
 *
 * Tabs render as underlined pill tabs below the header; content fills
 * the remaining vertical space and scrolls internally.
 */
export function Inspector<T extends string>({
  header,
  tabs,
  activeTab,
  onTabChange,
  children,
  className,
}: InspectorProps<T>) {
  return (
    <div className={cn("flex h-full flex-col min-h-0", className)}>
      {header}
      <div className="px-1 border-b border-[var(--glass-border)]">
        <div
          role="tablist"
          aria-label="Inspector tabs"
          className="flex items-center gap-0.5 overflow-x-auto -mb-px"
        >
          {tabs.map((tab) => {
            const active = tab.value === activeTab;
            return (
              <button
                key={tab.value}
                role="tab"
                aria-selected={active}
                onClick={() => onTabChange(tab.value)}
                className={cn(
                  "hig-focus-ring hig-hover-transition inline-flex items-center gap-1.5 border-b-2 px-3 py-2 hig-body",
                  active
                    ? "border-primary text-foreground font-semibold"
                    : "border-transparent text-muted-foreground hover:text-foreground",
                )}
              >
                {tab.icon && <span className="[&_svg]:h-3.5 [&_svg]:w-3.5">{tab.icon}</span>}
                <span>{tab.label}</span>
                {typeof tab.count === "number" && (
                  <span className="ml-0.5 rounded bg-[var(--glass-bg)] px-1.5 py-0.5 text-[10px] font-medium text-muted-foreground tabular-nums">
                    {tab.count}
                  </span>
                )}
              </button>
            );
          })}
        </div>
      </div>
      <div className="flex-1 min-h-0 overflow-auto">{children}</div>
    </div>
  );
}
