# Languify release status · 25 December 2026

**Public launch remains blocked.** Languify keeps the offline learning experience available when speech models, credentials or a trusted service are unavailable. The first distribution configuration is guest-only with optional iCloud. Account linking and purchases remain disabled. No public AI endpoint, price or release date has been selected.

## Conversations · first engineering priority

The [Debug pilot](CONVERSATIONS.md) is available with `-conversations`. A prearranged pair can choose a five-minute task in any of the seven courses. There are two situations, two private roles, separate consent for coaching, a fluent helper option and a changed-condition retry. See the [operator runbook](../backend/pilot.md) before using two controlled endpoints. No public discovery, external testing, deployed service or automatic enrollment. Live Rewind stays separate.

| Local check | Evidence and limits |
|---|---|
| Pairing and media | Two Swift clients used the real Fastify relay over loopback WSS. They exchanged 200 encrypted synthetic PCM packets, finished together and used separate text fixtures for review and retry. The clients also cancelled a repeat, requested another and verified that withdrawal cleared both grants. No microphone, acoustic echo or real speech recognition in that test. |
| Logic and service | 120 LanguifyKit, 9 benchmark, 7 Python and 254 backend tests including loopback. TypeScript, build, 18 source privacy checks and short shipping buffer regression passed. Offline replay admitted 94 of 98 historical responses. The four existing rejections remain under review. |
| App | iOS 26.5 Simulator on Xcode 27.3. The full local run at `0eee39b` passed 76 app tests and 17 journeys including both Conversations tests. Unsigned guest Release bundle and widget verified. Simulator checks cannot verify AirPods, mic attribution, Siri or real VoiceOver navigation. |
| Coaching | The local Mac model selected an approved drill on invented input. A separate attempt returned no drill. Keep the authored review available independently. No claim of general correction, speaker approval or proficiency accuracy. Private observations stay separate by person and language. Levels stay at Gathering evidence pending [blinded validation](benchmarks/LearningStudyProtocol.md). |

An additional, isolated test copy passed the booking journey in each of the seven courses. The UI used a simulated peer, a granted permission fixture and a known text in place of microphone recognition. It exercised opt-in, mute, review, vocabulary save, retry, history removal, withdrawal, clipping and tap targets. The fixture was kept out of the app. The Mac reported six requested SpeechTranscriber locales supported but without installed assets and ar-SA unsupported. Check iPhone coverage separately.

An instrumented run of the [loopback test](../scripts/test-pilot.sh) at `0eee39b` scheduled 14,500 packets per direction every 20 ms over 290 seconds, with both clients and the relay on one Mac during simulator tests. All 29,000 arrived. A monotonic clock measured from just before sealing to just after opening each authenticated packet by sequence. Directional medians were 0.49 and 0.52 ms and nearest-rank p95 values were 0.71 and 0.76 ms. A single loopback run excludes capture, playback, Bluetooth and internet transit. Do not use these numbers as conversational latency.

[First hosted run](https://github.com/Roho9/Languify/actions/runs/51759710648) on Xcode 26.6 passed backend, core, app tests, 16 of 17 UI journeys and unsigned Release. The manual Vocabulary journey issued a multi-character input event for “laziness” and the detail showed only “l”. The follow-up checks every character in both manual entry tests before saving, retaining the full detail assertion. Both revised journeys and all 76 app tests passed locally. The exported detail and flashcard both showed the complete meaning.

Use [main CI](https://github.com/Roho9/Languify/actions/workflows/ci.yml?query=branch%3Amain) to check hosted execution for the exact commit. A queued or cancelled job does not verify a build. See [the backlog](MASTER_PLAN.md) for LF-90 through LF-92.

## Live Rewind speed · 23 December baseline

The [latency investigation](benchmarks/RewindLatency.md) covers the 27B model, a smaller response format, the private Mac launcher and 39 authored questions eligible for on-device answers. No app API or recording-window change. The first trial included machine suspension, timeouts, a poor Mandarin reply gloss and an English sentence treated as French. Those measurements cannot establish a speedup or language parity.

Local checks passed for 109 LanguifyKit, 9 benchmark, 7 Python and 219 backend tests, 16 source privacy checks, TypeScript, the backend build, dependency audit and offline contract replay. A temporary Mac package passed 21 tests including synthetic response decoding and journal persistence. Core Data reported a sandbox notification warning. See the latency investigation for the separate live model results. Use [main CI](https://github.com/Roho9/Languify/actions/workflows/ci.yml?query=branch%3Amain) for executed simulator tests and unsigned Release verification. A current iPhone and AirPods run and speaker review are still required.

## Seven-language update

[Research, language matrix and limitations](MULTILINGUAL.md) cover the new Mandarin Chinese, Hindi, Spanish, Modern Standard Arabic and French courses and the existing Tamil and Malayalam courses. The interface is English. Each language has 6 offline exchanges and 21 starter entries. Listening before reading, replying from memory, marking a hint and returning for another try work alongside the journal, quizzes and review. The microphone is optional for this learning path. Rewind adds an optional matching voice after the English explanation for an explicit reply request.

On `codex/seven-languages` the local checks on 19 December were as follows.

| Layer | Evidence |
|---|---|
| iPhone source | Debug modules emitted for arm64 iPhoneOS and iPhoneSimulator with Xcode 27.3, including widget and app tests. UI tests type-checked. [Hosted CI](https://github.com/Roho9/Languify/actions/workflows/ci.yml?query=branch%3Acodex%2Fseven-languages) records execution separately. |
| Swift | 102 LanguifyKit tests and 17 tests against actual starter, progress and journal sources in a temporary Mac package passed. The latter overlap iOS coverage. macOS could not register Core Data change notifications in this sandbox. |
| Service | 110 tests, two TypeScript checks, build and dependency audit passed. Historical replay admitted 94 of 98 responses, rejecting 4 on script. A local model supplied replies for 7 of 7 invented questions on the second run. Language review is open. |
| Benchmarks | 9 Swift and 7 Python tests passed. Archived Tamil results were replayed unchanged. Mock transcripts exercise the seven-language harness. [Quick Mac buffer run](../Results/Raw/buffer/buffer-20261219T192049Z.json) passed 120 of 120 boundaries, 250 ns worst median append and 0.162 ms median 120-second snapshot. |
| Privacy | 16 source checks passed. Export and both deletion modes include inactive profiles. Physical-device and network validation remain open. |

The previous Debug build opened on an iPhone with its selected speech model ready. This does not establish speech or AirPods performance for the seven-language build. No TestFlight or App Store release is claimed.

## Previous release-readiness work

- Live Rewind now requires participant agreement in the app. The shortcut opens the app. Audio capture, pending permission grants, route changes and asynchronous answers respect stop and privacy changes. A larger listening window or expanded automatic use requires renewed agreement.
- The processor disclosure governs permission to share text. The client checks the endpoint and disclosure, scopes credentials to the service and requires a completed deletion response before relinquishing credentials. Unconfirmed transcript fragments stay out of the journal.
- Offline onboarding and Family replies for Tamil and Malayalam lead to saving, sentence building and spaced review. Journal edits detect duplicates and persist topics. Failed saves roll back and surface errors. Recognition feedback is separate from validated assessments.
- Fastify validates model results, limits concurrent inference and reservations, accounts for day boundaries and revokes sessions. Production ingress requires a trusted installation verifier that has yet to be supplied. See the [deployment plan](PRODUCTION_DEPLOYMENT.md) before connecting real users.
- Independent reviews prompted fixes to consent scope, late writes, expired credentials, incomplete deletion responses, concurrent test fixtures, sync handling and guest metadata. Repeat independent review against the signed build and actual service.

See [workstream ownership and commits](AGENT_COORDINATION.md), [design decisions](ARCHITECTURE_DECISIONS.md) and the [prioritized backlog](MASTER_PLAN.md).

## Earlier evidence from 15 December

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

The [first hosted run](https://github.com/Roho9/Languify/actions/runs/49606216590/job/152762768339) at `5a42659` passed 42 app tests and four UI journeys before cancellation. Large-text auditing reported a small hit area on the step indicator. Onboarding now provides a visible step count with a decorative progress bar in a 44-point minimum area. The original audit remains enabled.

[CI on bbe4b5d](https://github.com/Roho9/Languify/actions/runs/49609578241) passed all three jobs. Xcode 26.6 on an iPhone 17 Pro simulator with iOS 26.5 ran 46 app tests and 10 UI tests. The unsigned generic iPhone Release build passed bundle checks covering the guest flags, widget, assets, version, manifest and usage descriptions. [PR 1](https://github.com/Roho9/Languify/pull/1) was merged at `0c65229` with the same source tree. Its [main run](https://github.com/Roho9/Languify/actions/runs/49616012224) passed.

Review of 32 synthetic screenshots revealed that the simulator ignored a requested appearance change. Both images labeled dark were light. It also exposed a duplicate word on the flashcard back and a premature Download button before model availability was known. The follow-up uses a Debug-only appearance selection and verifies the actual screenshot luminance. It removes the duplicate line, checks speech assets before offering a download, adjusts unscored practice instructions and includes goals and saved-context screenshots. A subsequent review also identified stale Quick Check questions when changing languages. Changing language now resets the Learn navigation stack and stops prior playback. Confirm the behavior on hardware in G4. Check the [branch runs](https://github.com/Roho9/Languify/actions/workflows/ci.yml?query=branch%3Acodex%2Frelease-readiness) for post-merge builds and the ios-screenshots artifact.

[PR 2](https://github.com/Roho9/Languify/pull/2) merged at `81b13e3` and [all three main jobs](https://github.com/Roho9/Languify/actions/runs/49716471040) passed. On Xcode 27.3, Swift 6.4.4 rejected ActivityKit updates and endings because the build inferred main actor isolation on the shared attributes. Marking `ListeningActivityAttributes` nonisolated keeps the value type usable across actors. The session controller remains on the main actor.

With that fix, the Swift compiler emitted Debug modules for LanguifyKit, the app, the widget and app tests and type-checked the UI tests against the arm64 iPhoneOS and iPhoneSimulator 27.3 SDKs. All 16 source privacy checks passed. Local `xcodebuild` stopped at nested package sandboxing. Hosted CI covers the full project build. Signing, model availability, capture and AirPods routing still require a physical iPhone.

## Performance evidence

- [Quick shipping buffer run](../Results/Raw/buffer/buffer-20261215T173859Z.json) on Mac, 120 of 120 sample boundaries exact. Worst median append 209 ns, 120-second snapshot median 0.152 ms, sustained growth 16 KB. Existing [regression thresholds](../Benchmarks/regression-thresholds.json) are 2,000 ns, 1.5 ms and 1,024 KB respectively.
- The [Mac memory probe](../Results/Raw/memory/memory-20261215T180255Z.json) on `bbe4b5d` used three fresh processes per setting. The 120-second shipping ring added 3.77 MiB when filled and 11.11 MiB with a snapshot. Process footprint stayed at the latter value just after clearing. Allocator footprint does not establish whether individual samples remain readable. Check clearing and long-session memory on hardware.
- A local SpeechTranscriber check returned zero supported locales. A two-clip synthetic smoke test produced no hypotheses. Do not infer Tamil or Malayalam iPhone availability from this Mac environment.
- On the hosted `bbe4b5d` simulator the journal save p50/p95 was 1.50/5.83 ms, review was 1.41/3.98 ms and launch to responsive first frame took 6.33, 11.54 and 9.50 s (mean 9.12 s). This is a noisy Debug runner with a fresh test store. Profile actual startup on the signed build.
- [Journal workload](../AppTests/JournalPerformanceTests.swift) on a fresh, local Mac debug SwiftData store, 100 individual inserts followed by 100 FSRS reviews. Save p50/p95 was 0.376/0.617 ms, review p50/p95 was 0.415/0.542 ms. This measures repository operations without SwiftUI rendering.
- Two separate guest API calls with invented English-mixed text took 25.87 s for Tamil and 17.66 s for Malayalam, including local inference. Those samples are too slow to establish viable conversational latency. The guarded 27B pilot median was 17.26 s. No paid inference was used.
- iPhone startup, speech latency, total question time, energy, peak memory, thermal behavior, interactive review and hosting costs require new measurements. Follow the [device protocol](benchmarks/DeviceTestProtocol.md) and record distributions per device before setting ship budgets.

## Gates and next actions

1. With approval for device signing, run H1–H9 on two controlled iPhones in separate rooms. Test both headset routes and coaching consent combinations before wider use. Run the Live Rewind [hardware checks](DEVICE_VALIDATION.md) on signed iPhones with AirPods. Start with synthetic speech, permission changes, interruption, lock, Stop, Bluetooth loss, deletion and offline behavior. Verify both language assets and Siri separately. Do not use private family recordings as test fixtures.
2. After separate study approval, run consented, bilingual evaluation with reviewers. Validate lesson text and model quality separately. Confirm actual capabilities before finalizing store copy and screenshots.
3. Approve the processor, retention, budget and hosting. Implement and verify installation ownership at the gateway, TLS, backups, restore and monitoring in staging. Publish and verify privacy and support URLs, then perform end-to-end privacy review.
4. Verify rights, disclosures, program membership, app identifiers, signing, CloudKit and export classification. The local signing check reported zero valid identities. Complete the [submission packet](APP_STORE_RELEASE.md) and [release checklist](RELEASE_CHECKLIST.md) with founder approval.

Implementation remains in progress. Physical validation, a signed archive, TestFlight readiness, submission readiness, submission, approval and public release are all outstanding. No services were purchased or deployed and no agreements were accepted.
