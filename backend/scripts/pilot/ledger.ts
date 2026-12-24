import { createHash, timingSafeEqual } from "node:crypto";
import { existsSync } from "node:fs";
import { DatabaseSync } from "node:sqlite";
import { type Member, members } from "./protocol.js";

// Fixed pair, never reuse a slot. Only the verifier, an irreversible pairing
// stop and a coarse report date can persist. No timeline of calls.
export class Ledger {
  private constructor(private readonly db: DatabaseSync) {
    // Only one process may issue live grants for this pair.
    db.exec("PRAGMA locking_mode=EXCLUSIVE; BEGIN EXCLUSIVE; COMMIT");
    if (db.prepare("SELECT 1 FROM seats").all().length !== 2) throw Error("Invalid roster");
    this.purgeReports();
  }

  static create(path: string, a: string, b: string) {
    if (a === b || ![a, b].every(v => /^[0-9a-f]{64}$/.test(v))) throw Error("Invalid verifiers");
    const db = new DatabaseSync(path);
    db.exec(`PRAGMA secure_delete=ON;
      BEGIN EXCLUSIVE;
      CREATE TABLE seats (
        seat TEXT PRIMARY KEY CHECK (seat IN ('a','b')),
        verifier TEXT UNIQUE,
        stopped INTEGER NOT NULL DEFAULT 0 CHECK (stopped IN (0,1)),
        report_day INTEGER
      );`);
    db.prepare("INSERT INTO seats(seat,verifier) VALUES ('a', ?), ('b', ?)").run(a, b);
    db.exec("COMMIT");
    return new Ledger(db);
  }

  static open(path: string) {
    if (!existsSync(path)) throw Error("Missing roster");
    const db = new DatabaseSync(path);
    db.exec("PRAGMA secure_delete=ON");
    return new Ledger(db);
  }

  get stopped() {
    return !!this.db.prepare("SELECT 1 FROM seats WHERE stopped OR verifier IS NULL").get();
  }

  authenticate(header: string | undefined): Member | undefined {
    if (!header || !/^Bearer [0-9a-f]{64}$/.test(header)) return;
    const digest = createHash("sha256").update(header.slice(7)).digest();
    let matched: Member | undefined;
    for (const seat of members) {
      const verifier = this.db.prepare("SELECT verifier FROM seats WHERE seat=?").get(seat)?.verifier;
      if (typeof verifier === "string" && timingSafeEqual(digest, Buffer.from(verifier, "hex"))) matched = seat;
    }
    return matched;
  }

  stop(id: Member, reason: "block" | "report" | "delete") {
    // Deletion revokes the original bearer immediately. A safety report is
    // independent of account lifetime and never contains words from the call.
    const update = reason === "delete" ? ", verifier=NULL"
      : reason === "report" ? ", report_day=COALESCE(report_day, unixepoch()/86400)" : "";
    this.db.prepare(`UPDATE seats SET stopped=1${update} WHERE seat=?`).run(id);
  }

  purgeReports() {
    this.db.exec("UPDATE seats SET report_day=NULL WHERE report_day <= unixepoch()/86400 - 30");
  }

  close() { this.db.close(); }
}
