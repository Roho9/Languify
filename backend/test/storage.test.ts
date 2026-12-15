import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { describe, expect, it } from "vitest";
import { TokenService } from "../src/auth/tokens.js";
import { SQLiteUsageStore, InMemoryUsageStore, utcDay } from "../src/quota/store.js";

const subject = "install:persistence-test";
const day = utcDay();
const action = "rewind_question";
const secret = "test-only-secret-value-for-storage";

describe("SQLite quota, deletion and session persistence", () => {
  it("serializes reservations across connections and preserves state on reopen", async () => {
    const folder = mkdtempSync(join(tmpdir(), "languify-store-"));
    const path = join(folder, "test.sqlite");
    try {
      const first = new SQLiteUsageStore(path);
      const other = new SQLiteUsageStore(path);
      const { token } = await new TokenService(secret, first).issue(subject);
      await first.setEntitlement(subject, { tier: "premium", expiresAt: new Date(Date.now() + 90_000) });
      const id = first.reserve(subject, day, action, 1)!;
      expect(other.reserve(subject, day, action, 1)).toBeNull();
      first.settle(id, true);
      other.settle(id, true);
      first.close();
      other.close();

      const reopened = new SQLiteUsageStore(path);
      const tokens = new TokenService(secret, reopened);
      expect(await tokens.verify(token)).toBe(subject);
      expect(await reopened.get(subject, day)).toEqual({ [action]: 1 });
      expect((await reopened.getEntitlement(subject))?.tier).toBe("premium");
      const pending = reopened.reserve(subject, day, action, 2)!;
      await reopened.deleteSubject(subject);
      reopened.settle(pending, true);
      expect(await reopened.get(subject, day)).toEqual({});
      expect(await reopened.getEntitlement(subject)).toBeNull();
      expect(await tokens.verify(token)).toBeNull();
      reopened.close();
    } finally {
      rmSync(folder, { recursive: true, force: true });
    }
  });

  it("accounts against the admission day, releases failed calls, and expires orphan leases", async () => {
    const store = new InMemoryUsageStore();
    const yesterday = utcDay(new Date(Date.now() - 86_400_000));
    const pending = store.reserve(subject, yesterday, action, 1)!;
    store.settle(pending, true);
    expect(await store.get(subject, yesterday)).toEqual({ [action]: 1 });
    expect(await store.get(subject, day)).toEqual({});
    store.settle(store.reserve(subject, day, action, 1)!, false);
    expect(store.reserve(subject, day, action, 1)).toBeTruthy();
    store.sweep(new Date(Date.now() + 121_000));
    expect(await store.get(subject, yesterday)).toEqual({});
    expect(store.reserve(subject, day, action, 1)).toBeTruthy();
    store.close();
  });
});
