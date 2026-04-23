import type { ReactNode } from "react";
import { cn } from "@/lib/utils";

interface EmptyStateProps {
  icon?: ReactNode;
  title: ReactNode;
  description?: ReactNode;
  action?: ReactNode;
  className?: string;
}

/**
 * Dashed panel used when a list has no data. Follows HIG §16.2 empty-state
 * illustration pattern (large hierarchical icon + title + caption + CTA).
 */
export function EmptyState({ icon, title, description, action, className }: EmptyStateProps) {
  return (
    <div
      className={cn(
        "flex flex-col items-center justify-center gap-3 rounded-xl border border-dashed",
        "border-black/[0.1] bg-white/60 px-8 py-12 text-center",
        "dark:border-white/10 dark:bg-white/[0.03]",
        className,
      )}
    >
      {icon && (
        <div className="flex h-12 w-12 items-center justify-center rounded-full bg-[var(--glass-bg)] text-muted-foreground [&_svg]:h-6 [&_svg]:w-6">
          {icon}
        </div>
      )}
      <div className="space-y-1">
        <p className="hig-headline text-foreground">{title}</p>
        {description && <p className="hig-callout text-muted-foreground max-w-sm mx-auto">{description}</p>}
      </div>
      {action && <div className="mt-2">{action}</div>}
    </div>
  );
}
