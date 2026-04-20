import { useState } from "react";
import { Check, Copy, Download, Search, X } from "lucide-react";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import type { LogLevelFilter } from "./ContainerLogs";

interface LogToolbarProps {
  filter: string;
  onFilterChange: (value: string) => void;
  showingCount: number;
  totalCount: number;
  levelFilter: LogLevelFilter;
  onLevelToggle: (level: keyof LogLevelFilter) => void;
  wrap: boolean;
  onWrapChange: (value: boolean) => void;
  showTimestamps: boolean;
  onShowTimestampsChange: (value: boolean) => void;
  searchOpen: boolean;
  onSearchToggle: () => void;
  searchQuery: string;
  onSearchQueryChange: (value: string) => void;
  matchCount: number;
  activeIndex: number;
  onSearchPrev: () => void;
  onSearchNext: () => void;
  onSearchClose: () => void;
  searchInputRef: React.RefObject<HTMLInputElement | null>;
  onCopy: () => Promise<void> | void;
  onExport: () => Promise<void> | void;
  exportDisabled: boolean;
}

const LEVELS: { key: keyof LogLevelFilter; label: string; dotClass: string }[] = [
  { key: "info", label: "Info", dotClass: "bg-sky-400" },
  { key: "warn", label: "Warn", dotClass: "bg-amber-400" },
  { key: "error", label: "Error", dotClass: "bg-rose-400" },
  { key: "debug", label: "Debug", dotClass: "bg-white/50" },
];

export function LogToolbar({
  filter,
  onFilterChange,
  showingCount,
  totalCount,
  levelFilter,
  onLevelToggle,
  wrap,
  onWrapChange,
  showTimestamps,
  onShowTimestampsChange,
  searchOpen,
  onSearchToggle,
  searchQuery,
  onSearchQueryChange,
  matchCount,
  activeIndex,
  onSearchPrev,
  onSearchNext,
  onSearchClose,
  searchInputRef,
  onCopy,
  onExport,
  exportDisabled,
}: LogToolbarProps) {
  const [copied, setCopied] = useState(false);

  const handleCopy = async () => {
    try {
      await onCopy();
      setCopied(true);
      setTimeout(() => setCopied(false), 1500);
    } catch (e) {
      console.error("Copy failed:", e);
      window.alert(`Copy failed: ${e instanceof Error ? e.message : String(e)}`);
    }
  };

  const handleExport = async () => {
    try {
      await onExport();
    } catch (e) {
      console.error("Export failed:", e);
      window.alert(`Export failed: ${e instanceof Error ? e.message : String(e)}`);
    }
  };

  return (
    <div className="flex flex-col gap-2">
      <div className="flex items-center gap-2 flex-wrap">
        <div className="flex items-center gap-1.5 flex-1 min-w-[200px] max-w-sm">
          <span className="text-xs text-muted-foreground shrink-0">Filter:</span>
          <Input
            value={filter}
            onChange={(e) => onFilterChange(e.target.value)}
            placeholder="substring..."
            className="h-7 text-xs"
          />
          {filter && (
            <Button
              variant="ghost"
              size="sm"
              className="h-7 w-7 p-0 shrink-0"
              onClick={() => onFilterChange("")}
              aria-label="Clear filter"
            >
              <X className="h-3.5 w-3.5" />
            </Button>
          )}
        </div>

        <div className="inline-flex items-center gap-0.5 rounded-md border border-[var(--glass-border)] bg-[var(--glass-bg)] p-0.5 backdrop-blur">
          {LEVELS.map((lvl) => {
            const on = levelFilter[lvl.key];
            return (
              <button
                key={lvl.key}
                type="button"
                onClick={() => onLevelToggle(lvl.key)}
                aria-pressed={on}
                title={`Toggle ${lvl.label}`}
                className={
                  on
                    ? "inline-flex items-center gap-1.5 rounded px-2 py-1 text-[11px] font-medium text-foreground bg-white/40 dark:bg-white/10"
                    : "inline-flex items-center gap-1.5 rounded px-2 py-1 text-[11px] font-medium text-muted-foreground opacity-55 hover:opacity-100"
                }
              >
                <span className={`h-1.5 w-1.5 rounded-full ${lvl.dotClass}`} />
                {lvl.label}
              </button>
            );
          })}
        </div>

        <span className="ml-auto text-xs text-muted-foreground tabular-nums shrink-0">
          {showingCount.toLocaleString()} / {totalCount.toLocaleString()}
        </span>
        <ToggleChip
          label="Wrap"
          active={wrap}
          onToggle={() => onWrapChange(!wrap)}
        />
        <ToggleChip
          label="Times"
          active={showTimestamps}
          onToggle={() => onShowTimestampsChange(!showTimestamps)}
        />
        <Button
          variant="ghost"
          size="sm"
          onClick={handleCopy}
          disabled={exportDisabled}
          aria-label="Copy visible logs"
          title="Copy visible logs"
        >
          {copied ? <Check className="h-3.5 w-3.5" /> : <Copy className="h-3.5 w-3.5" />}
        </Button>
        <Button
          variant="ghost"
          size="sm"
          onClick={handleExport}
          disabled={exportDisabled}
          aria-label="Export visible logs"
          title="Export visible logs"
        >
          <Download className="h-3.5 w-3.5" />
        </Button>
        <Button
          variant={searchOpen ? "secondary" : "ghost"}
          size="sm"
          onClick={onSearchToggle}
          aria-label="Search (Cmd+F)"
          title="Search (Cmd+F)"
        >
          <Search className="h-3.5 w-3.5" />
        </Button>
      </div>

      {searchOpen && (
        <div className="flex items-center gap-1.5">
          <Input
            ref={searchInputRef}
            value={searchQuery}
            onChange={(e) => onSearchQueryChange(e.target.value)}
            placeholder="search..."
            className="h-7 text-xs flex-1 max-w-sm"
            onKeyDown={(e) => {
              if (e.key === "Enter") {
                e.preventDefault();
                if (e.shiftKey) onSearchPrev();
                else onSearchNext();
              } else if (e.key === "Escape") {
                e.preventDefault();
                onSearchClose();
              }
            }}
            autoFocus
          />
          <span className="text-xs text-muted-foreground tabular-nums shrink-0">
            {matchCount === 0 ? "0 / 0" : `${activeIndex + 1} / ${matchCount}`}
          </span>
          <Button
            variant="ghost"
            size="sm"
            className="h-7 w-7 p-0"
            onClick={onSearchPrev}
            disabled={matchCount === 0}
            aria-label="Previous match"
          >
            ↑
          </Button>
          <Button
            variant="ghost"
            size="sm"
            className="h-7 w-7 p-0"
            onClick={onSearchNext}
            disabled={matchCount === 0}
            aria-label="Next match"
          >
            ↓
          </Button>
          <Button
            variant="ghost"
            size="sm"
            className="h-7 w-7 p-0"
            onClick={onSearchClose}
            aria-label="Close search"
          >
            <X className="h-3.5 w-3.5" />
          </Button>
        </div>
      )}
    </div>
  );
}

function ToggleChip({ label, active, onToggle }: { label: string; active: boolean; onToggle: () => void }) {
  return (
    <button
      type="button"
      onClick={onToggle}
      aria-pressed={active}
      className={
        active
          ? "inline-flex h-7 items-center rounded-md border border-transparent bg-primary/15 px-2.5 text-[11px] font-medium text-primary hover:bg-primary/20"
          : "inline-flex h-7 items-center rounded-md border border-[var(--glass-border)] bg-[var(--glass-bg)] px-2.5 text-[11px] font-medium text-muted-foreground hover:text-foreground"
      }
    >
      {label}
    </button>
  );
}
