import { z } from "zod";

const Env = z.object({
  NODE_ENV: z.enum(["development", "test", "production"]).default("development"),
  PORT: z.coerce.number().int().min(1).max(65535).default(8787),
  HOST: z.string().default("127.0.0.1"),
  LANGUIFY_DB_PATH: z.string().default(":memory:"),
  LANGUIFY_INGRESS_SECRET: z.string().trim().min(32).optional(),
  // Secret used to sign Languify's own session tokens. 32+ random bytes.
  LANGUIFY_TOKEN_SECRET: z.string().trim().min(32, "LANGUIFY_TOKEN_SECRET must be at least 32 characters"),
  // "ollama": free, local open-weight model (development, privacy-first testing).
  // "claude": Anthropic API (needs ANTHROPIC_API_KEY).
  AI_PROVIDER: z.enum(["ollama", "claude"]).default("ollama"),
  OLLAMA_URL: z.string().url().default("http://127.0.0.1:11434"),
  OLLAMA_MODEL: z.string().default("gemma3:27b"),
  // Local models are slower than hosted ones, especially on the first request
  // while the model loads into memory.
  // Must stay below the app's 60 s request timeout, or the server keeps
  // generating answers the phone has already abandoned.
  OLLAMA_TIMEOUT_MS: z.coerce.number().int().positive().max(55_000).default(55_000),
  OLLAMA_KEEP_ALIVE: z.string().default("30m"),
  OLLAMA_REWIND_MODE: z.enum(["compact", "full"]).default("compact"),
  OLLAMA_PRELOAD: z.enum(["true", "false"]).default("true"),
  // Zero disables the limiter for development only.
  AI_MAX_CONCURRENCY: z.coerce.number().int().min(0).max(256).default(1),
  AI_MAX_QUEUE: z.coerce.number().int().min(0).max(256).default(2),
  AI_MAX_QUEUE_WAIT_MS: z.coerce.number().int().positive().max(30_000).default(3_000),
  ANTHROPIC_MODEL: z.string().default("claude-opus-5-5"),
  REWIND_EFFORT: z.enum(["low", "medium", "high", "xhigh", "max"]).default("low"),
  TUTOR_EFFORT: z.enum(["low", "medium", "high", "xhigh", "max"]).default("low"),
  LESSON_EFFORT: z.enum(["low", "medium", "high", "xhigh", "max"]).default("medium"),
  AI_TIMEOUT_MS: z.coerce.number().int().positive().max(55_000).default(20_000),
  APPLE_BUNDLE_ID: z.string().default("app.languify.Languify"),
  APPLE_APP_ID: z.coerce.number().int().optional(),
  APP_STORE_ENVIRONMENT: z.enum(["Sandbox", "Production", "Xcode", "LocalTesting"]).default("Sandbox"),
  // Directory of Apple root certificates (.cer) for StoreKit JWS verification.
  APPLE_ROOT_CERTS_DIR: z.string().optional(),
  LOG_LEVEL: z.enum(["fatal", "error", "warn", "info", "debug", "trace", "silent"]).default("info"),
});

export type Config = z.infer<typeof Env>;

export function loadConfig(env: NodeJS.ProcessEnv = process.env): Config {
  const parsed = Env.safeParse(env);
  if (!parsed.success) {
    const issues = parsed.error.issues.map((i) => `${i.path.join(".")}: ${i.message}`).join("; ");
    throw new Error(`Invalid configuration: ${issues}`);
  }
  const cfg = parsed.data;
  if (cfg.APP_STORE_ENVIRONMENT === "Production" && cfg.NODE_ENV !== "production") {
    throw new Error("Production StoreKit requires NODE_ENV=production");
  }
  if (cfg.NODE_ENV === "production") {
    if (!cfg.LANGUIFY_DB_PATH.startsWith("/")) throw new Error("Set LANGUIFY_DB_PATH to a persistent absolute path");
    if (!cfg.LANGUIFY_INGRESS_SECRET || cfg.LANGUIFY_TOKEN_SECRET === cfg.LANGUIFY_INGRESS_SECRET) {
      throw new Error("Use an independent LANGUIFY_INGRESS_SECRET");
    }
    if (!["Sandbox", "Production"].includes(cfg.APP_STORE_ENVIRONMENT) || !cfg.APPLE_ROOT_CERTS_DIR) {
      throw new Error("Hosted environments require Sandbox or Production with Apple trust roots");
    }
    if (cfg.APP_STORE_ENVIRONMENT === "Production" && !cfg.APPLE_APP_ID) throw new Error("Set APPLE_APP_ID");
    const timeout = cfg.AI_PROVIDER === "claude" ? cfg.AI_TIMEOUT_MS : cfg.OLLAMA_TIMEOUT_MS;
    if (!cfg.AI_MAX_CONCURRENCY || cfg.AI_MAX_QUEUE_WAIT_MS + timeout > 58_000) {
      throw new Error("Bound AI concurrency and keep queue plus provider deadline within 58 seconds");
    }
    if (cfg.AI_PROVIDER === "claude" && (!env.ANTHROPIC_API_KEY?.trim() || env.ANTHROPIC_BASE_URL)) {
      throw new Error("Set ANTHROPIC_API_KEY and use the official API endpoint");
    }
    if (cfg.AI_PROVIDER === "ollama") {
      const url = new URL(cfg.OLLAMA_URL);
      if (url.protocol !== "https:" && !(url.protocol === "http:" && ["127.0.0.1", "[::1]"].includes(url.hostname))) {
        throw new Error("Use TLS or loopback for OLLAMA_URL");
      }
    }
  }
  return cfg;
}
