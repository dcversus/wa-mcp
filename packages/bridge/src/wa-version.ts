/** The WhatsApp Web version the bridge announces at login. WhatsApp rejects
 * versions that are too old with a `failure` node, reason 405, and the
 * vendored engine's own default dates from July 2026. */
export type WaWebVersion = [number, number, number];

export const PINNED_WA_WEB_VERSION: WaWebVersion = [2, 3000, 1056491763];

/** the close code WhatsApp answers a login with when it rejects the version */
export const VERSION_REJECTED_CODE = 405;

/** `2.3000.1056491763` → `[2, 3000, 1056491763]`; null for anything else */
export function parseWaWebVersion(value: string | undefined): WaWebVersion | null {
  const match = /^(\d+)\.(\d+)\.(\d+)$/.exec(value?.trim() ?? "");
  if (match === null) {
    return null;
  }
  return [Number(match[1]), Number(match[2]), Number(match[3])];
}

export interface FetchWaWebVersionOptions {
  fetchFn?: (url: string, init?: RequestInit) => Promise<Response>;
  timeoutMs?: number;
}

/** The revision WhatsApp Web itself serves right now, read from its service
 * worker. Null when it cannot be read: callers keep the version they have. */
export async function fetchLatestWaWebVersion(
  options: FetchWaWebVersionOptions = {},
): Promise<WaWebVersion | null> {
  const fetchFn = options.fetchFn ?? fetch;
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), options.timeoutMs ?? 5000);
  try {
    const response = await fetchFn("https://web.whatsapp.com/sw.js", {
      method: "GET",
      signal: controller.signal,
      // without these WhatsApp serves its anti-bot page instead of the script
      headers: {
        "sec-fetch-site": "none",
        "user-agent":
          "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36",
      },
    });
    if (!response.ok) {
      return null;
    }
    const match = /\\?"client_revision\\?":\s*(\d+)/.exec(await response.text());
    return match === null ? null : [2, 3000, Number(match[1])];
  } catch {
    return null;
  } finally {
    clearTimeout(timer);
  }
}
