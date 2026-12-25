# Private Conversations relay

This lab entry point serves **one fixed pair of controlled adult test accounts** at `wss://<trusted-host>:8790/pilot`. It runs separately from the guest service. The standard server, the HTTP Rewind launcher and the production container expose no pilot route. No provider account, production token, app signing change or public network is needed to run the automated checks.

## Exercise the service

With Node 22.17.1 or newer 22.x, npm and OpenSSL, from `backend/` run

```sh
npm ci
npm run typecheck:bench
npm test -- test/pilot.test.ts
PILOT_LOOPBACK_TEST=1 npm test -- test/pilot.test.ts
```

The default suite drives two WebSockets through Fastify in memory. The last command adds two real clients and a temporary loopback TLS listener. They authenticate, agree, exchange encrypted random payloads in both directions, request a repeat, finish and report. Neither test accesses speech, a microphone, a remote provider or system trust settings. The TLS test requires permission to bind loopback. Timing, device compatibility and spoken learning outcomes require separate evidence.

## Prepare a controlled device test

Use only on a restricted lab network with two explicitly consenting endpoints, invented dialogue and existing, appropriately trusted TLS material. Keep the firewall enabled and restrict inbound 8790 to those endpoints. No public bind, forwarding or tunnels. Do not involve external testers or change signing, install trust material, accept terms or deploy without founder approval.

1. The operator verifies both adults, their consent, contact route and eligibility outside the app. Confirm that neither is blocked. Confirm who is monitoring the private support channel for the session. Record no names, contact details, speech or birth dates in the service. Keep each slot tied to the same tester. An app checkbox alone cannot verify age or identity.
2. Each endpoint privately generates its **own** 32 random bytes encoded as 64 lowercase hex characters. Example for each endpoint in a trusted local shell, with command tracing disabled

   ```sh
   set +x
   pilot_invitation="$(openssl rand -hex 32)"
   printf %s "$pilot_invitation" | openssl dgst -sha256 -r | cut -d ' ' -f 1
   ```

   The displayed verifier is SHA-256 of the exact UTF-8 invitation text without a newline. Transfer only that verifier privately to the operator. Keep the invitation secret for the app. Never log values, pass secrets as arguments, or put them into Xcode settings. Protect and then clear temporary variables and transfer buffers. Testers separately exchange a fresh 32-byte pair key in standard Base64 over an authenticated channel inaccessible to the relay and its operator. Never send that key as the invitation.
3. From a protected, owner-only shell, set `PILOT_ROSTER` to an absolute, persistent SQLite path on an encrypted volume outside the checkout and backups. Supply `PILOT_A_SHA256` and `PILOT_B_SHA256` as environment variables via a private secret manager. Initialize **once** for this pair

   ```sh
   export NODE_ENV=development
   node --import tsx scripts/pilot/start.ts init
   unset PILOT_A_SHA256 PILOT_B_SHA256
   ```

   Initialization refuses an existing table and duplicate verifiers. Never recreate or roll back a roster to clear a block or restore a deleted credential. Stop if it is missing or damaged. A locked or missing roster prevents startup.
4. In the same protected environment set `PILOT_CERT` and `PILOT_KEY` to the server certificate chain and key file paths in PEM format. The DNS name in the app must resolve privately and match the certificate. Leave `PILOT_HOST` unset for loopback or set it to one specific private IPv4 address for the controlled device session. After the checks above

   ```sh
   PILOT_ENABLED=two-verified-adults node --import tsx scripts/pilot/start.ts
   ```

   Use the Debug launch argument `-conversations`. Enter the trusted WSS address, own invitation and shared key privately. Both choose Spanish and the restaurant goal, one booking and one host. Each accepts separately, chooses coaching independently and confirms readiness. Speak invented lines, use the help controls, finish on both devices and check each private review. Repeat with one coaching opt-out. Test block, report and deletion only with disposable synthetic fixtures. Stop with Control-C or SIGTERM. The development listener also shuts down after an hour. Omit the launch argument to return to the default experience.

## What the relay authorizes

- The TLS handshake and bearer identify one socket per slot. Strict JSON carries a room UUID and a random 128-bit ticket issued for that socket. The server checks each positive transition. Matching requires the same course and task, opposite roles and at least one learner. No open discovery, search, arbitrary invitations, free text or participant identifiers in peer-visible data.
- Requests wait up to two minutes. Offer acceptance and readiness each have a minute. Both must explicitly accept before either can join. Both must join before any audio. Coaching requires two separate yes votes. The other choice never prevents speaking. The server only communicates whether the combined permission exists.
- Active calls expire at five minutes. Each 676-byte frame carries big-endian UInt32 epoch and sequence, then a 12-byte nonce, 640 encrypted bytes and a 16-byte authentication tag. The app authenticates room, sending slot and frame header. The server checks socket, phase, expiry, epoch and increasing sequence and relays only to the opposite participant. It cannot authenticate or decrypt the payload. Packet size, timing, addresses, decisions, language, roles and task are visible in transit to the relay. No recording, media queue for replay, server-side speech processing or full transcripts. Slow links can stall TCP or drop frames under backpressure.
- A disconnect stops forwarding. Reconnection requires fresh tickets, both ready again and a new media epoch within 30 seconds and the original cap. Coaching stays off. A manual leave or withdrawal discards the room. A first finish stops media, then both must finish within a minute to authorize review. Missing consent, expiry or disconnect before confirmation suppresses review. Review can last five minutes. Requesting another call preserves the partner’s review until both request another task. A pending repeat waits at most two minutes within the existing review window. Cancelling just that request returns the requester to the lobby. Explicit withdrawal cancels pending work for both. Messages already delivered cannot be recalled.
- A block or report stops matching in both directions across restarts. Existing credentials can reach only safety and deletion controls. Deletion clears that slot's verifier and permanently disables this pair. No automated retries. A missing acknowledgment requires operator reconciliation. A write failure disables all forwarding. Stop and repair the ledger before restarting.

## Safety operations

The designated operator monitors the private support channel and checks the roster immediately after each controlled session. For abuse, leave, block or report immediately, even with coaching off. Reporting also blocks. If disconnected, contact the operator and reconnect only for the safety controls. Stop the service immediately if a block is unconfirmed, somebody is unsafe, an endpoint is compromised or a ledger write fails. Do not reopen after a safety incident without review.

With the relay stopped, an authorized operator may check the protected roster locally with the SQLite shell. Limit the query to `SELECT seat, date(report_day * 86400,'unixepoch') FROM seats WHERE report_day IS NOT NULL`. No report text or audio exists. A row establishes only which slot requested help and the first UTC day. It cannot establish what was said or who was at fault. Follow up separately via the agreed support route. Never ask for recordings, transcripts, addresses or credentials. Escalate urgent safety issues immediately. Require separate human review for a dispute. This pilot has no automatic unblocking or appeal decision.

Keep the stopped marker for the lifetime of the roster to prevent re-entry. For reports the 30-day review window starts on the UTC report day. Report days are removed on opening the roster and checked hourly while running. When offline run `NODE_ENV=development node --import tsx scripts/pilot/start.ts purge` daily with `PILOT_ROSTER` set. No background janitor runs after shutdown. Keep access restricted, exclude copies and retire the protected roster with the two test identities under the operator's approved deletion procedure. Live abuse filtering, sustained moderation coverage, verified eligibility, managed credential rotation, backup recovery, legal review and regional controls remain mandatory gates before broader access.
