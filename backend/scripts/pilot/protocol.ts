import { z } from "zod";
import { Language } from "../../src/schemas.js";

const member = z.enum(["a", "b"]);
export type Member = z.infer<typeof member>;
export const members = member.options;
export const peer = (id: Member) => id === "a" ? "b" : "a";

const scope = { room: z.uuid(), ticket: z.string().regex(/^[a-f0-9]{32}$/) };
const choice = z.strictObject({
  language: Language, goal: z.enum(["restaurant", "train"]),
  role: z.enum(["booking", "host"]), helper: z.boolean(),
});
export type Choice = z.infer<typeof choice>;

export const Action = z.discriminatedUnion("action", [
  z.strictObject({ ...scope, action: z.literal("seek"), ...choice.shape }),
  z.strictObject({ ...scope, action: z.literal("accept"), coaching: z.boolean() }),
  z.strictObject({ ...scope, action: z.enum([
    "ready", "repeat", "slower", "finish", "discard", "revoke", "block", "report", "delete",
  ]) }),
]);
export type Action = z.infer<typeof Action>;

export const Snapshot = z.strictObject({
  ...scope, ...choice.partial().shape,
  phase: z.enum(["lobby", "waiting", "offer", "ready", "reconnect", "active",
    "finishing", "finished", "discarded", "blocked", "deleted"]),
  me: member, mine: z.boolean(), peer_online: z.boolean(), peer_helper: z.boolean(),
  coaching: z.boolean(), expires: z.int().nonnegative(), epoch: z.uint32(),
  signal: z.enum(["repeat", "slower"]).optional(),
});
export type Snapshot = z.infer<typeof Snapshot>;
