import type { ReactNode } from "react";
import { cn } from "@/lib/utils";

interface FormSectionProps {
  title?: ReactNode;
  description?: ReactNode;
  aside?: ReactNode;
  children: ReactNode;
  className?: string;
}

/**
 * Grouped settings/form section — a heading + optional caption on top of
 * a glass-panel card. Matches macOS "System Settings"-style groups.
 */
export function FormSection({ title, description, aside, children, className }: FormSectionProps) {
  return (
    <section className={cn("flex flex-col gap-3", className)}>
      {(title || description || aside) && (
        <header className="flex items-start justify-between gap-3">
          <div>
            {title && <h2 className="hig-title-3">{title}</h2>}
            {description && <p className="mt-1 hig-callout text-muted-foreground">{description}</p>}
          </div>
          {aside}
        </header>
      )}
      <div className="glass-panel rounded-xl p-4 flex flex-col gap-4">
        {children}
      </div>
    </section>
  );
}
