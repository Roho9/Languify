import { createLanguageAI } from "./ai/factory.js";
import { ConcurrencyLimiter } from "./ai/limiter.js";
import { buildApp } from "./app.js";
import { AppleIdentityVerifier, TokenService } from "./auth/tokens.js";
import { loadConfig } from "./config.js";
import { AppStoreTransactionVerifier } from "./entitlements.js";
import { loadCatalog } from "./quota/plans.js";
import { SQLiteUsageStore } from "./quota/store.js";

const config = loadConfig();
const catalog = loadCatalog(process.env.LANGUIFY_PLAN_CATALOG_JSON);

const ai = createLanguageAI(config);

process.umask(0o077);
const store = new SQLiteUsageStore(config.LANGUIFY_DB_PATH);
store.sweep();

const app = await buildApp({
  ai,
  tokens: new TokenService(config.LANGUIFY_TOKEN_SECRET, store),
  apple: new AppleIdentityVerifier(config.APPLE_BUNDLE_ID),
  store,
  ingressSecret: config.LANGUIFY_INGRESS_SECRET,
  guestOnly: config.APP_STORE_ENVIRONMENT === "Production",
  catalog,
  transactions: new AppStoreTransactionVerifier(catalog, {
    rootCertsDir: config.APPLE_ROOT_CERTS_DIR,
    environment: config.APP_STORE_ENVIRONMENT,
    bundleId: config.APPLE_BUNDLE_ID,
    appAppleId: config.APPLE_APP_ID,
  }),
  logLevel: config.LOG_LEVEL,
  aiLimiter: config.AI_MAX_CONCURRENCY > 0 ? new ConcurrencyLimiter(config.AI_MAX_CONCURRENCY, config.AI_MAX_QUEUE, config.AI_MAX_QUEUE_WAIT_MS) : undefined,
});

if (config.OLLAMA_PRELOAD === "true" && ai.prewarm) {
  try { await ai.prewarm(); }
  catch { app.log.warn("Local model preload failed. The first request will load it on demand."); }
}

const sweep = setInterval(() => {
  try { store.sweep(); } catch { app.log.error("database cleanup failed"); }
}, 3_600_000).unref();
app.addHook("onClose", async () => {
  clearInterval(sweep);
  store.close();
});
for (const sig of ["SIGINT", "SIGTERM"]) process.once(sig, () => {
  app.close().catch(() => {
    app.log.error("graceful shutdown failed");
    process.exitCode = 1;
  });
});

await app.listen({ port: config.PORT, host: config.HOST });
app.log.info({ provider: config.AI_PROVIDER, guestOnly: config.APP_STORE_ENVIRONMENT === "Production" }, "backend ready");
