import type { ReactNode } from "react";
import { cn } from "@/lib/utils";

interface PageHeaderProps {
  title: ReactNode;
  subtitle?: ReactNode;
  actions?: ReactNode;
  className?: string;
}

/**
 * Standard page header: large title + subtitle on the left, contextual
 * actions (filter, search, overflow) on the right. Uses HIG Title 1 for
 * the title and body sub-label for the subtitle.
 */
export function PageHeader({ title, subtitle, actions, className }: PageHeaderProps) {
  return (
    <header className={cn("flex items-start justify-between gap-4", className)}>
      <div className="min-w-0">
        <h1 className="hig-title-1 truncate">{title}</h1>
        {subtitle && (
          <p className="mt-1 hig-callout text-muted-foreground">{subtitle}</p>
        )}
      </div>
      {actions && <div className="flex shrink-0 items-center gap-2">{actions}</div>}
    </header>
  );
}
