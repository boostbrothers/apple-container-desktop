import { useEffect, type ReactNode } from "react";
import { createPortal } from "react-dom";
import { AlertTriangle } from "lucide-react";
import { cn } from "@/lib/utils";
import { Button } from "./button";

interface AlertDialogProps {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  title: ReactNode;
  description?: ReactNode;
  confirmLabel?: string;
  cancelLabel?: string;
  destructive?: boolean;
  icon?: ReactNode;
  onConfirm: () => void;
  confirmDisabled?: boolean;
  confirming?: boolean;
}

/**
 * NSAlert-style confirmation dialog (HIG §10.5). Left-aligned icon, title,
 * body paragraph, with `[Cancel] [Primary]` on the right. Primary button
 * defaults to Return, Cancel to Escape.
 *
 * For destructive actions (delete, prune) pass `destructive` — the primary
 * button then tints red.
 */
export function AlertDialog({
  open,
  onOpenChange,
  title,
  description,
  confirmLabel = "OK",
  cancelLabel = "Cancel",
  destructive,
  icon,
  onConfirm,
  confirmDisabled,
  confirming,
}: AlertDialogProps) {
  useEffect(() => {
    if (!open) return;
    const onKey = (e: KeyboardEvent) => {
      if (e.key === "Escape") onOpenChange(false);
      if (e.key === "Enter" && !confirmDisabled) onConfirm();
    };
    document.addEventListener("keydown", onKey);
    return () => document.removeEventListener("keydown", onKey);
  }, [open, onOpenChange, onConfirm, confirmDisabled]);

  if (!open) return null;

  const resolvedIcon = icon ?? (destructive ? <AlertTriangle className="h-5 w-5" /> : null);

  return createPortal(
    <div role="alertdialog" aria-modal="true" className="fixed inset-0 z-[1200] flex items-center justify-center">
      <div
        className="absolute inset-0 bg-black/30 backdrop-blur-[3px]"
        onClick={() => onOpenChange(false)}
      />
      <div
        className={cn(
          "relative w-full max-w-sm overflow-hidden rounded-2xl",
          "glass-overlay hig-sheet-transition",
        )}
        onClick={(e) => e.stopPropagation()}
      >
        <div className="flex items-start gap-3 px-5 pt-5">
          {resolvedIcon && (
            <div
              className={cn(
                "flex h-8 w-8 shrink-0 items-center justify-center rounded-full",
                destructive
                  ? "bg-destructive/15 text-destructive"
                  : "bg-[var(--status-info-bg)] text-[var(--status-info-text)]",
              )}
            >
              {resolvedIcon}
            </div>
          )}
          <div className="min-w-0 flex-1">
            <h2 className="hig-headline text-foreground">{title}</h2>
            {description && <p className="mt-1 hig-body text-muted-foreground">{description}</p>}
          </div>
        </div>
        <footer className="mt-5 flex items-center justify-end gap-2 border-t border-[var(--glass-border)] bg-black/[0.02] px-5 py-3 dark:bg-white/[0.02]">
          <Button variant="outline" size="sm" onClick={() => onOpenChange(false)}>
            {cancelLabel}
          </Button>
          <Button
            variant={destructive ? "destructive" : "default"}
            size="sm"
            disabled={confirmDisabled || confirming}
            onClick={onConfirm}
            autoFocus
          >
            {confirming ? "…" : confirmLabel}
          </Button>
        </footer>
      </div>
    </div>,
    document.body,
  );
}
