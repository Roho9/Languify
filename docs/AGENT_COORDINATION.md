# Workstream handoff

Implementation branches were isolated in local Git clones from 61e1006. The initial integration branch was `codex/release-readiness`. The seven-language expansion was merged in PR 3. Current work integrates on `main`. Source of truth is the merged tree. Prioritize [open acceptance criteria](MASTER_PLAN.md) over historical progress notes.

| Owner | Work and boundaries | Evidence |
|---|---|---|
| Conversations | Audio, curriculum and service work used isolated checkouts. Integration covered the single audio owner, consent and teardown, Swift wire compatibility, local AI, accessibility and regression checks. | [Pilot evidence](STATUS.md), [rollout gates](CONVERSATIONS.md) and [device cases H1–H9](TESTING_CHECKLIST.md). |
| Rewind latency | Isolated Swift work covered authored matching, speech asset readiness, connection reuse and preserving journal notes. QA built the paired benchmark and compact decoder tests. Integration covered the model, launcher, presentation, consent, timing and regressions. | [Evidence and open checks](benchmarks/RewindLatency.md) |
| Multilingual integration | Separate work on client contracts and speech, offline lessons, backend prompts and phonetic matching. Integration covers iPhone UX, progress, speech delivery, deletion and tests. | 97e7f85, 33c9244, 11d04d8, 4fe3720, 475089a, 5d82559, d3e1250 and [review plan](MULTILINGUAL.md) |
| Architecture and integration | Composition root, SwiftData, account, settings, network, integration, evidence | 5618412, f5c43ad, 03795cf, c741ae6 |
| Audio and Apple platform specialist | AVFoundation, Speech, Rewind, Intents, Live Activity, widgets, audio tests | cb70219, b167849, e3daf55 |
| Backend and language intelligence specialist | Fastify, provider adapters, Zod, retrieval, session and quota store, replay tests | 081b7b5, 253ce99 |
| UX and pedagogy specialist | Onboarding, design tokens, speech practice feedback, starter curriculum, sentence construction and UI tests | bfd8139, a6ada19, 61c2b34 |
| Privacy and independent review | Read-only review across modules. Found expired Apple identity fallback, scope changes, stale sync, disclosure mismatch, public error logging and ignored save failures | Integration fixes in 03795cf, c741ae6 and 5d32261. Repeat review on signed candidate. |
| QA and performance | Separate source checks from runtime evidence, reject stale builds, UI test assessment, integration benchmark | b845669, 5a42659, c69c2d0, 015e18d, 38a7538 |
| DevOps and App Store release | Container, private service contract, costs, deployment and rollback, listing and founder gates | 0248c4d, dc61990, 43fb4f8, 8698a54 |

Agreed interfaces include a privacy revision for asynchronous work, view-independent recording consent checks, one journal instance, a versioned snake-case API, per-subject UTC quota reservations and a separate local-only starter path. On a change to these boundaries run both client and server checks, then repeat affected simulator and device journeys.
