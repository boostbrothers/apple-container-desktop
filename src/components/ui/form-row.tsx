import type { ReactNode } from "react";
import { cn } from "@/lib/utils";

interface FormRowProps {
  label: ReactNode;
  description?: ReactNode;
  children: ReactNode;
  htmlFor?: string;
  /** Stack: label above control (default for dense settings). */
  /** Inline: label on the left, control on the right (iOS-style switch rows). */
  layout?: "stack" | "inline";
  className?: string;
}

/**
 * Label + control + description triplet. The default stack layout is for
 * form fields (text inputs, selects); the inline layout is for immediate-
 * apply toggles and selectors (HIG §15.3 switch rules).
 */
export function FormRow({ label, description, children, htmlFor, layout = "stack", className }: FormRowProps) {
  if (layout === "inline") {
    return (
      <div className={cn("flex items-center justify-between gap-4 py-2", className)}>
        <div className="min-w-0">
          <label htmlFor={htmlFor} className="hig-body text-foreground">
            {label}
          </label>
          {description && <p className="mt-0.5 hig-callout text-muted-foreground">{description}</p>}
        </div>
        <div className="shrink-0">{children}</div>
      </div>
    );
  }
  return (
    <div className={cn("flex flex-col gap-1.5", className)}>
      <label htmlFor={htmlFor} className="hig-headline text-foreground">
        {label}
      </label>
      {children}
      {description && <p className="hig-callout text-muted-foreground">{description}</p>}
    </div>
  );
}
