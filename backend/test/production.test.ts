import { describe, expect, it } from "vitest";
import { buildApp } from "../src/app.js";
import { AppleIdentityVerifier, TokenService } from "../src/auth/tokens.js";
import { loadConfig } from "../src/config.js";
import { DEFAULT_CATALOG, loadCatalog } from "../src/quota/plans.js";
import { InMemoryUsageStore } from "../src/quota/store.js";

const env = {
  NODE_ENV: "production", LANGUIFY_TOKEN_SECRET: "test-token-secret-for-this-file-only",
  LANGUIFY_INGRESS_SECRET: "test-ingress-secret-for-this-file-only",
  LANGUIFY_DB_PATH: "/data/test.sqlite", APPLE_ROOT_CERTS_DIR: "/certs",
  APP_STORE_ENVIRONMENT: "Production", APPLE_APP_ID: "123456",
};

describe("hosted configuration", () => {
  it("accepts bounded settings and rejects deployment with local-only defaults", () => {
    expect(loadConfig(env).AI_MAX_CONCURRENCY).toBe(1);
    for (const change of [
      { NODE_ENV: "development" }, { LANGUIFY_DB_PATH: ":memory:" },
      { LANGUIFY_INGRESS_SECRET: undefined }, { LANGUIFY_INGRESS_SECRET: env.LANGUIFY_TOKEN_SECRET },
      { APP_STORE_ENVIRONMENT: "Xcode" }, { APPLE_ROOT_CERTS_DIR: "" }, { APPLE_APP_ID: undefined },
      { AI_MAX_CONCURRENCY: "0" }, { AI_MAX_QUEUE_WAIT_MS: "10000" },
      { OLLAMA_URL: "http://unencrypted.invalid" }, { AI_PROVIDER: "claude" },
      { AI_PROVIDER: "claude", ANTHROPIC_API_KEY: "test-only", ANTHROPIC_BASE_URL: "https://other.invalid" },
    ]) expect(() => loadConfig({ ...env, ...change })).toThrow();
  });

  it("rejects malformed catalogue overrides without echoing their contents", () => {
    expect(loadCatalog(JSON.stringify(DEFAULT_CATALOG))).toEqual(DEFAULT_CATALOG);
    const catalog = structuredClone(DEFAULT_CATALOG);
    catalog.plans.free.daily_limits.rewind_question = -1;
    for (const raw of ["broken", "{}", JSON.stringify(catalog)]) {
      expect(() => loadCatalog(raw)).toThrow(/^Invalid LANGUIFY_PLAN_CATALOG_JSON$/);
    }
  });
});

describe("gateway boundary", () => {
  it("binds registration to the verified ID, denies direct access and fails closed on account features", async () => {
    const store = new InMemoryUsageStore();
    const fail = async () => { throw new Error("unexpected dependency call"); };
    const app = await buildApp({
      ai: { explain: fail, lesson: fail, tutorTurn: fail, suggestions: fail },
      tokens: new TokenService(env.LANGUIFY_TOKEN_SECRET, store),
      apple: new AppleIdentityVerifier("app.languify.Languify", fail),
      store, catalog: DEFAULT_CATALOG, transactions: { resolve: fail },
      logLevel: "silent", ingressSecret: env.LANGUIFY_INGRESS_SECRET,
      guestOnly: true, rateLimitPerMinute: 4,
    });
    const ingress = { "x-languify-ingress": env.LANGUIFY_INGRESS_SECRET };
    const payload = { install_id: "7ba5a361-63be-4cd9-9068-378e0c49d141" };
    const installHeaders = { ...ingress, "x-languify-verified-install": payload.install_id };
    const register = (headers: Record<string, string>) => app.inject({ method: "POST", url: "/v1/auth/install", headers, payload });

    expect((await app.inject({ method: "GET", url: "/healthz" })).statusCode).toBe(200);
    expect((await app.inject({ method: "GET", url: "/v1/config" })).statusCode).toBe(401);
    expect((await register({})).statusCode).toBe(401);
    expect((await register({ ...ingress, "x-languify-verified-install": "unknown" })).statusCode).toBe(401);
    const first = await register(installHeaders);
    expect(first.statusCode).toBe(200);
    expect(first.headers["cache-control"]).toBe("no-store");
    const headers = { ...ingress, authorization: `Bearer ${first.json().token}` };
    for (const url of ["/v1/auth/apple", "/v1/entitlements/verify"]) {
      expect((await app.inject({ method: "POST", url, headers, payload: {} })).statusCode).toBe(403);
    }
    const request = () => app.inject({ method: "GET", url: "/v1/usage", headers });
    expect((await request()).statusCode).toBe(200);
    expect((await request()).statusCode).toBe(200);
    const second = await register(installHeaders);
    headers.authorization = `Bearer ${second.json().token}`;
    const throttled = await request();
    expect(throttled.statusCode).toBe(429);
    expect(throttled.headers["retry-after"]).toBeDefined();
    await app.close();
    store.close();
  });
});
