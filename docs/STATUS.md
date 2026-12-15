# Languify release status · 15 December 2026

**Engineering candidate on `codex/release-readiness`. Public launch remains blocked.** This branch keeps the offline learning experience available when speech models, credentials or a trusted service are unavailable. The first distribution configuration is guest-only with optional iCloud. Account linking and purchases remain disabled. No public AI endpoint, price or release date has been selected.

## What changed

- Live Rewind now requires participant agreement in the app. The shortcut opens the app. Audio capture, pending permission grants, route changes and asynchronous answers respect stop and privacy changes. A larger listening window or expanded automatic use requires renewed agreement.
- The processor disclosure governs permission to share text. The client checks the endpoint and disclosure, scopes credentials to the service and requires a completed deletion response before relinquishing credentials. Unconfirmed transcript fragments stay out of the journal.
- Offline onboarding and Family replies for Tamil and Malayalam lead to saving, sentence building and spaced review. Journal edits detect duplicates and persist topics. Failed saves roll back and surface errors. Recognition feedback is separate from validated assessments.
- Fastify validates model results, limits concurrent inference and reservations, accounts for day boundaries and revokes sessions. Production ingress requires a trusted installation verifier that has yet to be supplied. See the [deployment plan](PRODUCTION_DEPLOYMENT.md) before connecting real users.
- Independent reviews prompted fixes to consent scope, late writes, expired credentials, incomplete deletion responses, concurrent test fixtures, sync handling and guest metadata. Repeat independent review against the signed build and actual service.

See [workstream ownership and commits](AGENT_COORDINATION.md), [design decisions](ARCHITECTURE_DECISIONS.md) and the [prioritized backlog](MASTER_PLAN.md).

## Evidence

Baseline at `61e1006` had 69 LanguifyKit, 6 benchmark and 38 backend tests passing. The initial working tree was clean. The historical October benchmark report describes an earlier version.

| Check | Observed result and limits |
|---|---|
| Swift | 89 LanguifyKit and 6 benchmark tests passed locally. XcodeGen 2.45.4 regenerated the project. Xcode 26.6 Swift 6 compiler emitted the library, app, widget and app test modules and type-checked UI tests for arm64 iOS and simulator SDKs 26.5. Compiler checks alone do not run the application. |
| App persistence | 11 journal and preference tests passed against the same sources in a temporary macOS Swift package. Includes same-schema disk reopen, review retention, delete and reopen, duplicate correction and consent invalidation. The sandbox warned that Core Data could not register change notifications. No schema migration or CloudKit acceptance is claimed. |
| API | Fresh lockfile installation on Node 22.17.1, both TypeScript checks, build, 63 tests and offline contract replay passed. Production npm audit found zero known vulnerabilities. SQLite is experimental on this Node version. Track the deprecated transitive jsrsasign dependency. |
| Privacy | All 16 source checks passed. [Security review](SECURITY_REVIEW.md) tracks the pending runtime, network, legal and device work. |
| Guest integration | Made two synthetic requests with Fastify injection, a fresh in-memory SQLite database and local Gemma 3 27B. Both returned answered payloads. The usage count was 2. Deletion returned 204 and reuse of the token returned 401. The Swift client decoder and validator accepted both payloads, which were then saved and graded in SwiftData in a separate Mac test. No iPhone, public network or real speech in this test. |
| Language quality | [Eight prompts per run](AI_PROVIDERS.md) exposed incorrect glosses and inconsistent speech. A repeated 27B run withheld the prior Malayalam hunger mistranslation. 94 of 98 archived Tamil responses passed structural checks and 4 failed script checks. No speaker accuracy claim. |

### Xcode verification

Local `xcodebuild test` stopped during package evaluation because the execution sandbox denied a nested sandbox. The local Simulator and CoreDevice services were unavailable, and the desktop could not launch Xcode. The [first hosted run](https://github.com/Roho9/Languify/actions/runs/49606216590/job/152762768339) on an iPhone 17 Pro simulator running iOS 26.5 with Xcode 26.6 at `5a42659` passed 42 app tests and four UI journeys before cancellation. Those journeys covered add/search/review, consent cancellation on both entry paths, deletion and Malayalam offline practice. The large-text audit reported a small hit area on the step indicator. The run ended before screenshot export or the remaining journeys. The updated onboarding header combines a visible step count with a decorative progress bar in a 44-point minimum area. The same automated audit remains enabled. Subsequent builds also check dark appearance, measure launch and verify the unsigned guest bundle. See [branch CI](https://github.com/Roho9/Languify/actions/workflows/ci.yml?query=branch%3Acodex%2Frelease-readiness) for reruns and verify the exact revision before relying on earlier results.

## Performance evidence

- [Quick shipping buffer run](../Results/Raw/buffer/buffer-20261215T173859Z.json) on Mac, 120 of 120 sample boundaries exact. Worst median append 209 ns, 120-second snapshot median 0.152 ms, sustained growth 16 KB. Existing [regression thresholds](../Benchmarks/regression-thresholds.json) are 2,000 ns, 1.5 ms and 1,024 KB respectively.
- [Journal workload](../AppTests/JournalPerformanceTests.swift) on a fresh, local Mac debug SwiftData store, 100 individual inserts followed by 100 FSRS reviews. Save p50/p95 was 0.376/0.617 ms, review p50/p95 was 0.415/0.542 ms. This measures repository operations without SwiftUI rendering.
- Two separate guest API calls with invented English-mixed text took 25.87 s for Tamil and 17.66 s for Malayalam, including local inference. Those samples are too slow to establish viable conversational latency. The guarded 27B pilot median was 17.26 s. No paid inference was used.
- iPhone startup, speech latency, total question time, energy, peak memory, thermal behavior, interactive review and hosting costs require new measurements. Follow the [device protocol](benchmarks/DeviceTestProtocol.md) and record distributions per device before setting ship budgets.

## Gates and next actions

1. Run the [hardware checks](DEVICE_VALIDATION.md) on signed iPhones with AirPods. Start with synthetic speech, permission changes, interruption, lock, Stop, Bluetooth loss, deletion and offline behavior. Verify both language assets and Siri separately. Do not use private family recordings as test fixtures.
2. Run consented, bilingual evaluation with reviewers. Validate lesson text and model quality separately. Confirm actual capabilities before finalizing store copy and screenshots.
3. Approve the processor, retention, budget and hosting. Implement and verify installation ownership at the gateway, TLS, backups, restore and monitoring in staging. Publish and verify privacy and support URLs, then perform end-to-end privacy review.
4. Verify rights, disclosures, program membership, app identifiers, signing, CloudKit and export classification. The local signing check reported zero valid identities. Complete the [submission packet](APP_STORE_RELEASE.md) and [release checklist](RELEASE_CHECKLIST.md) with founder approval.

Implementation remains in progress. Physical validation, a signed archive, TestFlight readiness, submission readiness, submission, approval and public release are all outstanding. No services were purchased or deployed and no agreements were accepted.
