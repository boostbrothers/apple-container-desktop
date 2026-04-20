export type LogLevel = "info" | "warn" | "error" | "debug" | "trace";

export interface ParsedLog {
  timestamp?: string;
  level?: LogLevel;
  message: string;
}

const ISO_TS = /^(\d{4}-\d{2}-\d{2}[T ]\d{2}:\d{2}:\d{2}(?:\.\d+)?(?:Z|[+-]\d{2}:?\d{2})?)\s+/;
const CLOCK_TS = /^(\d{2}:\d{2}:\d{2}(?:\.\d+)?)\s+/;

const LEVEL_WORD = /^(?:\[\s*)?(INFO(?:RMATION)?|NOTICE|WARN(?:ING)?|ERR(?:OR)?|DEBUG|DBG|TRACE|FATAL|CRITICAL)(?:\s*\])?(?:\s*[:|-])?\s+/i;

const LEVEL_MAP: Record<string, LogLevel> = {
  info: "info",
  information: "info",
  notice: "info",
  warn: "warn",
  warning: "warn",
  err: "error",
  error: "error",
  fatal: "error",
  critical: "error",
  debug: "debug",
  dbg: "debug",
  trace: "trace",
};

function formatTimestamp(raw: string): string {
  const t = raw.match(/(\d{2}:\d{2}:\d{2}(?:\.\d+)?)/);
  return t ? t[1] : raw;
}

export function parseLogLine(plainText: string): ParsedLog {
  const trimmed = plainText.replace(/^\s+/, "");
  let rest = trimmed;
  let timestamp: string | undefined;
  let level: LogLevel | undefined;

  const iso = ISO_TS.exec(rest);
  if (iso) {
    timestamp = formatTimestamp(iso[1]);
    rest = rest.slice(iso[0].length);
  } else {
    const clock = CLOCK_TS.exec(rest);
    if (clock) {
      timestamp = clock[1];
      rest = rest.slice(clock[0].length);
    }
  }

  const lvl = LEVEL_WORD.exec(rest);
  if (lvl) {
    const mapped = LEVEL_MAP[lvl[1].toLowerCase()];
    if (mapped) {
      level = mapped;
      rest = rest.slice(lvl[0].length);
    }
  }

  return { timestamp, level, message: rest || plainText };
}
