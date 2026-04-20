import { useEffect, useMemo, useRef } from "react";
import { AnsiLine } from "./AnsiLine";
import type { LogEntry } from "./ContainerLogs";
import type { LogLevel } from "@/lib/log-parse";

interface LogViewProps {
  entries: LogEntry[];
  query: string;
  activeMatchId: number | null;
  bottomRef: React.RefObject<HTMLDivElement | null>;
  wrap: boolean;
  showTimestamps: boolean;
}

const LEVEL_BADGE: Record<LogLevel, string> = {
  info: "bg-sky-400/15 text-sky-300",
  warn: "bg-amber-400/15 text-amber-300",
  error: "bg-rose-500/20 text-rose-300",
  debug: "bg-white/8 text-white/50",
  trace: "bg-white/5 text-white/40",
};

const LEVEL_LABEL: Record<LogLevel, string> = {
  info: "info",
  warn: "warn",
  error: "err",
  debug: "dbg",
  trace: "trc",
};

export function LogView({ entries, query, activeMatchId, bottomRef, wrap, showTimestamps }: LogViewProps) {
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
        const isError = entry.level === "error";
        const displayText = entry.level || entry.timestamp ? stripParsedPrefix(entry.text, entry) : entry.text;

        return (
          <div
            key={entry.id}
            ref={isActive ? activeRef : undefined}
            className={`grid items-baseline px-3.5 py-px hover:bg-white/[0.03] ${isError ? "bg-rose-500/[0.07] hover:bg-rose-500/[0.11]" : ""}`}
            style={{
              gridTemplateColumns: `44px ${showTimestamps ? "76px " : ""}44px 1fr`,
              columnGap: "12px",
            }}
          >
            <span className="select-none text-right tabular-nums text-white/25" aria-hidden>
              {index + 1}
            </span>
            {showTimestamps && (
              <span className="select-none tabular-nums text-white/35">
                {entry.timestamp ?? ""}
              </span>
            )}
            <span className="select-none">
              {entry.level ? (
                <span
                  className={`inline-block min-w-[2.4rem] rounded px-1.5 text-center text-[9.5px] font-semibold uppercase tracking-wide leading-[1.6] ${LEVEL_BADGE[entry.level]}`}
                >
                  {LEVEL_LABEL[entry.level]}
                </span>
              ) : null}
            </span>
            <div className={wrap ? "whitespace-pre-wrap break-words" : "whitespace-pre overflow-hidden"}>
              <AnsiLine
                text={displayText}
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

/**
 * Strip detected timestamp/level prefix from the ANSI text so the message column
 * doesn't repeat what the gutters already show. Falls back to original text if
 * the prefix can't be matched (e.g. ANSI escapes re-inject it).
 */
function stripParsedPrefix(text: string, entry: LogEntry): string {
  if (entry.plainText === entry.message) return text;
  const needle = entry.message;
  const idx = text.indexOf(needle);
  if (idx >= 0) return text.slice(idx);
  return text;
}
