import type { ReactNode } from "react";
import { cn } from "@/lib/utils";

interface ListRowProps {
  /** Leading visual — status dot, SF symbol, thumbnail */
  leading?: ReactNode;
  /** Main title — interactive if onTitleClick provided */
  title: ReactNode;
  /** Inline badges rendered next to the title */
  badges?: ReactNode;
  /** Subtext row below title (ports, id, size, etc.) */
  meta?: ReactNode;
  /** Right-side action cluster (primary button + overflow) */
  actions?: ReactNode;
  onTitleClick?: () => void;
  /** Compact mode removes the card surface — used inside SectionCard */
  compact?: boolean;
  /** Selected state (when rendered inside selectable lists) */
  selected?: boolean;
  className?: string;
  onClick?: () => void;
  /** Additional element shown after the meta row (domain/hostname, progress, etc.) */
  footer?: ReactNode;
}

/**
 * Generic list row used by Containers / Images / Volumes / Networks / Projects.
 *
 * Layout:
 *   [leading]  title + badges       [actions]
 *              meta row
 *              footer? (optional)
 *
 * The row becomes a `glass-card` when `compact` is false, otherwise it is
 * a flat divided row meant to live inside a SectionCard.
 */
export function ListRow({
  leading,
  title,
  badges,
  meta,
  actions,
  footer,
  onTitleClick,
  compact,
  selected,
  onClick,
  className,
}: ListRowProps) {
  const clickable = Boolean(onClick);

  return (
    <div
      onClick={onClick}
      className={cn(
        "group/row flex items-center gap-3 hig-hover-transition",
        compact
          ? "px-4 py-2 hover:bg-black/[0.025] dark:hover:bg-white/[0.04]"
          : "glass-card px-4 py-2.5",
        clickable && "cursor-pointer",
        selected && !compact && "ring-2 ring-[var(--focus-ring-color)]",
        selected && compact && "bg-[var(--glass-bg-active)]",
        className,
      )}
    >
      {leading && <div className="shrink-0">{leading}</div>}

      <div className="flex-1 min-w-0">
        <div className="flex items-baseline gap-1.5 min-w-0">
          {onTitleClick ? (
            <button
              type="button"
              onClick={(e) => {
                e.stopPropagation();
                onTitleClick();
              }}
              className="hig-focus-ring truncate text-left hig-headline leading-tight hover:text-primary"
            >
              {title}
            </button>
          ) : (
            <span className="truncate hig-headline leading-tight">{title}</span>
          )}
          {badges && <span className="flex shrink-0 items-center gap-1">{badges}</span>}
        </div>
        {meta && (
          <div className="mt-1 flex items-center gap-2.5 hig-footnote text-muted-foreground">
            {meta}
          </div>
        )}
        {footer && <div className="mt-1">{footer}</div>}
      </div>

      {actions && <div className="flex shrink-0 items-center gap-1">{actions}</div>}
    </div>
  );
}
