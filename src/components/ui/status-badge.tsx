import type { ReactNode } from "react";
import { cn } from "@/lib/utils";
import type { StatusVariant } from "./status-dot";

interface StatusBadgeProps {
  variant: StatusVariant;
  icon?: ReactNode;
  children: ReactNode;
  className?: string;
}

const variantStyles: Record<StatusVariant, string> = {
  running:
    "bg-[var(--status-running-bg)] text-[var(--status-running-text)] border-[var(--status-running-border)]",
  stopped:
    "bg-[var(--status-stopped-bg)] text-[var(--status-stopped-text)] border-[var(--status-stopped-border)]",
  paused:
    "bg-[var(--status-paused-bg)] text-[var(--status-paused-text)] border-[var(--status-paused-border)]",
  info:
    "bg-[var(--status-info-bg)] text-[var(--status-info-text)] border-[var(--status-info-border)]",
};

/**
 * Small pill badge carrying a status (running / stopped / paused / info).
 * Carries an icon in addition to color to satisfy "Differentiate Without Color"
 * (HIG §19.1).
 */
export function StatusBadge({ variant, icon, children, className }: StatusBadgeProps) {
  return (
    <span
      className={cn(
        "inline-flex items-center gap-1 rounded-full border px-2 py-0.5 text-[10.5px] font-medium leading-none",
        variantStyles[variant],
        className,
      )}
    >
      {icon && <span className="inline-flex items-center [&_svg]:h-2.5 [&_svg]:w-2.5">{icon}</span>}
      <span>{children}</span>
    </span>
  );
}
