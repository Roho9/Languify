import { randomBytes, randomUUID } from "node:crypto";
import { Ledger } from "./ledger.js";
import { type Action, type Choice, type Member, members, peer, Snapshot } from "./protocol.js";

type Seats<T> = Record<Member, T>;
type Phase = Snapshot["phase"];
type Signal = NonNullable<Snapshot["signal"]>;
const ticket = () => randomBytes(16).toString("hex");

// Synchronous single pair. The authenticated socket supplies the actor, never JSON.
// An action either updates both snapshots, returns only fresh state to its
// sender, or privately prompts the peer to repeat / slow down.
export class Pair {
  private phase: Phase;
  private room = randomUUID();
  private epoch = 0;
  private expires = 0;
  private callDeadline = 0;
  private choices: Partial<Seats<Choice>> = {};
  private repeat: Partial<Seats<Choice>> = {};
  private consent: Partial<Seats<boolean>> = {};
  private readonly online = new Set<Member>();
  private readonly acted = new Set<Member>();
  private readonly deleted = new Set<Member>();
  private readonly departed = new Set<Member>();
  private readonly tickets = { a: ticket(), b: ticket() };
  private readonly sequence = { a: 0, b: 0 };
  private readonly lastSignal = { a: 0, b: 0 };

  constructor(private readonly ledger: Ledger, private readonly now = Date.now) {
    this.phase = ledger.stopped ? "blocked" : "lobby";
  }

  private enter(phase: Phase, ttl = 0) {
    this.phase = phase;
    this.departed.clear();
    this.acted.clear();
    this.expires = ttl ? this.now() + ttl : 0;
    for (const id of members) this.tickets[id] = ticket();
  }

  private end(phase: "blocked" | "discarded") {
    this.room = randomUUID();
    this.choices = {};
    this.repeat = {};
    this.consent = {};
    this.enter(phase);
  }

  connect(id: Member) {
    if (this.online.has(id) || this.deleted.has(id)) return false;
    this.online.add(id);
    this.tickets[id] = ticket();
    return true;
  }

  disconnect(id: Member) {
    if (!this.online.delete(id)) return;
    if (this.phase === "finished") {
      this.departed.add(id);
      delete this.repeat[id];
      this.acted.delete(id);
      if (!this.online.size) this.end("discarded");
      return;
    }
    if (this.phase === "active" || this.phase === "reconnect") {
      // Old local speech must be discarded even on successful reconnection.
      this.consent = {};
      const until = this.phase === "active" ? this.callDeadline : this.expires;
      this.enter("reconnect", 30_000);
      this.expires = Math.min(until, this.expires);
    } else if (["offer", "ready", "finishing"].includes(this.phase) ||
               (this.phase === "waiting" && this.choices[id])) {
      this.end("discarded");
    }
  }

  tick() {
    if (!this.expires || this.now() < this.expires) return false;
    this.end("discarded");
    return true;
  }

  state(id: Member, signal?: Signal): Snapshot {
    const other = peer(id);
    const blocked = this.phase === "blocked";
    const phase = this.deleted.has(id) ? "deleted" : this.departed.has(id) ? "lobby" : this.repeat[id] ? "waiting"
      : this.phase === "waiting" && !this.choices[id] ? "lobby" : this.phase;
    return Snapshot.parse({
      phase, me: id, room: this.room, ticket: this.tickets[id], epoch: this.epoch,
      mine: this.acted.has(id), expires: this.expires, ...(phase === "lobby" ? {} : this.repeat[id] ?? this.choices[id]),
      peer_online: !blocked && this.online.has(other),
      peer_helper: !!(this.choices[id] && phase !== "lobby" && phase !== "waiting" && this.choices[other]?.helper),
      coaching: !!(phase !== "lobby" && !this.repeat[id] && this.consent.a && this.consent.b),
      ...(signal && { signal }),
    });
  }

  private seek(id: Member, { language, goal, role, helper }: Choice) {
    if (this.phase === "finished") {
      this.departed.delete(id);
      this.repeat[id] = { language, goal, role, helper };
      this.acted.add(id);
      if (!this.repeat[peer(id)]) return; // Preserve the peer's private review.
      this.choices = this.repeat;
      this.repeat = {};
      this.consent = {};
      this.room = randomUUID();
      this.phase = "waiting";
      this.expires = this.now() + 120_000;
    }
    if (this.phase === "lobby" || this.phase === "discarded") {
      // Keep the other unused lobby ticket for simultaneous seeks.
      this.phase = "waiting";
      this.expires = this.now() + 120_000;
    }
    this.acted.add(id);
    this.choices[id] = { language, goal, role, helper };
    const other = this.choices[peer(id)];
    if (other && other.language === language && other.goal === goal &&
        other.role !== role && !(helper && other.helper)) {
      this.enter("offer", 60_000);
    }
  }

  act(id: Member, command: Action): "all" | "self" | Signal {
    if (!this.online.has(id) || this.deleted.has(id)) return "self";
    const { action, room } = command;
    const expired = this.tick();
    // A safety stop applies to this fixed pair even across a simultaneous
    // phase change. It cannot grant access, reveal content or enable analysis.
    if (action === "delete" && (this.tickets[id] !== command.ticket || room !== this.room)) return "self";
    if (action === "block" || action === "report" || action === "delete") {
      this.end("blocked");
      this.ledger.stop(id, action);
      if (action === "delete") this.deleted.add(id);
      return "all";
    }
    if (expired) return "all";
    if (this.phase === "blocked" || room !== this.room) return "self";
    if (action === "discard" || action === "revoke") {
      this.end("discarded");
      return "all";
    }
    if (this.tickets[id] !== command.ticket || this.acted.has(id)) return "self";

    switch (action) {
      case "seek":
        if (!["lobby", "waiting", "discarded", "finished"].includes(this.phase)) return "self";
        this.seek(id, command);
        break;
      case "accept":
        if (this.phase !== "offer") return "self";
        this.consent[id] = command.coaching;
        this.acted.add(id);
        if (this.acted.size === 2) this.enter("ready", 60_000);
        break;
      case "ready":
        if ((this.phase !== "ready" && this.phase !== "reconnect") || this.online.size !== 2) return "self";
        this.acted.add(id);
        if (this.acted.size === 2) {
          if (this.phase === "ready") this.callDeadline = this.now() + 300_000;
          this.enter("active");
          this.expires = this.callDeadline;
          this.epoch++;
          this.sequence.a = this.sequence.b = 0;
        }
        break;
      case "repeat":
      case "slower":
        if (this.phase !== "active" || this.now() - this.lastSignal[id] < 1500) return "self";
        this.lastSignal[id] = this.now();
        return action;
      case "finish":
        if (this.phase === "active") {
          // Immediately end the relay. Retain the other ticket only for the
          // matching confirmation, so two simultaneous finishes succeed.
          this.phase = "finishing";
          this.expires = this.now() + 60_000;
          this.acted.add(id);
        } else if (this.phase === "finishing") this.enter("finished", 300_000);
        else return "self";
        break;
    }
    this.tickets[id] = ticket();
    return "all";
  }

  mayForward(id: Member, frame: Buffer) {
    if (this.phase !== "active" || this.online.size !== 2 || this.now() >= this.expires ||
        frame.length !== 676 || frame.readUInt32BE(0) !== this.epoch) return false;
    const next = frame.readUInt32BE(4);
    if (next <= this.sequence[id]) return false;
    this.sequence[id] = next;
    return true;
  }
}
