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
}

const MAX_LINES = 5000;

export function ContainerLogs({ containerId, onBack, onViewInspect, onNavigateToProject }: ContainerLogsProps) {
  const [logs, setLogs] = useState<LogEntry[]>([]);
  const [filter, setFilter] = useState("");
  const [searchOpen, setSearchOpen] = useState(false);
  const [searchQuery, setSearchQuery] = useState("");
  const [activeIndex, setActiveIndex] = useState(0);
  const [wrap, setWrap] = useState(true);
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
        const entry: LogEntry = {
          id: nextId.current++,
          text,
          plainText,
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
    if (!needle) return logs;
    return logs.filter((l) => l.plainText.toLowerCase().includes(needle));
  }, [logs, filter]);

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
          wrap={wrap}
          onWrapChange={setWrap}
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
          />
        </div>
        {!effectiveFollow && pendingNewLines > 0 && (
          <button
            type="button"
            onClick={handleJumpToLatest}
            aria-label={`Jump to ${pendingNewLines} new ${pendingNewLines === 1 ? "line" : "lines"}`}
            className="hig-focus-ring hig-hover-transition absolute bottom-16 right-4 inline-flex items-center gap-1.5 rounded-full bg-primary px-3 py-1.5 hig-footnote font-medium text-primary-foreground shadow-lg hover:brightness-110"
          >
            <ArrowDown className="h-3 w-3" />
            {pendingNewLines} new {pendingNewLines === 1 ? "line" : "lines"}
          </button>
        )}
        <div className="absolute inset-x-0 bottom-0 flex items-center justify-between gap-3 border-t border-white/10 bg-black/70 px-3 py-1.5 hig-footnote text-white/70 backdrop-blur">
          <div className="flex items-center gap-2.5">
            <span
              aria-live="polite"
              title={effectiveFollow ? "Auto-scrolling with new lines" : "Paused — scroll to bottom to resume"}
              className={
                effectiveFollow
                  ? "inline-flex items-center gap-1.5 rounded-full border border-[var(--status-running-border)] bg-[var(--status-running-bg)] px-2 py-0.5 font-medium text-[var(--status-running-text)]"
                  : "inline-flex items-center gap-1.5 rounded-full bg-white/10 px-2 py-0.5 font-medium text-white/60"
              }
            >
              <span
                aria-hidden
                className="h-1.5 w-1.5 rounded-full"
                style={{
                  background: effectiveFollow
                    ? "var(--status-running-text)"
                    : "rgba(255,255,255,0.4)",
                  boxShadow: effectiveFollow ? "var(--status-running-glow)" : undefined,
                }}
              />
              {effectiveFollow ? "Following" : "Paused"}
            </span>
            <span aria-hidden className="text-white/30">·</span>
            <span className="tabular-nums">{visibleLogs.length.toLocaleString()} lines</span>
          </div>
        </div>
      </div>
    </div>
  );
}
