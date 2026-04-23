import { cloneElement, isValidElement, useEffect, useRef, useState, type ReactElement } from "react";
import { createPortal } from "react-dom";
import { cn } from "@/lib/utils";

interface TooltipProps {
  label: string;
  children: ReactElement;
  delayMs?: number;
  side?: "top" | "bottom";
}

/**
 * Lightweight tooltip — appears after 500ms hover (HIG §15.8).
 * Mandatory on all icon-only buttons. Renders through a portal and
 * positions under (or over) the trigger.
 */
export function Tooltip({ label, children, delayMs = 500, side = "bottom" }: TooltipProps) {
  const [visible, setVisible] = useState(false);
  const [pos, setPos] = useState<{ top: number; left: number } | null>(null);
  const timer = useRef<number | null>(null);
  const triggerRef = useRef<HTMLElement | null>(null);

  useEffect(() => () => {
    if (timer.current) window.clearTimeout(timer.current);
  }, []);

  const show = () => {
    if (timer.current) window.clearTimeout(timer.current);
    timer.current = window.setTimeout(() => {
      const el = triggerRef.current;
      if (!el) return;
      const rect = el.getBoundingClientRect();
      setPos({
        top: side === "bottom" ? rect.bottom + 6 : rect.top - 6,
        left: rect.left + rect.width / 2,
      });
      setVisible(true);
    }, delayMs);
  };

  const hide = () => {
    if (timer.current) window.clearTimeout(timer.current);
    setVisible(false);
  };

  if (!isValidElement(children)) return children;

  const childProps = children.props as Record<string, unknown>;
  const cloned = cloneElement(children as ReactElement<Record<string, unknown>>, {
    ref: (node: HTMLElement | null) => {
      triggerRef.current = node;
      const ref = (children as unknown as { ref?: unknown }).ref;
      if (typeof ref === "function") (ref as (n: HTMLElement | null) => void)(node);
      else if (ref && typeof ref === "object") (ref as { current: HTMLElement | null }).current = node;
    },
    onMouseEnter: (e: unknown) => {
      (childProps.onMouseEnter as ((e: unknown) => void) | undefined)?.(e);
      show();
    },
    onMouseLeave: (e: unknown) => {
      (childProps.onMouseLeave as ((e: unknown) => void) | undefined)?.(e);
      hide();
    },
    onFocus: (e: unknown) => {
      (childProps.onFocus as ((e: unknown) => void) | undefined)?.(e);
      show();
    },
    onBlur: (e: unknown) => {
      (childProps.onBlur as ((e: unknown) => void) | undefined)?.(e);
      hide();
    },
    "aria-label": childProps["aria-label"] ?? label,
  });

  return (
    <>
      {cloned}
      {visible && pos && createPortal(
        <div
          role="tooltip"
          style={{
            position: "fixed",
            top: pos.top,
            left: pos.left,
            transform: `translate(-50%, ${side === "bottom" ? "0" : "-100%"})`,
          }}
          className={cn(
            "pointer-events-none z-[2000] whitespace-nowrap rounded-md px-2 py-1",
            "glass-hud text-[11px] font-medium text-foreground",
          )}
        >
          {label}
        </div>,
        document.body,
      )}
    </>
  );
}
