# Private deployment and recovery

**Status on 2026-12-15** — The backend can be prepared for a private, single-instance trial. No service has been provisioned or deployed. Public traffic is blocked pending authenticated gateway integration, privacy review, provider evaluation and operational tests.

## Service boundary

Use one Fastify process on a private service behind one TLS gateway. Give the process a persistent encrypted local volume. SQLite serializes admission with short writes, and session and quota state survive process restarts. Rate limits and the AI queue live in one process. A volume failure or restart interrupts service. Keep offline review available and return a retryable service error during maintenance. Before running multiple instances move the store to a shared transactional database and coordinate rate, queue and spend limits across nodes.

**The gateway and app attestation flow are dependencies still to build.** No shared key belongs in iOS. Before allowing traffic, implement installation ownership checks with [App Attest](https://developer.apple.com/documentation/devicecheck/validating-apps-that-connect-to-your-server) or an equivalently reviewed mechanism. Bind single-use challenges and assertions to the app, operation and exact install UUID, persist verification state and reject replay. A UUID from the request alone proves nothing. Test wrong app, wrong ID, copied assertion, expiry and unavailable attestation.

1. Deny direct access to the origin. Restrict its port to the gateway. Use TLS on untrusted hops. Strip all client-supplied forwarded and internal headers, set the peer IP yourself and forward only approved routes. Disable logs containing IPs, tokens, query strings, headers, prompts or bodies, including traces and error reporting.
2. Supply the backend-only `x-languify-ingress` secret on every route except liveness. On install registration only, supply `x-languify-verified-install` from the independently verified, lowercased UUID. Rate limit registration and enforce a deployment-wide model budget upstream.
3. Keep sandbox and production isolated by DNS, database, secrets, certificates and provider projects. Production blocks Apple linking and transaction verification. Keep both disabled in the distribution app pending Apple token revocation, transaction ownership binding, sandbox testing and founder approval.

## Build and stage

From `backend/`, use Node 22.17.1 or a reviewed later 22.x patch. Check the SQLite experimental warning on every runtime change.

```sh
npm ci
npm run typecheck
npm run typecheck:bench
npm run build
npm test
node --import tsx bench/replay-contracts.ts
docker build --pull -t "languify-api:$(git rev-parse --short HEAD)" .
```

Scan the image and retain its digest alongside the Git SHA, runtime, prompt revision and catalog version. Use a reviewed base-image digest for a release build. Deploy by immutable image digest through the host’s private-service workflow only after approval. Store public configuration and secret references separately. Never upload the developer environment.

| Setting | Staging and distribution |
|---|---|
| `NODE_ENV`, `HOST`, `PORT` | `production`, `0.0.0.0` inside the private container, `8787` or the assigned port |
| `LANGUIFY_DB_PATH` | `/data/languify.sqlite` on a persistent volume writable by UID 1000, including WAL and SHM files |
| `LANGUIFY_INGRESS_SECRET`, `LANGUIFY_TOKEN_SECRET` | Distinct secrets generated from at least 32 random bytes. Inject via secret manager. Rotate ingress on the gateway and server together. Rotating JWT signing keys invalidates existing tokens. |
| `APP_STORE_ENVIRONMENT`, `APPLE_ROOT_CERTS_DIR` | `Sandbox` for controlled testing, `Production` for release. Mount reviewed [Apple roots](https://www.apple.com/certificateauthority/) as DER `.cer` files read-only. Both modes require roots even with purchases off. |
| `APPLE_BUNDLE_ID`, `APPLE_APP_ID` | Match the actual app ID and bundle. The numeric App Store ID is required for Production. |
| `AI_PROVIDER` | For Claude explicitly set `claude`, `ANTHROPIC_MODEL` and server-only `ANTHROPIC_API_KEY`. For a private GPU service set `ollama`, `OLLAMA_MODEL` and a protected HTTPS `OLLAMA_URL`. Never expose Ollama publicly. |
| Limits | Start with concurrency 1, queue 2, queue wait 3,000 ms. Provider timeout defaults to 20,000 ms for Claude and 55,000 ms for Ollama. Total queue and provider deadline must fit 58,000 ms. |

Verify the server’s processor, domain, retention and actual sharing match the app’s disclosure. A provider change requires updated disclosures and fresh permission before sending text. Do not switch providers silently.

## Acceptance and rollback

- Probe `GET /healthz` for process liveness. It does not test AI or storage. Confirm direct requests to `/v1/config` without ingress are rejected, invalid installation proof fails, a verified guest gets a token, and usage survives a restart. Delete the synthetic guest, then verify 401 on usage and safe repeated deletion.
- Use invented text and approved spend only. Exercise all seven languages, empty input, ambiguous context, quota exhaustion, overload and recovery. Test client loss of connectivity. Check logs and backups for accidental content. Monitor latency percentiles, 401/429/5xx, saturation, disk free, SQLite errors and provider invoices. Stop model traffic on unexpected spend, any content leak or repeated timeouts.
- Before cutover drain new requests and stop via SIGTERM. Back up the database consistently using SQLite online backup or a cleanly closed store. Test restoration against a disposable private instance. Encrypt backups, define expiry and document how deletions propagate. Avoid restoring deleted subjects or invalidated sessions.
- If smoke checks regress, close ingress, drain, restore the last compatible image and matching configuration, and repeat the acceptance checks. Preserve current data. If schema rollback would lose new deletions, keep traffic closed and repair forward. Coordinate with app release owners before reopening traffic.

## Illustrative cost, USD per month

[Render pricing](https://render.com/pricing) lists a 512 MB compute option at $7/month and persistent storage at $0.25/GB/month. One process plus 1 GB would start at **$7.25/month** before workspace fees, ingress, bandwidth, backups, observability or model charges. This is a cost illustration, not a capacity test. A separate model server needs its own compute estimate.

[Anthropic model pricing](https://platform.claude.com/docs/en/models/sonnet-5-5/overview) lists Opus 5.5 at $4 per million input and $20 per million output tokens, and Sonnet 5.5 at $2 and $10. For **60 calls per active learner** at **1,500 input and 400 billable output tokens** each, the uncached baseline is **$0.84 per learner** on Opus or **$0.42 on Sonnet**. At 100 such learners that yields roughly $91.25 or $49.25 including the illustrative API host. Token counts are assumptions. Caching, reasoning, retries, rejected outputs, longer practice turns and peak usage change the bill. Confirm terms and pricing before any commitment.
