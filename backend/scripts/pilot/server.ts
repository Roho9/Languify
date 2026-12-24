import websocket from "@fastify/websocket";
import Fastify from "fastify";
import type { WebSocket } from "ws";
import { Ledger } from "./ledger.js";
import { Pair } from "./pair.js";
import { Action, type Member, members, peer } from "./protocol.js";

interface Endpoint { socket: WebSocket; lastPong: number }

// Separate development entrypoint. No guest API, identity fallback, media
// decryption, analytics, provider credentials or production listener.
export async function buildPilot(ledger: Ledger, tls: { cert: Buffer; key: Buffer }) {
  const app = Fastify({
    https: { ...tls, minVersion: "TLSv1.2" }, logger: false,
    bodyLimit: 1024, requestTimeout: 5_000, connectionTimeout: 10_000,
  });
  await app.register(websocket, {
    options: { maxPayload: 4096, perMessageDeflate: false },
    errorHandler: (_, socket) => socket.terminate(),
  });

  const pair = new Pair(ledger);
  const endpoints = new Map<Member, Endpoint>();
  let enabled = true;
  function disable() {
    enabled = false;
    for (const { socket } of endpoints.values()) socket.terminate();
    endpoints.clear();
  }
  function notify(id: Member, signal?: "repeat" | "slower") {
    const socket = endpoints.get(id)?.socket;
    if (!socket || socket.readyState !== socket.OPEN) return;
    if (socket.bufferedAmount > 16_384) return socket.terminate();
    socket.send(JSON.stringify(pair.state(id, signal)));
  }
  function publish() { for (const id of members) notify(id); }

  let window = 0, requests = 0;
  app.get("/pilot", {
    websocket: true,
    preValidation: async (request, reply) => {
      const second = Math.floor(Date.now() / 1000);
      if (window !== second) { window = second; requests = 0; }
      reply.header("Cache-Control", "no-store");
      if (!enabled || ++requests > 10) return reply.code(503).send();
      const id = ledger.authenticate(request.headers.authorization);
      if (!request.ws || request.raw.url !== "/pilot" || !id || endpoints.has(id)) {
        return reply.code(403).send();
      }
    },
  }, (socket, request) => {
    const id = ledger.authenticate(request.headers.authorization);
    if (!enabled || !id || !pair.connect(id)) return socket.terminate();
    const endpoint = { socket, lastPong: Date.now() };
    endpoints.set(id, endpoint);

    let bucket = 0, packets = 0, actions = 0;
    socket.on("pong", () => { endpoint.lastPong = Date.now(); });
    socket.once("close", () => {
      if (endpoints.get(id) !== endpoint) return;
      endpoints.delete(id);
      pair.disconnect(id);
      notify(peer(id));
    });
    socket.on("message", (frame, binary) => {
      if (!enabled || endpoints.get(id) !== endpoint || socket.readyState !== socket.OPEN) return;
      const second = Math.floor(Date.now() / 1000);
      if (bucket !== second) { bucket = second; packets = actions = 0; }
      if (!Buffer.isBuffer(frame) || ++packets > 160) return socket.terminate();
      if (binary) {
        const recipient = endpoints.get(peer(id))?.socket;
        if (recipient && recipient.readyState === recipient.OPEN && recipient.bufferedAmount < 8192 &&
            pair.mayForward(id, frame)) recipient.send(frame, { binary: true, compress: false });
        return;
      }

      if (++actions > 16 || frame.length > 1024) return socket.terminate();
      let action: Action;
      try {
        action = Action.parse(JSON.parse(frame.toString("utf8")));
      } catch {
        return socket.terminate();
      }
      try {
        const result = pair.act(id, action);
        if (result === "all") publish();
        else if (result === "self") notify(id);
        else notify(peer(id), result);
        if (action.action === "delete") socket.close(1000);
      } catch {
        // A safety write failed. Stop all grants, require operator recovery.
        disable();
      }
    });
    publish();
  });

  let lastPing = Date.now(), lastPurge = Date.now();
  const timer = setInterval(() => {
    if (!enabled) return;
    const now = Date.now();
    if (pair.tick()) publish();
    if (now - lastPing >= 3_000) {
      for (const { socket, lastPong } of endpoints.values()) {
        if (now - lastPong >= 9_000) socket.terminate();
        else if (socket.readyState === socket.OPEN) socket.ping();
      }
      lastPing = now;
    }
    if (now - lastPurge >= 3_600_000) {
      try { ledger.purgeReports(); } catch { disable(); }
      lastPurge = now;
    }
  }, 250).unref();
  app.addHook("onClose", async () => { clearInterval(timer); ledger.close(); });
  await app.ready();
  return { app, disable };
}
