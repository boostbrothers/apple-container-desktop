import { cn } from "@/lib/utils";

export type StatusVariant = "running" | "stopped" | "paused" | "info";

interface StatusDotProps {
  variant: StatusVariant;
  size?: "sm" | "md";
  glow?: boolean;
  className?: string;
}

const variantColor: Record<StatusVariant, string> = {
  running: "var(--status-running-text)",
  stopped: "var(--status-stopped-text)",
  paused: "var(--status-paused-text)",
  info: "var(--status-info-text)",
};

const variantGlow: Record<StatusVariant, string | undefined> = {
  running: "var(--status-running-glow)",
  paused: "var(--status-paused-glow)",
  stopped: undefined,
  info: undefined,
};

/**
 * 2pt (or 3pt) circular status indicator used in sidebar daemon pill,
 * row cards, and section headers. Pairs with a textual/iconographic
 * cue — never stands alone (HIG "Differentiate Without Color").
 */
export function StatusDot({ variant, size = "sm", glow = true, className }: StatusDotProps) {
  return (
    <span
      aria-hidden="true"
      className={cn(
        "inline-block shrink-0 rounded-full",
        size === "sm" ? "h-2 w-2" : "h-2.5 w-2.5",
        className,
      )}
      style={{
        background: variantColor[variant],
        boxShadow: glow ? variantGlow[variant] : undefined,
      }}
    />
  );
}
