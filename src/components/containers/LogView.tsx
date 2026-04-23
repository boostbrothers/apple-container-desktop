import { useEffect, useMemo, useRef } from "react";
import { AnsiLine } from "./AnsiLine";
import type { LogEntry } from "./ContainerLogs";

interface LogViewProps {
  entries: LogEntry[];
  query: string;
  activeMatchId: number | null;
  bottomRef: React.RefObject<HTMLDivElement | null>;
  wrap: boolean;
}

export function LogView({ entries, query, activeMatchId, bottomRef, wrap }: LogViewProps) {
  const activeRef = useRef<HTMLDivElement | null>(null);

  const highlightByEntry = useMemo(() => {
    if (!query) return null;
    return (entryId: number) => ({
      query,
      isActive: entryId === activeMatchId,
    });
  }, [query, activeMatchId]);

  useEffect(() => {
    if (activeMatchId !== null && activeRef.current) {
      activeRef.current.scrollIntoView({ block: "center", behavior: "smooth" });
    }
  }, [activeMatchId]);

  return (
    <div className="py-2 font-mono text-[11.5px] leading-[1.55] text-zinc-200">
      {entries.map((entry, index) => {
        const isActive = entry.id === activeMatchId;

        return (
          <div
            key={entry.id}
            ref={isActive ? activeRef : undefined}
            className="grid items-baseline px-3.5 py-px hover:bg-white/[0.03]"
            style={{
              gridTemplateColumns: "44px 1fr",
              columnGap: "12px",
            }}
          >
            <span className="select-none text-right tabular-nums text-white/25" aria-hidden>
              {index + 1}
            </span>
            <div className={wrap ? "whitespace-pre-wrap break-words" : "whitespace-pre overflow-hidden"}>
              <AnsiLine
                text={entry.text}
                highlight={highlightByEntry ? highlightByEntry(entry.id) : undefined}
              />
            </div>
          </div>
        );
      })}
      <div aria-hidden className="h-10" />
      <div ref={bottomRef} />
    </div>
  );
}
