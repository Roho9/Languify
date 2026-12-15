import { PROMPT_VERSION } from "./ai/prompts.js";
import { timingSafeEqual } from "node:crypto";
import Fastify, { type FastifyReply, type FastifyRequest } from "fastify";
import rateLimit from "@fastify/rate-limit";
import { z } from "zod";
import { ConcurrencyLimiter, Overloaded } from "./ai/limiter.js";
import { AIProviderError, type LanguageAI } from "./ai/provider.js";
import { AppleIdentityVerifier, TokenService, type Subject } from "./auth/tokens.js";
import type { TransactionVerifier } from "./entitlements.js";
import type { Feature, MeteredAction, PlanCatalog, Tier } from "./quota/plans.js";
import { nextUtcMidnight, utcDay, type UsageStore } from "./quota/store.js";
import { explainWithRetrieval, retrieve } from "./rewind/pipeline.js";
import { ExplainRequest, LessonRequest, SuggestionsRequest, TutorRequest } from "./schemas.js";

export interface AppDeps {
  ai: LanguageAI;
  tokens: TokenService;
  apple: AppleIdentityVerifier;
  store: UsageStore;
  catalog: PlanCatalog;
  transactions: TransactionVerifier;
  logLevel?: string;
  /** Bounds concurrent AI calls; omit for no limit. */
  aiLimiter?: ConcurrencyLimiter;
  /** Where logs go (defaults to stdout). Lets tests inspect real log output. */
  logStream?: NodeJS.WritableStream;
  /** Phonetic candidate retrieval before the model (default on). */
  phoneticRetrieval?: boolean;
  /** Requests per minute per subject. Default 60. Raised only by load tests. */
  rateLimitPerMinute?: number;
  now?: () => Date;
  /** Private gateway must authenticate the installation before forwarding. */
  ingressSecret?: string;
  /** Public release gates pending Apple revocation and transaction binding. */
  guestOnly?: boolean;
}

/** ISO 8601 without milliseconds, which Foundation's `.iso8601` strategy requires. */
export function iso(d: Date): string {
  return d.toISOString().replace(/\.\d{3}Z$/, "Z");
}

declare module "fastify" {
  interface FastifyRequest {
    subject?: Subject;
  }
}

/**
 * Builds the HTTP API. Logging never includes request bodies: they contain
 * transcripts of private conversations.
 */
export async function buildApp(deps: AppDeps) {
  const now = deps.now ?? (() => new Date());
  const app = Fastify({
    logger: deps.logLevel === "silent" ? false : { level: deps.logLevel ?? "info", redact: ["req.headers.authorization"], ...(deps.logStream ? { stream: deps.logStream } : {}) },
    bodyLimit: 256 * 1024,
    requestTimeout: 15_000,
    logController: new Fastify.LogController({ disableRequestLogging: true }),
    requestIdHeader: false,
    trustProxy: deps.ingressSecret ? (_ip, hop) => hop === 0 : false,
  });

  // Avoid framework URL/error logging. Raw URLs, parser diagnostics and
  // client-supplied request IDs can all contain private text.
  app.setNotFoundHandler((_req, reply) => reply.code(404).send({ error: "not_found" }));
  app.setErrorHandler((error, req, reply) => {
    const code = (error as { statusCode?: number }).statusCode;
    if (code === 429) return reply.code(429).send({ error: "rate_limited" });
    if (code && code >= 400 && code < 500) return reply.code(code).send({ error: "invalid_request" });
    req.log.error("internal request error");
    return reply.code(500).send({ error: "internal" });
  });
  app.addHook("onRequest", async (req, reply) => {
    reply.header("cache-control", "no-store");
    if (deps.ingressSecret && req.routeOptions.url !== "/healthz") {
      const supplied = Buffer.from(String(req.headers["x-languify-ingress"] ?? ""));
      const expected = Buffer.from(deps.ingressSecret);
      if (supplied.length !== expected.length || !timingSafeEqual(supplied, expected)) {
        return reply.code(401).send({ error: "unauthorized" });
      }
    }
  });
  app.addHook("onResponse", async (req, reply) => {
    req.log.info({ route: req.routeOptions.url ?? "unknown", status: reply.statusCode, ms: Math.round(reply.elapsedTime) }, "response");
  });

  await app.register(rateLimit, {
    global: true,
    max: deps.rateLimitPerMinute ?? 60,
    timeWindow: "1 minute",
    // Authenticate private routes before rate limiting. All tokens for a
    // subject share one bucket. Unauthenticated requests use the source IP.
    hook: "preHandler",
    keyGenerator: (req) => req.subject ?? req.ip,
  });

  // Keep invalid or missing tokens subject to an IP cap before JWT work.
  const boundaryLimit = app.createRateLimit({
    keyGenerator: (req) => req.ip, max: (deps.rateLimitPerMinute ?? 60) * 3, timeWindow: "1 minute",
  });

  // ---- helpers

  async function authenticate(req: FastifyRequest, reply: FastifyReply) {
    const header = req.headers.authorization ?? "";
    const token = header.startsWith("Bearer ") ? header.slice(7) : "";
    const session = token ? await deps.tokens.inspect(token) : null;
    if (!session) return reply.code(401).send({ error: "unauthorized" });
    if (!session.active) {
      if (req.method === "DELETE" && req.routeOptions.url === "/v1/account") return reply.code(204).send();
      return reply.code(401).send({ error: "unauthorized" });
    }
    req.subject = session.subject;
  }

  async function tierOf(subject: Subject): Promise<Tier> {
    const ent = await deps.store.getEntitlement(subject);
    if (!ent || ent.tier === "free") return "free";
    if (ent.expiresAt && ent.expiresAt <= now()) return "free";
    return ent.tier;
  }

  /** Reserve against the UTC day of admission, even if the call crosses
   * midnight. Roll back on validation, overload, timeout or provider error. */
  async function metered<T>(req: FastifyRequest, reply: FastifyReply, action: MeteredAction, feature: Feature,
                            task: () => Promise<T>, billable: (result: T) => boolean = () => true) {
    const subject = req.subject!;
    const plan = deps.catalog.plans[await tierOf(subject)];
    const limit = plan.daily_limits[action] ?? 0;
    if (!plan.features.includes(feature) || limit <= 0) return reply.code(403).send({ error: "feature_locked", feature });
    const admitted = now();
    const reservation = deps.store.reserve(subject, utcDay(admitted), action, limit);
    if (!reservation) {
      return reply.code(402).send({ error: "quota_exceeded", action, limit, resets_at: iso(nextUtcMidnight(admitted)) });
    }
    let charge = false;
    try {
      const result = await limited(async () => {
        // A queued call may have been deleted before a model slot opened.
        if (req.raw.socket.destroyed || !(await deps.tokens.verify(req.headers.authorization!.slice(7)))) return null;
        return task();
      });
      if (result === null) return reply.code(401).send({ error: "unauthorized" });
      charge = billable(result);
      return result;
    } catch (error) {
      return aiFailure(error, reply, req);
    } finally {
      deps.store.settle(reservation, charge);
    }
  }

  function parse<T extends z.ZodType>(schema: T, body: unknown, reply: FastifyReply): z.infer<T> | null {
    const result = schema.safeParse(body);
    if (!result.success) {
      reply.code(400).send({ error: "invalid_request" });
      return null;
    }
    return result.data;
  }

  /** Runs an AI call through the concurrency limiter when one is configured. */
  const limited = <T>(task: () => Promise<T>): Promise<T> => (deps.aiLimiter ? deps.aiLimiter.run(task) : task());

  function aiFailure(error: unknown, reply: FastifyReply, req: FastifyRequest) {
    if (error instanceof Overloaded) {
      req.log.warn("ai at capacity; rejected fast");
      return reply.code(503).header("retry-after", String(error.retryAfterSeconds)).send({ error: "busy" });
    }
    if (error instanceof AIProviderError) {
      req.log.warn({ kind: error.kind }, "ai provider failure");
      if (error.kind === "rate_limited") return reply.code(429).header("retry-after", "5").send({ error: "rate_limited" });
      if (error.kind === "timeout") return reply.code(504).send({ error: "timeout" });
      if (error.kind === "unavailable") return reply.code(503).send({ error: "unavailable" });
      return reply.code(502).send({ error: error.kind });
    }
    req.log.error("unexpected failure");
    return reply.code(500).send({ error: "internal" });
  }

  // ---- public routes

  app.get("/healthz", { config: { rateLimit: false } }, async () => ({ ok: true }));

  app.get("/v1/config", async () => deps.catalog);

  // Issues a guest token for an app install. Strictly rate limited per IP.
  // Hosted requests require the gateway to vouch for this specific ID.
  app.post("/v1/auth/install", { config: { rateLimit: { max: 10, timeWindow: "1 hour", keyGenerator: (req: FastifyRequest) => req.ip } } }, async (req, reply) => {
    const body = parse(z.object({ install_id: z.uuid() }), req.body, reply);
    if (!body) return;
    if (deps.ingressSecret && req.headers["x-languify-verified-install"] !== body.install_id.toLowerCase()) {
      return reply.code(401).send({ error: "unauthorized" });
    }
    const { token, expiresAt } = await deps.tokens.issue(`install:${body.install_id.toLowerCase()}`, now());
    return { token, expires_at: iso(expiresAt), user_id: null };
  });

  // ---- authenticated routes

  app.register(async (scoped) => {
    scoped.addHook("onRequest", async (req, reply) => {
      const usage = await boundaryLimit(req);
      if (!usage.isAllowed && usage.isExceeded) {
        return reply.code(429).header("retry-after", String(usage.ttlInSeconds)).send({ error: "rate_limited" });
      }
    });
    scoped.addHook("preValidation", authenticate);

    scoped.post("/v1/auth/apple", async (req, reply) => {
      if (deps.guestOnly) return reply.code(403).send({ error: "feature_locked" });
      const body = parse(z.object({ identity_token: z.string().min(10).max(4_096) }), req.body, reply);
      if (!body) return;
      const appleSub = await deps.apple.verify(body.identity_token);
      if (!appleSub) return reply.code(401).send({ error: "invalid_identity_token" });
      if (!(await deps.tokens.verify(req.headers.authorization!.slice(7)))) return reply.code(401).send({ error: "unauthorized" });
      const userSubject: Subject = `apple:${appleSub}`;
      if (req.subject!.startsWith("install:")) await deps.store.merge(req.subject!, userSubject, utcDay(now()));
      const { token, expiresAt } = await deps.tokens.issue(userSubject, now());
      return { token, expires_at: iso(expiresAt), user_id: appleSub };
    });

    scoped.get("/v1/usage", async (req) => {
      const tier = await tierOf(req.subject!);
      const day = utcDay(now());
      return { tier, day, used: await deps.store.get(req.subject!, day), limits: deps.catalog.plans[tier].daily_limits };
    });

    scoped.post("/v1/rewind/explain", async (req, reply) => {
      const body = parse(ExplainRequest, req.body, reply);
      if (!body) return;
      if (body.detail_level === "detailed") {
        const plan = deps.catalog.plans[await tierOf(req.subject!)];
        if (!plan.features.includes("detailed_explanations")) body.detail_level = "concise";
      }
      const started = Date.now();
      const retrieval = retrieve(body, deps.phoneticRetrieval ?? true);
      // Ambiguous "sounded like" questions are answered with a clarification
      // before any model call, so they cost no quota and no model time.
      if (retrieval?.kind === "ambiguous") {
        const { explanation, path } = await explainWithRetrieval(deps.ai, body, retrieval);
        req.log.info({ ms: Date.now() - started, status: explanation.status, path, lang: body.language, prompt: PROMPT_VERSION }, "explain");
        return explanation;
      }
      return metered(req, reply, "rewind_question", "live_rewind", async () => {
        const { explanation, path } = await explainWithRetrieval(deps.ai, body, retrieval);
        req.log.info({ ms: Date.now() - started, status: explanation.status, path, lang: body.language, prompt: PROMPT_VERSION }, "explain");
        return explanation;
      }, (answer) => answer.status !== "needs_clarification");
    });

    scoped.post("/v1/tutor/turn", async (req, reply) => {
      const body = parse(TutorRequest, req.body, reply);
      if (!body) return;
      return metered(req, reply, "tutor_turn", "conversation_practice", () => deps.ai.tutorTurn(body));
    });

    scoped.post("/v1/suggestions", async (req, reply) => {
      const body = parse(SuggestionsRequest, req.body, reply);
      if (!body) return;
      return metered(req, reply, "lesson_generation", "proactive_suggestions", () => deps.ai.suggestions(body));
    });

    scoped.post("/v1/lessons", async (req, reply) => {
      const body = parse(LessonRequest, req.body, reply);
      if (!body) return;
      return metered(req, reply, "lesson_generation", "personalized_lessons", () => deps.ai.lesson(body));
    });

    scoped.post("/v1/entitlements/verify", async (req, reply) => {
      if (deps.guestOnly) return reply.code(403).send({ error: "feature_locked" });
      const body = parse(z.object({ signed_transactions: z.array(z.string().max(16_384)).max(20) }), req.body, reply);
      if (!body) return;
      const result = await deps.transactions.resolve(body.signed_transactions, now());
      if (!(await deps.tokens.verify(req.headers.authorization!.slice(7)))) return reply.code(401).send({ error: "unauthorized" });
      await deps.store.setEntitlement(req.subject!, result);
      return { tier: result.tier, expires_at: result.expiresAt ? iso(result.expiresAt) : null };
    });

    scoped.delete("/v1/account", async (req, reply) => {
      await deps.store.deleteSubject(req.subject!);
      return reply.code(204).send();
    });
  });

  return app;
}
