import type { ReactNode } from "react";
import { cn } from "@/lib/utils";

interface SectionCardProps {
  title?: ReactNode;
  titleIcon?: ReactNode;
  onTitleClick?: () => void;
  badge?: ReactNode;
  actions?: ReactNode;
  children: ReactNode;
  className?: string;
  divided?: boolean;
}

/**
 * Grouped card with an optional header bar and divided child rows.
 * Used by the Containers list (project groups), project-detail service
 * clusters, and log-level groups.
 */
export function SectionCard({
  title,
  titleIcon,
  onTitleClick,
  badge,
  actions,
  children,
  className,
  divided = true,
}: SectionCardProps) {
  const hasHeader = Boolean(title || badge || actions);
  return (
    <section
      className={cn(
        "overflow-hidden rounded-xl border border-black/[0.06] bg-white shadow-[0_1px_2px_rgba(0,0,0,0.03)]",
        "dark:border-white/10 dark:bg-white/[0.04]",
        className,
      )}
    >
      {hasHeader && (
        <header
          className={cn(
            "flex items-center gap-2 border-b border-black/[0.05] bg-black/[0.02] px-4 py-2.5",
            "dark:border-white/10 dark:bg-white/[0.03]",
          )}
        >
          {onTitleClick ? (
            <button
              type="button"
              onClick={onTitleClick}
              className="hig-focus-ring flex items-center gap-2 hig-headline hover:text-primary"
            >
              {titleIcon}
              {title && <span>{title}</span>}
            </button>
          ) : (
            <div className="flex items-center gap-2 hig-headline">
              {titleIcon}
              {title && <span>{title}</span>}
            </div>
          )}
          {badge}
          {actions && <div className="ml-auto flex items-center gap-1">{actions}</div>}
        </header>
      )}
      <div className={cn("flex flex-col", divided && "divide-y divide-black/[0.05] dark:divide-white/[0.06]")}>
        {children}
      </div>
    </section>
  );
}
