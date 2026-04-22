import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import { listen } from "@tauri-apps/api/event";
import Anser from "anser";
import { ArrowDown } from "lucide-react";
import { api } from "../../lib/tauri";
import { LogView } from "./LogView";
import { LogToolbar } from "./LogToolbar";
import { ContainerHeader } from "./ContainerHeader";
import { pushBounded } from "@/lib/log-buffer";
import { copyLogs, exportLogs } from "@/lib/log-export";
import { parseLogLine, type LogLevel } from "@/lib/log-parse";

interface ContainerLogsProps {
  containerId: string;
  onBack: () => void;
  onViewInspect?: () => void;
  onNavigateToProject?: (projectId: string) => void;
}

export interface LogEntry {
  id: number;
  text: string;
  plainText: string;
  timestamp?: string;
  level?: LogLevel;
  message: string;
}

export type LogLevelFilter = Record<LogLevel | "other", boolean>;

const MAX_LINES = 5000;

const DEFAULT_LEVEL_FILTER: LogLevelFilter = {
  info: true,
  warn: true,
  error: true,
  debug: true,
  trace: true,
  other: true,
};

export function ContainerLogs({ containerId, onBack, onViewInspect, onNavigateToProject }: ContainerLogsProps) {
  const [logs, setLogs] = useState<LogEntry[]>([]);
  const [filter, setFilter] = useState("");
  const [searchOpen, setSearchOpen] = useState(false);
  const [searchQuery, setSearchQuery] = useState("");
  const [activeIndex, setActiveIndex] = useState(0);
  const [levelFilter, setLevelFilter] = useState<LogLevelFilter>(DEFAULT_LEVEL_FILTER);
  const [wrap, setWrap] = useState(true);
  const [showTimestamps, setShowTimestamps] = useState(true);
  const [following, setFollowing] = useState(true);
  const [pendingNewLines, setPendingNewLines] = useState(0);
  const scrollViewportRef = useRef<HTMLDivElement | null>(null);
  const bottomRef = useRef<HTMLDivElement>(null);
  const searchInputRef = useRef<HTMLInputElement>(null);
  const nextId = useRef(0);

  useEffect(() => {
    let disposed = false;
    let unlistenFn: (() => void) | undefined;

    (async () => {
      await api.stopContainerLogs(containerId).catch(() => {});
      if (disposed) return;

      const fn = await listen<string>(`container-log-${containerId}`, (event) => {
        const text = event.payload;
        const plainText = Anser.ansiToText(text);
        const parsed = parseLogLine(plainText);
        const entry: LogEntry = {
          id: nextId.current++,
          text,
          plainText,
          timestamp: parsed.timestamp,
          level: parsed.level,
          message: parsed.message,
        };
        setLogs((prev) => pushBounded(prev, entry, MAX_LINES));
      });
      if (disposed) {
        fn();
        return;
      }
      unlistenFn = fn;

      try {
        await api.streamContainerLogs(containerId);
      } catch {
        // ignore; cleanup will still run
      }
    })();

    return () => {
      disposed = true;
      unlistenFn?.();
      api.stopContainerLogs(containerId).catch(() => {});
    };
  }, [containerId]);

  const visibleLogs = useMemo(() => {
    const needle = filter.trim().toLowerCase();
    return logs.filter((l) => {
      const levelKey: keyof LogLevelFilter = l.level ?? "other";
      if (!levelFilter[levelKey]) return false;
      if (needle && !l.plainText.toLowerCase().includes(needle)) return false;
      return true;
    });
  }, [logs, filter, levelFilter]);

  const errorCount = useMemo(
    () => visibleLogs.reduce((n, l) => (l.level === "error" ? n + 1 : n), 0),
    [visibleLogs]
  );

  const matches = useMemo(() => {
    if (!searchOpen || !searchQuery) return [] as number[];
    const needle = searchQuery.toLowerCase();
    const result: number[] = [];
    for (const entry of visibleLogs) {
      if (entry.plainText.toLowerCase().includes(needle)) result.push(entry.id);
    }
    return result;
  }, [visibleLogs, searchOpen, searchQuery]);

  useEffect(() => {
    if (activeIndex >= matches.length) setActiveIndex(0);
  }, [matches, activeIndex]);

  const searchActive = searchOpen && searchQuery.length > 0;
  const effectiveFollow = following && !searchActive;

  // Auto-scroll when following + new data arrives; otherwise bump "new lines" badge.
  const lastSeenCountRef = useRef(0);
  useEffect(() => {
    if (effectiveFollow) {
      bottomRef.current?.scrollIntoView({ block: "end" });
      lastSeenCountRef.current = visibleLogs.length;
      if (pendingNewLines !== 0) setPendingNewLines(0);
    } else {
      const delta = visibleLogs.length - lastSeenCountRef.current;
      if (delta > 0) setPendingNewLines(delta);
    }
  }, [visibleLogs.length, effectiveFollow, pendingNewLines]);

  // Detect manual scroll up — disable following. Re-engage when user scrolls to bottom.
  const handleScroll = useCallback(() => {
    const vp = scrollViewportRef.current;
    if (!vp) return;
    const atBottom = vp.scrollHeight - vp.scrollTop - vp.clientHeight < 16;
    if (atBottom) {
      if (!following) setFollowing(true);
      lastSeenCountRef.current = visibleLogs.length;
      if (pendingNewLines !== 0) setPendingNewLines(0);
    } else if (following) {
      setFollowing(false);
    }
  }, [following, pendingNewLines, visibleLogs.length]);

  useEffect(() => {
    const onKeyDown = (e: KeyboardEvent) => {
      const isFind = (e.metaKey || e.ctrlKey) && (e.key === "f" || e.key === "F");
      if (isFind) {
        e.preventDefault();
        setSearchOpen(true);
        requestAnimationFrame(() => searchInputRef.current?.focus());
      }
    };
    window.addEventListener("keydown", onKeyDown);
    return () => window.removeEventListener("keydown", onKeyDown);
  }, []);

  const activeMatchId = matches.length > 0 ? matches[activeIndex] ?? null : null;

  const handleSearchToggle = useCallback(() => {
    setSearchOpen((prev) => !prev);
  }, []);

  const handleSearchClose = useCallback(() => {
    setSearchOpen(false);
    setActiveIndex(0);
  }, []);

  const handleSearchQueryChange = useCallback((value: string) => {
    setSearchQuery(value);
    setActiveIndex(0);
  }, []);

  const handleSearchNext = useCallback(() => {
    if (matches.length === 0) return;
    setActiveIndex((prev) => (prev + 1) % matches.length);
  }, [matches.length]);

  const handleSearchPrev = useCallback(() => {
    if (matches.length === 0) return;
    setActiveIndex((prev) => (prev - 1 + matches.length) % matches.length);
  }, [matches.length]);

  const handleLevelToggle = useCallback((level: keyof LogLevelFilter) => {
    setLevelFilter((prev) => ({ ...prev, [level]: !prev[level] }));
  }, []);

  const handleCopy = useCallback(async () => {
    await copyLogs(visibleLogs);
  }, [visibleLogs]);

  const handleExport = useCallback(async () => {
    await exportLogs(visibleLogs, containerId);
  }, [visibleLogs, containerId]);

  const handleJumpToLatest = useCallback(() => {
    setFollowing(true);
    bottomRef.current?.scrollIntoView({ block: "end", behavior: "smooth" });
  }, []);

  return (
    <div className="flex h-full min-h-0 flex-col">
      <ContainerHeader
        containerId={containerId}
        view="logs"
        onBack={onBack}
        onViewInspect={onViewInspect}
        onNavigateToProject={onNavigateToProject}
      />
      <div className="shrink-0 mt-3">
        <LogToolbar
          filter={filter}
          onFilterChange={setFilter}
          showingCount={visibleLogs.length}
          totalCount={logs.length}
          levelFilter={levelFilter}
          onLevelToggle={handleLevelToggle}
          wrap={wrap}
          onWrapChange={setWrap}
          showTimestamps={showTimestamps}
          onShowTimestampsChange={setShowTimestamps}
          searchOpen={searchOpen}
          onSearchToggle={handleSearchToggle}
          searchQuery={searchQuery}
          onSearchQueryChange={handleSearchQueryChange}
          matchCount={matches.length}
          activeIndex={activeIndex}
          onSearchPrev={handleSearchPrev}
          onSearchNext={handleSearchNext}
          onSearchClose={handleSearchClose}
          searchInputRef={searchInputRef}
          onCopy={handleCopy}
          onExport={handleExport}
          exportDisabled={visibleLogs.length === 0}
        />
      </div>
      <div className="relative flex-1 min-h-0 mt-2">
        <div
          ref={scrollViewportRef}
          onScroll={handleScroll}
          className="h-full overflow-auto rounded-xl border border-[var(--glass-border)] bg-black/90 shadow-lg"
        >
          <LogView
            entries={visibleLogs}
            query={searchActive ? searchQuery : ""}
            activeMatchId={activeMatchId}
            bottomRef={bottomRef}
            wrap={wrap}
            showTimestamps={showTimestamps}
          />
        </div>
        {!effectiveFollow && pendingNewLines > 0 && (
          <button
            type="button"
            onClick={handleJumpToLatest}
            className="absolute right-4 bottom-16 inline-flex items-center gap-1.5 rounded-full bg-primary px-3 py-1.5 text-xs font-medium text-primary-foreground shadow-lg hover:brightness-110 transition"
          >
            <ArrowDown className="h-3 w-3" />
            {pendingNewLines} new {pendingNewLines === 1 ? "line" : "lines"}
          </button>
        )}
        <div className="absolute inset-x-0 bottom-0 flex items-center justify-between gap-3 border-t border-white/10 bg-black/70 px-3 py-1.5 text-[11px] text-white/70 backdrop-blur">
          <div className="flex items-center gap-2.5">
            <span
              className={
                effectiveFollow
                  ? "inline-flex items-center gap-1.5 rounded-full bg-emerald-500/15 px-2 py-0.5 font-medium text-emerald-300"
                  : "inline-flex items-center gap-1.5 rounded-full bg-white/10 px-2 py-0.5 font-medium text-white/60"
              }
              title={effectiveFollow ? "Auto-scrolling with new lines" : "Paused — scroll to bottom to resume"}
            >
              <span
                className={
                  effectiveFollow
                    ? "h-1.5 w-1.5 rounded-full bg-emerald-400 shadow-[0_0_6px_#4ade80]"
                    : "h-1.5 w-1.5 rounded-full bg-white/40"
                }
              />
              {effectiveFollow ? "Following" : "Paused"}
            </span>
            <span className="text-white/30">·</span>
            <span className="tabular-nums">{visibleLogs.length.toLocaleString()} lines</span>
            {errorCount > 0 && (
              <>
                <span className="text-white/30">·</span>
                <span className="tabular-nums text-rose-300">{errorCount.toLocaleString()} errors</span>
              </>
            )}
          </div>
        </div>
      </div>
    </div>
  );
}
