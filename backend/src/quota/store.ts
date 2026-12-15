import { createHash, randomUUID } from "node:crypto";
import { DatabaseSync } from "node:sqlite";
import type { Subject } from "../auth/tokens.js";
import type { MeteredAction, Tier } from "./plans.js";

export interface EntitlementRecord {
  tier: Tier;
  expiresAt: Date | null;
}

export interface SessionStore {
  activate(subject: Subject, id: string, expiresAt: Date): void;
  active(subject: Subject, id: string): boolean;
}

export interface UsageStore extends SessionStore {
  reserve(subject: Subject, day: string, action: MeteredAction, limit: number): string | null;
  settle(id: string, success: boolean): void;
  get(subject: Subject, day: string): Promise<Partial<Record<MeteredAction, number>>>;
  getEntitlement(subject: Subject): Promise<EntitlementRecord | null>;
  setEntitlement(subject: Subject, record: EntitlementRecord): Promise<void>;
  merge(from: Subject, into: Subject, day: string): Promise<void>;
  deleteSubject(subject: Subject): Promise<void>;
}

// Install IDs and Apple subjects are high-entropy identifiers. This digest is
// pseudonymous and linkable. Treat it as personal data even without raw IDs.
const key = (subject: Subject) => createHash("sha256").update(subject).digest("hex");

/**
 * One write node, local volume. Busy time is bounded and no SQL transaction
 * spans an await. Each admitted AI request has a short lease, so a restart
 * cannot spend a slot permanently. A late response cannot undo deletion.
 */
export class SQLiteUsageStore implements UsageStore {
  private readonly db: DatabaseSync;

  constructor(path: string) {
    this.db = new DatabaseSync(path);
    this.db.exec(`
      PRAGMA busy_timeout = 500;
      PRAGMA secure_delete = ON;
      PRAGMA journal_mode = WAL;
      CREATE TABLE IF NOT EXISTS sessions (
        id TEXT PRIMARY KEY, subject TEXT NOT NULL, expiry INTEGER NOT NULL
      );
      CREATE INDEX IF NOT EXISTS session_owner ON sessions(subject);
      CREATE TABLE IF NOT EXISTS usage (
        subject TEXT, day TEXT, action TEXT, count INTEGER NOT NULL,
        PRIMARY KEY(subject, day, action)
      );
      CREATE TABLE IF NOT EXISTS pending (
        id TEXT PRIMARY KEY, subject TEXT NOT NULL, day TEXT NOT NULL,
        action TEXT NOT NULL, expiry INTEGER NOT NULL
      );
      CREATE INDEX IF NOT EXISTS pending_owner ON pending(subject, day, action);
      CREATE TABLE IF NOT EXISTS entitlements (
        subject TEXT PRIMARY KEY, tier TEXT NOT NULL, expiry INTEGER
      );
    `);
  }

  close() { this.db.close(); }

  sweep(now = new Date()) {
    this.db.prepare("DELETE FROM sessions WHERE expiry <= ?").run(now.getTime());
    this.db.prepare("DELETE FROM usage WHERE day < ?").run(utcDay(now));
    this.db.prepare("DELETE FROM pending WHERE expiry <= ?").run(now.getTime());
    this.db.prepare("DELETE FROM entitlements WHERE expiry <= ?").run(now.getTime());
  }

  private transaction(body: () => void) {
    this.db.exec("BEGIN IMMEDIATE");
    try {
      body();
      this.db.exec("COMMIT");
    } catch (error) {
      this.db.exec("ROLLBACK");
      throw error;
    }
  }

  activate(subject: Subject, id: string, expiresAt: Date) {
    this.db.prepare("INSERT INTO sessions VALUES (?, ?, ?)").run(id, key(subject), expiresAt.getTime());
  }

  active(subject: Subject, id: string) {
    return !!this.db.prepare("SELECT 1 FROM sessions WHERE id = ? AND subject = ? AND expiry > ?")
      .get(id, key(subject), Date.now());
  }

  reserve(subject: Subject, day: string, action: MeteredAction, limit: number) {
    const id = randomUUID();
    const owner = key(subject);
    const now = Date.now();
    // One SQL statement serializes the limit check and admission, including
    // requests that have queued for a model but have yet to receive a reply.
    const result = this.db.prepare(`
      INSERT INTO pending SELECT ?, ?, ?, ?, ? WHERE
        COALESCE((SELECT count FROM usage WHERE subject = ? AND day = ? AND action = ?), 0)
        + (SELECT count(*) FROM pending WHERE subject = ? AND day = ? AND action = ? AND expiry > ?) < ?
    `).run(id, owner, day, action, now + 120_000, owner, day, action, owner, day, action, now, limit);
    return result.changes === 1 ? id : null;
  }

  settle(id: string, success: boolean) {
    this.transaction(() => {
      if (success) {
        this.db.prepare(`
          INSERT INTO usage SELECT subject, day, action, 1 FROM pending WHERE id = ? AND expiry > ?
          ON CONFLICT(subject, day, action) DO UPDATE SET count = count + 1
        `).run(id, Date.now());
      }
      this.db.prepare("DELETE FROM pending WHERE id = ?").run(id);
    });
  }

  async get(subject: Subject, day: string): Promise<Partial<Record<MeteredAction, number>>> {
    const rows = this.db.prepare("SELECT action, count FROM usage WHERE subject = ? AND day = ?").all(key(subject), day);
    return Object.fromEntries(rows.map((row) => [String(row.action), Number(row.count)]));
  }

  async getEntitlement(subject: Subject): Promise<EntitlementRecord | null> {
    const row = this.db.prepare("SELECT tier, expiry FROM entitlements WHERE subject = ?").get(key(subject));
    return row ? { tier: row.tier as Tier, expiresAt: row.expiry == null ? null : new Date(Number(row.expiry)) } : null;
  }

  async setEntitlement(subject: Subject, record: EntitlementRecord) {
    if (record.tier === "free") {
      this.db.prepare("DELETE FROM entitlements WHERE subject = ?").run(key(subject));
      return;
    }
    this.db.prepare("INSERT OR REPLACE INTO entitlements VALUES (?, ?, ?)").run(key(subject), record.tier, record.expiresAt?.getTime() ?? null);
  }

  async merge(from: Subject, into: Subject, day: string) {
    if (from === into) return;
    this.transaction(() => {
      this.db.prepare(`
        INSERT INTO usage SELECT ?, day, action, count FROM usage WHERE subject = ? AND day = ?
        ON CONFLICT(subject, day, action) DO UPDATE SET count = count + excluded.count
      `).run(key(into), key(from), day);
      this.db.prepare("UPDATE pending SET subject = ? WHERE subject = ?").run(key(into), key(from));
      this.db.prepare(`
        INSERT INTO entitlements SELECT ?, tier, expiry FROM entitlements WHERE subject = ?
        ON CONFLICT(subject) DO UPDATE SET expiry = excluded.expiry WHERE excluded.expiry > expiry
      `).run(key(into), key(from));
      this.erase(from);
    });
  }

  private erase(subject: Subject) {
    for (const table of ["usage", "entitlements", "pending", "sessions"]) {
      this.db.prepare(`DELETE FROM ${table} WHERE subject = ?`).run(key(subject));
    }
  }

  async deleteSubject(subject: Subject) {
    this.transaction(() => this.erase(subject));
  }
}

export class InMemoryUsageStore extends SQLiteUsageStore {
  constructor() { super(":memory:"); }
}

export function utcDay(now = new Date()): string {
  return now.toISOString().slice(0, 10);
}

export function nextUtcMidnight(now = new Date()): Date {
  return new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate() + 1));
}
