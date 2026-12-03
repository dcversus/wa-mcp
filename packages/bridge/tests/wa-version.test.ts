import { describe, expect, test, vi } from "vite-plus/test";
import {
  PINNED_WA_WEB_VERSION,
  fetchLatestWaWebVersion,
  parseWaWebVersion,
} from "../src/wa-version.ts";

describe("WhatsApp Web version", () => {
  test("the pinned version is newer than the engine's rejected default", () => {
    expect(PINNED_WA_WEB_VERSION).toEqual([2, 3000, 1056491763]);
  });

  test("parses a dotted override and rejects anything else", () => {
    expect(parseWaWebVersion("2.3000.1056491763")).toEqual([2, 3000, 1056491763]);
    expect(parseWaWebVersion(" 2.3000.7 ")).toEqual([2, 3000, 7]);
    expect(parseWaWebVersion(undefined)).toBeNull();
    expect(parseWaWebVersion("")).toBeNull();
    expect(parseWaWebVersion("2.3000")).toBeNull();
    expect(parseWaWebVersion("2.3000.x")).toBeNull();
    expect(parseWaWebVersion("2.3000.1.4")).toBeNull();
  });

  test("reads the client revision from WhatsApp Web's service worker", async () => {
    const fetchFn = vi.fn(
      async (_url: string) => new Response('x={\\"client_revision\\":1057118016,y'),
    );
    expect(await fetchLatestWaWebVersion({ fetchFn })).toEqual([2, 3000, 1057118016]);
    expect(fetchFn.mock.calls[0]?.[0]).toBe("https://web.whatsapp.com/sw.js");
  });

  test("returns null on an HTTP error, a missing revision or a network failure", async () => {
    expect(
      await fetchLatestWaWebVersion({ fetchFn: async () => new Response("no", { status: 503 }) }),
    ).toBeNull();
    expect(
      await fetchLatestWaWebVersion({ fetchFn: async () => new Response("nothing here") }),
    ).toBeNull();
    expect(
      await fetchLatestWaWebVersion({
        fetchFn: async () => {
          throw new Error("offline");
        },
      }),
    ).toBeNull();
  });

  test("gives up after the timeout", async () => {
    const fetchFn = (_url: string, init?: RequestInit) =>
      new Promise<Response>((_resolve, reject) => {
        init?.signal?.addEventListener("abort", () => reject(new Error("aborted")));
      });
    expect(await fetchLatestWaWebVersion({ fetchFn, timeoutMs: 20 })).toBeNull();
  });
});
