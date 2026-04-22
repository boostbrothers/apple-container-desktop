import { useEffect, type ReactNode } from "react";
import { createPortal } from "react-dom";
import { X } from "lucide-react";
import { cn } from "@/lib/utils";
import { Tooltip } from "./tooltip";

interface SheetProps {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  title?: ReactNode;
  description?: ReactNode;
  children: ReactNode;
  footer?: ReactNode;
  /** default | wide (for log viewer / rich forms) */
  size?: "default" | "wide";
  className?: string;
}

/**
 * Modal sheet — slides down from the window title bar (HIG §10.3). Used
 * for "run options", "volume create", "registry login", etc. Renders via
 * `createPortal(document.body)` to escape `backdrop-filter` clipping.
 *
 * ESC closes. Backdrop click closes. Focus is visually trapped by the
 * z-index layer; DOM focus trap is deferred to callers if needed.
 */
export function Sheet({
  open,
  onOpenChange,
  title,
  description,
  children,
  footer,
  size = "default",
  className,
}: SheetProps) {
  useEffect(() => {
    if (!open) return;
    const onKey = (e: KeyboardEvent) => {
      if (e.key === "Escape") onOpenChange(false);
    };
    document.addEventListener("keydown", onKey);
    return () => document.removeEventListener("keydown", onKey);
  }, [open, onOpenChange]);

  if (!open) return null;

  return createPortal(
    <div
      role="dialog"
      aria-modal="true"
      aria-labelledby={typeof title === "string" ? "sheet-title" : undefined}
      className="fixed inset-0 z-[1100] flex items-start justify-center"
    >
      <div
        className="absolute inset-0 bg-black/25 backdrop-blur-[2px]"
        onClick={() => onOpenChange(false)}
      />
      <div
        className={cn(
          "relative mt-[8vh] flex max-h-[82vh] w-full flex-col overflow-hidden rounded-2xl",
          "glass-overlay hig-sheet-transition",
          size === "wide" ? "max-w-3xl" : "max-w-lg",
          className,
        )}
        onClick={(e) => e.stopPropagation()}
      >
        {(title || description) && (
          <header className="flex items-start justify-between gap-3 border-b border-[var(--glass-border)] px-5 py-4">
            <div>
              {title && (
                <h2 id="sheet-title" className="hig-title-3">
                  {title}
                </h2>
              )}
              {description && <p className="mt-1 hig-callout text-muted-foreground">{description}</p>}
            </div>
            <Tooltip label="Close">
              <button
                type="button"
                onClick={() => onOpenChange(false)}
                aria-label="Close"
                className="hig-focus-ring hig-hover-transition -mr-1 inline-flex h-7 w-7 items-center justify-center rounded-md text-muted-foreground hover:bg-[var(--glass-bg-hover)] hover:text-foreground"
              >
                <X className="h-4 w-4" />
              </button>
            </Tooltip>
          </header>
        )}
        <div className="flex-1 overflow-auto px-5 py-4">{children}</div>
        {footer && (
          <footer className="flex items-center justify-end gap-2 border-t border-[var(--glass-border)] px-5 py-3">
            {footer}
          </footer>
        )}
      </div>
    </div>,
    document.body,
  );
}
