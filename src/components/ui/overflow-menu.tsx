import { useEffect, useLayoutEffect, useRef, useState, type ReactNode } from "react";
import { createPortal } from "react-dom";
import { MoreHorizontal } from "lucide-react";
import { cn } from "@/lib/utils";

export interface OverflowMenuItem {
  label: string;
  icon?: ReactNode;
  onSelect: () => void;
  disabled?: boolean;
  destructive?: boolean;
  shortcut?: string;
  /** Renders a divider BEFORE this item */
  separator?: boolean;
}

interface OverflowMenuProps {
  items: OverflowMenuItem[];
  align?: "start" | "end";
  width?: number;
  label?: string;
  children?: ReactNode;
  triggerClassName?: string;
}

/**
 * Icon-only overflow trigger + portal-rendered menu. Handles click-outside,
 * scroll close, ESC, and keyboard focus. Destructive items are red tinted
 * per HIG §14.2. Renders through `document.body` to escape `backdrop-filter`
 * parents (CLAUDE.md rule).
 */
export function OverflowMenu({
  items,
  align = "end",
  width = 200,
  label = "More actions",
  children,
  triggerClassName,
}: OverflowMenuProps) {
  const [open, setOpen] = useState(false);
  const [pos, setPos] = useState<{ top: number; left: number } | null>(null);
  const triggerRef = useRef<HTMLButtonElement | null>(null);
  const menuRef = useRef<HTMLDivElement | null>(null);

  useLayoutEffect(() => {
    if (!open || !triggerRef.current) return;
    const rect = triggerRef.current.getBoundingClientRect();
    const left = align === "end" ? rect.right - width : rect.left;
    setPos({
      top: rect.bottom + 4,
      left: Math.max(8, Math.min(left, window.innerWidth - width - 8)),
    });
  }, [open, align, width]);

  useEffect(() => {
    if (!open) return;
    const onClick = (e: MouseEvent) => {
      const target = e.target as Node;
      if (menuRef.current?.contains(target)) return;
      if (triggerRef.current?.contains(target)) return;
      setOpen(false);
    };
    const onKey = (e: KeyboardEvent) => {
      if (e.key === "Escape") setOpen(false);
    };
    const close = () => setOpen(false);
    document.addEventListener("mousedown", onClick);
    document.addEventListener("keydown", onKey);
    window.addEventListener("scroll", close, true);
    window.addEventListener("resize", close);
    return () => {
      document.removeEventListener("mousedown", onClick);
      document.removeEventListener("keydown", onKey);
      window.removeEventListener("scroll", close, true);
      window.removeEventListener("resize", close);
    };
  }, [open]);

  const trigger = children ?? <MoreHorizontal className="h-3.5 w-3.5" />;

  return (
    <>
      <button
        ref={triggerRef}
        type="button"
        aria-haspopup="menu"
        aria-expanded={open}
        aria-label={label}
        title={label}
        onClick={() => setOpen((v) => !v)}
        className={cn(
          "hig-focus-ring hig-hover-transition inline-flex h-6 w-6 items-center justify-center rounded-md",
          "text-muted-foreground hover:bg-[var(--glass-bg-hover)] hover:text-foreground",
          "aria-expanded:bg-[var(--glass-bg-active)] aria-expanded:text-foreground",
          triggerClassName,
        )}
      >
        {trigger}
      </button>
      {open && pos && createPortal(
        <div
          ref={menuRef}
          role="menu"
          style={{ position: "fixed", top: pos.top, left: pos.left, width }}
          className="glass-overlay z-[1000] overflow-hidden rounded-lg py-1"
        >
          {items.map((item, i) => (
            <div key={`${item.label}-${i}`}>
              {item.separator && <div className="my-1 h-px bg-[var(--glass-border)]" />}
              <button
                role="menuitem"
                disabled={item.disabled}
                onClick={() => {
                  setOpen(false);
                  item.onSelect();
                }}
                className={cn(
                  "hig-hover-transition flex w-full items-center gap-2.5 px-3 py-1.5 text-left text-[12.5px]",
                  "hover:bg-[var(--glass-bg-hover)] disabled:pointer-events-none disabled:opacity-50",
                  item.destructive ? "text-destructive" : "text-foreground",
                )}
              >
                {item.icon && (
                  <span className="inline-flex items-center justify-center [&_svg]:h-3.5 [&_svg]:w-3.5">
                    {item.icon}
                  </span>
                )}
                <span className="flex-1 truncate">{item.label}</span>
                {item.shortcut && (
                  <span className="font-mono text-[10.5px] text-muted-foreground/70">{item.shortcut}</span>
                )}
              </button>
            </div>
          ))}
        </div>,
        document.body,
      )}
    </>
  );
}
