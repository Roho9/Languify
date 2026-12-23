# Backend

TypeScript, Node 22, Fastify 5, Zod 4, `@anthropic-ai/sdk`, `jose`, `@apple/app-store-server-library`. Source in `backend/src`.

## AI providers

Set `AI_PROVIDER`:

| Value | Model | Cost | Data leaves your machine? |
|---|---|---|---|
| `ollama` (default) | Any Ollama model, default `gemma3:27b` | Local hardware and energy | Text goes to configured Ollama host |
| `claude` | `claude-opus-5-5` (configurable) | Paid per token | Text goes to Anthropic's API |

The service and app share `ta`, `ml`, `zh`, `hi`, `es`, `ar` and `fr`. Deploy server support before connecting new clients. Each transcript must match the requested language. Phonetic candidates are computed locally on the server, including Mandarin Pinyin. Text and audio never go to a separate transliteration service. The [language guide](MULTILINGUAL.md) describes regional choices and script checks.

Both providers implement `LanguageAI` and use structured responses, semantic checks and language-specific validation. See [AI evaluation](AI_PROVIDERS.md). Deployment must match the processor disclosed in the iOS build.

Ollama setup:

```bash
brew install ollama
brew services start ollama
ollama pull gemma3:27b      # about 17 GB; needs ~20 GB free memory. On 16 GB Macs use gemma3:12b
```

Ollama only needs to be reachable from the backend (default `http://127.0.0.1:11434`). At startup an empty loopback chat gives the model up to 15 seconds to load. Set `OLLAMA_PRELOAD=false` to load on demand. The default `OLLAMA_KEEP_ALIVE=30m` requests 30 minutes of residency after use. Memory pressure and other models can still evict it. Set `OLLAMA_REWIND_MODE=full` to restore the full generation format on every service request. Both switches apply to the standard backend. The separate [Mac test launcher](../scripts/Start-Languify.command) builds and preloads its own local provider. See [test guidance](benchmarks/RewindLatency.md).

## Endpoints

The table describes app authentication. Hosted deployments also require the trusted ingress on every route except health, and independent installation verification on the registration route. Production disables Apple linking and entitlement verification.

| Method and path | Auth | Purpose |
|---|---|---|
| `GET /healthz` | none | Liveness |
| `GET /v1/config` | none | Plan catalogue (features, daily limits, product ids) |
| `POST /v1/auth/install` | none, 10/hour/IP | Guest token for an install id |
| `POST /v1/auth/apple` | bearer | Verify a Sign in with Apple identity token, merge guest usage, issue a user token |
| `GET /v1/usage` | bearer | Today's usage and limits |
| `POST /v1/rewind/explain` | bearer, metered | Live Rewind explanation |
| `POST /v1/tutor/turn` | bearer, metered, Premium | Conversation practice turn |
| `POST /v1/lessons` | bearer, metered, Premium | Personalised lesson |
| `POST /v1/suggestions` | bearer, metered, Premium | Explicit stop-and-suggest action, shares the lesson quota |
| `POST /v1/entitlements/verify` | bearer | Verify StoreKit 2 signed transactions and record the tier |
| `DELETE /v1/account` | bearer | Delete all server-side data for the subject |

Errors: `400 invalid_request`, `401 unauthorized`, `402 quota_exceeded` (with `resets_at`), `403 feature_locked`, `429 rate_limited`, `502` invalid AI output, `503` provider unavailable, `504` provider timeout. Successful provider responses consume a reserved slot for the UTC admission day, including uncertain responses. Clarifications and failed requests release the slot.

## Security and state

- HS256 tokens expire after 30 days. The server checks a random session ID against SQLite. Deletion removes the subject’s sessions, counts, reservations and tier in one transaction. A revoked but otherwise valid token can acknowledge a repeated deletion without further mutation.
- The default limit is 60 requests per minute per subject or unauthenticated IP. Additional IP checks bound unauthenticated traffic to protected routes. Install registration allows 10 per IP per hour. Request bodies are capped at 256 KiB. The transcript schema permits up to 200 segments per recognizer, 120 seconds plus rounding tolerance, 24,000 UTF-16 units including alternatives, and matching languages.
- Logs record route templates, status and elapsed time. Explanation metrics include language, path, prompt version and response status. No prompts, transcripts, raw query strings or complete URLs belong in logs or traces. Responses use `no-store`.
- SQLite stores pseudonymous subject hashes, session IDs, daily usage, in-flight reservations and entitlements. Counts from previous UTC days and expired records are swept at startup and hourly. A local `:memory:` database loses sessions on restart.
- Set `LANGUIFY_PLAN_CATALOG_JSON` only after reviewing the complete catalog and release configuration. Model charges can accrue even if a request does not count against the user’s limit.

## Development only

```sh
cd backend
npm ci
cp -n .env.example .env
# Set LANGUIFY_TOKEN_SECRET to the output of openssl rand -base64 48.
npm run dev
```

Use Node 22.17.1 or later in the 22.x line. The default host is loopback on port 8787. For controlled device testing on an isolated LAN, set `HOST` explicitly and restrict the port to the test device. Use invented content only. Keep Ollama on loopback. Existing local files with `OLLAMA_TIMEOUT_MS=90000` must change to 55000 or less. No cloud provider key is required for local Ollama.

See [Production deployment](PRODUCTION_DEPLOYMENT.md) before hosting. Unverified installation IDs, development StoreKit mode and the Mac’s local AI server are unsuitable for public traffic.
