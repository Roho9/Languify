import { execFileSync } from "node:child_process";
import { createCipheriv, createDecipheriv, createHash, randomBytes } from "node:crypto";
import { on } from "node:events";
import { mkdtempSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { DatabaseSync } from "node:sqlite";
import { afterEach, describe, expect, it } from "vitest";
import { WebSocket } from "ws";
import { Ledger } from "../scripts/pilot/ledger.js";
import { Pair } from "../scripts/pilot/pair.js";
import { Action, type Choice, type Member, Snapshot } from "../scripts/pilot/protocol.js";
import { buildPilot } from "../scripts/pilot/server.js";

const secret = () => randomBytes(32).toString("hex");
const a = secret(), b = secret();
const bearer = (token: string) => `Bearer ${token}`;
const digest = (token: string) => createHash("sha256").update(token).digest("hex");
const create = (path = ":memory:") => Ledger.create(path, digest(a), digest(b));
const booking = { language: "es", goal: "restaurant", role: "booking", helper: false } as const;
const host = { ...booking, role: "host", helper: true } as const;
const scoped = ({ room, ticket }: Snapshot) => ({ room, ticket });
function seek(s: Snapshot, choice: Choice) { return { ...scoped(s), action: "seek", ...choice } as const; }
function frame(epoch: number, sequence = 1) {
  const bytes = randomBytes(676);
  bytes.writeUInt32BE(epoch);
  bytes.writeUInt32BE(sequence, 4);
  return bytes;
}
// Mirror the Swift wire shape with random synthetic bytes. This is a
// transport check, with no speech, hardware, playback or key on the relay.
function seal(sender: Snapshot, key: Buffer, bytes: Buffer) {
  const header = frame(sender.epoch).subarray(0, 8);
  const nonce = randomBytes(12);
  const cipher = createCipheriv("chacha20-poly1305", key, nonce, { authTagLength: 16 });
  cipher.setAAD(Buffer.concat([Buffer.from(`Languify/pilot/1/${sender.room}/${sender.me}`), header]),
    { plaintextLength: bytes.length });
  return Buffer.concat([header, nonce, cipher.update(bytes), cipher.final(), cipher.getAuthTag()]);
}
function open(receiver: Snapshot, key: Buffer, bytes: Buffer) {
  const sender = receiver.me === "a" ? "b" : "a";
  const cipher = createDecipheriv("chacha20-poly1305", key, bytes.subarray(8, 20), { authTagLength: 16 });
  cipher.setAAD(Buffer.concat([Buffer.from(`Languify/pilot/1/${receiver.room}/${sender}`), bytes.subarray(0, 8)]),
    { plaintextLength: 640 });
  cipher.setAuthTag(bytes.subarray(-16));
  return Buffer.concat([cipher.update(bytes.subarray(20, -16)), cipher.final()]);
}

let cleanup: (() => void | Promise<void>)[] = [];
afterEach(async () => { for (const close of cleanup.reverse()) await close(); cleanup = []; });
function scratch() {
  const dir = mkdtempSync(join(tmpdir(), "test-pair-"));
  cleanup.push(() => rmSync(dir, { recursive: true, force: true }));
  return dir;
}

function fixture(ledger = create()) {
  cleanup.push(() => ledger.close());
  let now = Date.now();
  const pair = new Pair(ledger, () => now);
  pair.connect("a");
  pair.connect("b");
  const send = (id: Member, action: Exclude<Action["action"], "seek" | "accept">) =>
    pair.act(id, { ...scoped(pair.state(id)), action });
  function offer() {
    const crossed = seek(pair.state("b"), host);
    pair.act("a", seek(pair.state("a"), booking));
    pair.act("b", crossed);
  }
  function accept(own = true, other = true) {
    pair.act("a", { ...scoped(pair.state("a")), action: "accept", coaching: own });
    pair.act("b", { ...scoped(pair.state("b")), action: "accept", coaching: other });
  }
  function active() { offer(); accept(); send("a", "ready"); send("b", "ready"); }
  function finish() { send("a", "finish"); send("b", "finish"); }
  return { pair, send, offer, accept, active, finish, advance: (ms: number) => { now += ms; } };
}

describe("Private invitation, consent and admission", () => {
  it("rejects unknown fields, unsupported languages, topic collisions and implicit analysis", () => {
    const { pair } = fixture();
    const valid = seek(pair.state("a"), booking);
    for (const patch of [{ language: "en" }, { goal: "random" }, { role: "any" }, { text: "private" },
      { me: "b" }, { action: "accept" }, { coaching: true }]) {
      expect(Action.safeParse({ ...valid, ...patch }).success).toBe(false);
    }
    expect(Action.safeParse({ ...scoped(pair.state("a")), action: "accept" }).success).toBe(false);
  });

  it.each(["ta", "ml", "zh", "hi", "es", "ar", "fr"] as const)("accepts complementary %s roles", language => {
    const { pair } = fixture();
    pair.act("a", seek(pair.state("a"), { ...booking, language }));
    expect(pair.state("b").language).toBeUndefined();
    pair.act("b", seek(pair.state("b"), { ...host, language }));
    expect(pair.state("a")).toMatchObject({ language, phase: "offer", peer_helper: true });
  });

  it("refuses two helpers, same roles or mismatched languages and goals", () => {
    for (const choice of [booking, host, { ...host, language: "hi" }, { ...host, goal: "train" }] as const) {
      const { pair } = fixture();
      pair.act("a", seek(pair.state("a"), { ...booking, helper: choice === host }));
      pair.act("b", seek(pair.state("b"), choice));
      expect(pair.state("b").phase).toBe("waiting");
      expect(pair.state("a").peer_helper).toBe(false);
    }
  });

  it("deduplicates crossed invitations, same-side actions and invalid tickets", () => {
    const { pair, offer, send } = fixture();
    const stale = scoped(pair.state("a"));
    expect(pair.connect("a")).toBe(false);
    offer();
    const accept = { action: "accept", coaching: true } as const;
    expect(pair.act("a", { ...stale, ...accept })).toBe("self");
    expect(pair.act("a", { ...scoped(pair.state("b")), ...accept })).toBe("self");
    const valid = { ...scoped(pair.state("a")), ...accept };
    expect(pair.act("a", valid)).toBe("all");
    expect(pair.act("a", valid)).toBe("self");
    expect(send("b", "ready")).toBe("self");
    expect(pair.state("a")).toMatchObject({ phase: "offer", mine: true, coaching: false });
    expect(pair.mayForward("a", frame(0))).toBe(false);
  });

  it.each([[false, false], [true, false], [false, true], [true, true]])(
    "allows audio with coaching scoped to both choices %s %s", (a, b) => {
      const { pair, offer, accept, send } = fixture();
      offer(); accept(a, b); send("a", "ready");
      expect(pair.mayForward("a", frame(1))).toBe(false);
      send("b", "ready");
      expect(pair.state("a")).toMatchObject({ phase: "active", coaching: a && b });
      const { epoch } = pair.state("a");
      expect(pair.mayForward("a", frame(epoch, 0))).toBe(false);
      expect(pair.mayForward("a", frame(epoch, 2))).toBe(true);
      expect(pair.mayForward("a", frame(epoch, 2))).toBe(false);
      expect(pair.mayForward("a", frame(epoch, 1))).toBe(false);
      expect(pair.mayForward("b", frame(epoch, 1))).toBe(true);
      expect(pair.mayForward("a", Buffer.alloc(4097))).toBe(false);
      expect(send("a", "repeat")).toBe("repeat");
      expect(send("a", "slower")).toBe("self");
    });

  it("drops analysis and stale media on reconnect, requires two fresh confirmations within the original cap", () => {
    const { pair, active, advance, send } = fixture();
    active();
    const old = pair.state("a");
    advance(290_000);
    pair.disconnect("a");
    expect(pair.state("b")).toMatchObject({ phase: "reconnect", coaching: false, peer_online: false });
    expect(send("b", "ready")).toBe("self");
    pair.connect("a");
    expect(pair.act("a", { ...scoped(old), action: "ready" })).toBe("self");
    send("b", "ready");
    expect(pair.mayForward("a", frame(old.epoch))).toBe(false);
    send("a", "ready");
    expect(pair.mayForward("a", frame(old.epoch))).toBe(false);
    expect(pair.mayForward("a", frame(pair.state("b").epoch))).toBe(true);
    expect(pair.state("b")).toMatchObject({ phase: "active", coaching: false, expires: old.expires });
    advance(10_000);
    expect(pair.mayForward("a", frame(pair.state("b").epoch, 2))).toBe(false);
    expect(pair.tick()).toBe(true);
    expect(pair.state("b").phase).toBe("discarded");
  });

  it("expires an invitation and reconnect attempt even when a ticket looked valid", () => {
    const { pair, offer, advance, active } = fixture();
    offer();
    const old = scoped(pair.state("b"));
    advance(60_000);
    pair.act("b", { ...old, action: "accept", coaching: true });
    expect(pair.state("a").phase).toBe("discarded");
    active(); pair.disconnect("a"); advance(30_000);
    expect(pair.tick()).toBe(true);
    pair.connect("a");
    expect(pair.state("a").language).toBeUndefined();
  });

  it.each(["revoke", "discard"] as const)("prioritizes %s over simultaneous finish and ignores old actions", action => {
    const { pair, send, active } = fixture();
    active();
    const old = scoped(pair.state("a"));
    send("a", "finish");
    expect(pair.mayForward("b", frame(pair.state("b").epoch))).toBe(false);
    expect(pair.act("a", { ...old, action })).toBe("all");
    expect(send("b", "finish")).toBe("self");
    expect(pair.state("a")).toMatchObject({ phase: "discarded", coaching: false });
    active();
    expect(pair.act("a", { ...old, action })).toBe("self");
    expect(pair.act("a", { ...old, action: "finish" })).toBe("self");
    expect(pair.state("a").phase).toBe("active");
  });

  it("never reissues finished coaching to a new socket", () => {
    const { pair, active, finish } = fixture();
    active(); finish();
    pair.disconnect("a");
    pair.connect("a");
    expect(pair.state("a")).toMatchObject({ phase: "lobby", coaching: false, mine: false });
    expect(pair.state("a").language).toBeUndefined();
    expect(pair.state("b")).toMatchObject({ phase: "finished", coaching: true });
  });

  it.each([false, true])("cancels only the repeat, rejects its replay and supports a fresh seek (reconnect %s)", reconnect => {
    const { pair, active, finish } = fixture();
    active(); finish();
    const review = pair.state("b");
    pair.act("a", seek(pair.state("a"), booking));
    const cancel = { ...scoped(pair.state("a")), action: "discard" } as const;
    pair.act("a", cancel);
    expect(pair.state("a")).toMatchObject({ phase: "lobby", coaching: false, mine: false, expires: 0 });
    expect(pair.state("a").language).toBeUndefined();
    expect(pair.state("a").ticket).not.toBe(cancel.ticket);
    expect(pair.state("b")).toEqual(review);
    if (reconnect) {
      pair.disconnect("a");
      pair.connect("a");
    }
    pair.act("a", cancel);
    expect(pair.state("b")).toEqual(review);
    pair.act("a", seek(pair.state("a"), booking));
    pair.act("a", cancel);
    expect(pair.state("a").phase).toBe("waiting");
    pair.act("b", seek(review, host));
    expect(pair.state("a").phase).toBe("offer");
    pair.act("a", cancel);
    expect(pair.state("b").phase).toBe("offer");
  });

  it("bounds a repeat by two minutes and the existing review deadline", () => {
    const { pair, active, finish, advance } = fixture();
    active(); finish();
    const review = pair.state("b");
    pair.act("a", seek(pair.state("a"), booking));
    expect(pair.state("a").expires).toBe(review.expires - 180_000);
    advance(120_000);
    expect(pair.tick()).toBe(true);
    expect(pair.state("a")).toMatchObject({ phase: "lobby", mine: false, coaching: false });
    expect(pair.state("b")).toEqual(review);
    advance(170_000);
    pair.act("a", seek(pair.state("a"), booking));
    expect(pair.state("a").expires).toBe(review.expires);
    advance(10_000);
    expect(pair.tick()).toBe(true);
    expect(pair.state("a").phase).toBe("discarded");
    expect(pair.state("b").phase).toBe("discarded");
  });

  it("processes the peer's simultaneous seek or withdrawal as a repeat expires", () => {
    for (const withdraw of [false, true]) {
      const { pair, active, finish, advance, send } = fixture();
      active(); finish();
      pair.act("a", seek(pair.state("a"), booking));
      advance(120_000);
      if (withdraw) {
        send("b", "revoke");
        expect(pair.state("a").phase).toBe("discarded");
        expect(pair.state("b").phase).toBe("discarded");
      } else {
        pair.act("b", seek(pair.state("b"), host));
        expect(pair.state("a").phase).toBe("lobby");
        expect(pair.state("b").phase).toBe("waiting");
        pair.act("a", seek(pair.state("a"), booking));
        expect(pair.state("b").phase).toBe("offer");
      }
    }
  });

  it("withdraws both sides even with a pending repeat", () => {
    const { pair, active, finish, send } = fixture();
    active(); finish();
    pair.act("b", seek(pair.state("b"), host));
    send("b", "revoke");
    expect(pair.state("a")).toMatchObject({ phase: "discarded", coaching: false });
    expect(pair.state("b")).toMatchObject({ phase: "discarded", coaching: false });
  });

  it.each([false, true])("honors the exact waiting cancellation crossing a second seek (compatible %s)", compatible => {
    const { pair, active, finish } = fixture();
    active(); finish();
    pair.act("b", seek(pair.state("b"), host));
    const cancel = { ...scoped(pair.state("b")), action: "discard" } as const;
    pair.act("a", seek(pair.state("a"), compatible ? booking : host));
    expect(pair.state("a").phase).toBe(compatible ? "offer" : "waiting");
    if (compatible) pair.act("a", { ...scoped(pair.state("a")), action: "accept", coaching: false });
    pair.act("b", cancel);
    expect(pair.state("a").phase).toBe("discarded");
    expect(pair.state("b").phase).toBe("discarded");
  });

  it("expires a crossed cancellation when its sender accepts the next offer", () => {
    const { pair, active, finish } = fixture();
    active(); finish();
    pair.act("a", seek(pair.state("a"), booking));
    const cancel = { ...scoped(pair.state("a")), action: "discard" } as const;
    pair.act("b", seek(pair.state("b"), host));
    pair.act("a", { ...scoped(pair.state("a")), action: "accept", coaching: true });
    pair.act("a", cancel);
    expect(pair.state("a")).toMatchObject({ phase: "offer", mine: true });
  });

  it("requires two finishes and preserves private review until mutual reuse", () => {
    const { pair, send, active } = fixture();
    active();
    const old = pair.state("b");
    send("a", "finish");
    expect(send("a", "finish")).toBe("self");
    expect(pair.state("b").phase).toBe("finishing");
    pair.act("b", { ...scoped(old), action: "finish" });
    const review = pair.state("b");
    expect(review).toMatchObject({ phase: "finished", coaching: true });
    pair.act("a", seek(pair.state("a"), { ...booking, language: "fr" }));
    expect(pair.state("a")).toMatchObject({ phase: "waiting", coaching: false, language: "fr" });
    expect(pair.state("b")).toEqual(review);
    pair.act("b", seek(review, { ...host, language: "fr" }));
    expect(pair.state("b")).toMatchObject({ language: "fr", phase: "offer", coaching: false });
    expect(pair.state("b").room).not.toEqual(old.room);
  });
});

describe("Safety and erasure", () => {
  it.each(["report", "block", "delete"] as const)("persists %s and denies old admission across restart", reason => {
    const path = join(scratch(), "pair.sqlite");
    const ledger = create(path);
    const pair = new Pair(ledger);
    pair.connect("a"); pair.connect("b");
    const old = pair.state("a");
    pair.act("a", { ...scoped(old), action: reason });
    expect(pair.state("a").phase).toBe(reason === "delete" ? "deleted" : "blocked");
    expect(pair.state("b")).toMatchObject({ phase: "blocked", peer_online: false });
    ledger.close();
    const restored = Ledger.open(path);
    expect(restored.authenticate(bearer(a))).toBe(reason === "delete" ? undefined : "a");
    const restarted = new Pair(restored);
    restarted.connect("b");
    expect(restarted.act("b", seek(old, booking))).toBe("self");
    expect(restarted.act("b", seek(restarted.state("b"), booking))).toBe("self");
    expect(restarted.mayForward("a", frame(1))).toBe(false);
    restored.close();
  });

  it("blocks in the first seconds, never forwards another frame and also accepts reports afterward", () => {
    for (const after of [true, false]) {
      const { pair, send, active, finish } = fixture();
      active();
      const { epoch } = pair.state("b");
      if (after) finish();
      send("b", "report");
      expect(pair.state("a").phase).toBe("blocked");
      expect(pair.mayForward("b", frame(epoch))).toBe(false);
      expect(pair.state("a").language).toBeUndefined();
    }
  });

  it("purges dated reports without losing the pair stop", () => {
    const path = join(scratch(), "pair.sqlite");
    const ledger = create(path);
    ledger.stop("b", "report"); ledger.stop("b", "delete"); ledger.close();
    const first = new DatabaseSync(path);
    expect(first.prepare("SELECT report_day FROM seats WHERE seat='b'").get()?.report_day).toBeGreaterThan(0);
    first.exec("UPDATE seats SET report_day=report_day-30");
    first.close();
    Ledger.open(path).close();
    const second = new DatabaseSync(path);
    expect(second.prepare("SELECT * FROM seats WHERE seat='b'").get()).toEqual({
      seat: "b", stopped: 1, verifier: null, report_day: null,
    });
    second.close();
  });
});

// Temporary trust root confined to a single test. No device, traffic outside
// loopback, real audio, Keychain mutation, or shared secrets in the repository.
function credentials() {
  const dir = scratch();
  const key = join(dir, "key");
  const cert = join(dir, "cert");
  execFileSync("openssl", ["req", "-x509", "-nodes", "-newkey", "rsa:2048", "-days", "1",
    "-subj", "/CN=127.0.0.1", "-addext", "subjectAltName=IP:127.0.0.1", "-keyout", key, "-out", cert],
  { stdio: "ignore" });
  return { cert: readFileSync(cert), key: readFileSync(key) };
}

async function exerciseSockets(loopback: boolean) {
  const tls = credentials();
  const { app, disable } = await buildPilot(create(), tls);
  cleanup.push(async () => { disable(); await app.close(); });
  const url = loopback ? (await app.listen({ host: "127.0.0.1", port: 0 })).replace("https:", "wss:") : "";
  async function connect(token: string) {
    const headers = { authorization: bearer(token), host: "127.0.0.1" };
    let messages: ReturnType<typeof on>;
    function subscribe(ws: WebSocket) {
      messages = on(ws, "message", { signal: AbortSignal.timeout(3_000), close: ["close"] });
    }
    const socket = loopback
      ? new WebSocket(url + "/pilot", { headers, ca: tls.cert })
      : await app.injectWS("/pilot", { headers }, { onInit: subscribe });
    if (loopback) subscribe(socket);

    const next = async () => {
      const result = await messages.next();
      if (result.done) throw Error("Early close");
      return result.value;
    };
    return {
      send(value: Action | Buffer) { socket.send(Buffer.isBuffer(value) ? value : JSON.stringify(value)); },
      async state(phase: Snapshot["phase"]) {
        for (let i = 0; i < 10; i++) {
          const [raw, binary] = await next();
          expect(binary).toBe(false);
          const value = Snapshot.parse(JSON.parse(raw.toString()));
          if (value.phase === phase) return value;
        }
        throw Error("Missing transition");
      },
      async media() {
        const [raw, binary] = await next();
        expect(binary).toBe(true);
        return raw;
      },
    };
  }

  if (!loopback) await expect(connect(secret())).rejects.toThrow("403");
  const left = await connect(a);
  const initial = await left.state("lobby");
  if (!loopback) await expect(connect(a)).rejects.toThrow("403");
  const right = await connect(b);
  left.send(seek(initial, booking));
  right.send(seek(await right.state("lobby"), host));
  for (const side of [left, right]) {
    side.send({ ...scoped(await side.state("offer")), action: "accept", coaching: true });
  }
  left.send(frame(1)); // Premature media must never reach the waiting endpoint.
  left.send({ ...scoped(await left.state("ready")), action: "ready" });
  expect((await left.state("ready")).mine).toBe(true);
  right.send({ ...scoped(await right.state("ready")), action: "ready" });
  const call = await left.state("active");
  const other = await right.state("active");
  expect(other.room).toBe(call.room);
  expect(other.ticket).not.toBe(call.ticket);
  const key = randomBytes(32), l = randomBytes(640), r = randomBytes(640);
  const outgoing = seal(call, key, l);
  left.send(outgoing); left.send(outgoing); right.send(seal(other, key, r));
  expect(open(other, key, await right.media())).toEqual(l);
  expect(open(call, key, await left.media())).toEqual(r);
  left.send({ ...scoped(call), action: "repeat" });
  expect((await right.state("active")).signal).toBe("repeat");
  right.send({ ...scoped(other), action: "finish" });
  expect((await left.state("finishing")).mine).toBe(false);
  left.send(frame(call.epoch, 2));
  left.send({ ...scoped(call), action: "finish" });
  const done = await right.state("finished");
  expect(done.coaching).toBe(true);
  right.send({ ...scoped(done), action: "report" });
  expect((await left.state("blocked")).coaching).toBe(false);
  disable();
  if (!loopback) await expect(connect(secret())).rejects.toThrow("503");
}

it("relays opaque frames through two authenticated Fastify WebSockets", () => exerciseSockets(false));
if (process.env.PILOT_LOOPBACK_TEST === "1") {
  it("relays over trusted WSS between two loopback clients", () => exerciseSockets(true));
}
