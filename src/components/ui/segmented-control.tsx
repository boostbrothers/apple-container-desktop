import { cn } from "@/lib/utils";

export interface SegmentedOption<T extends string> {
  value: T;
  label: string;
  icon?: React.ReactNode;
}

interface SegmentedControlProps<T extends string> {
  value: T;
  onChange: (value: T) => void;
  options: SegmentedOption<T>[];
  size?: "sm" | "md";
  className?: string;
  ariaLabel?: string;
}

/**
 * HIG §15.2 segmented control. 28pt tall (md) with 7pt corner, active
 * segment uses `controlAccentColor` style surface with foreground text.
 */
export function SegmentedControl<T extends string>({
  value,
  onChange,
  options,
  size = "md",
  className,
  ariaLabel,
}: SegmentedControlProps<T>) {
  return (
    <div
      role="tablist"
      aria-label={ariaLabel}
      className={cn(
        "inline-flex rounded-lg border border-[var(--glass-border)] bg-[var(--glass-bg)] p-0.5 backdrop-blur-md",
        className,
      )}
    >
      {options.map((opt) => {
        const active = opt.value === value;
        return (
          <button
            key={opt.value}
            role="tab"
            aria-selected={active}
            onClick={() => onChange(opt.value)}
            className={cn(
              "hig-focus-ring hig-hover-transition inline-flex items-center gap-1.5 rounded-md font-medium",
              size === "sm" ? "px-2.5 py-0.5 text-[11px]" : "px-3 py-1 text-[11.5px]",
              active
                ? "bg-[var(--glass-bg-active)] text-foreground shadow-sm"
                : "text-muted-foreground hover:text-foreground",
            )}
          >
            {opt.icon && <span className="[&_svg]:h-3 [&_svg]:w-3">{opt.icon}</span>}
            {opt.label}
          </button>
        );
      })}
    </div>
  );
}
