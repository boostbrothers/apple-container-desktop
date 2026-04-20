const SECRET_KEY = /pass(?:word)?|secret|token|key|credential|auth|pwd|apikey/i;
const CRED_IN_URL = /:\/\/[^:/@\s]+:[^@\s]+@/;

export interface ParsedEnvVar {
  key: string;
  rawValue: string;
  displayValue: string;
  isSecret: boolean;
}

export function parseEnvEntry(entry: string): ParsedEnvVar {
  const idx = entry.indexOf("=");
  if (idx === -1) {
    return { key: entry, rawValue: "", displayValue: "", isSecret: false };
  }
  const key = entry.slice(0, idx);
  const rawValue = entry.slice(idx + 1);
  const isSecret = SECRET_KEY.test(key) || CRED_IN_URL.test(rawValue);
  const displayValue = isSecret ? maskSecret(rawValue) : rawValue;
  return { key, rawValue, displayValue, isSecret };
}

/**
 * Masks inline URL credentials, or replaces the value entirely for pure secrets.
 */
function maskSecret(value: string): string {
  if (CRED_IN_URL.test(value)) {
    return value.replace(/:\/\/([^:/@\s]+):([^@\s]+)@/, "://$1:••••••••@");
  }
  if (!value) return "";
  return "•".repeat(Math.min(12, Math.max(6, value.length)));
}
