# Working on Languify

Read [status](docs/STATUS.md), [backlog](docs/MASTER_PLAN.md), [decisions](docs/ARCHITECTURE_DECISIONS.md) and [device gates](docs/DEVICE_VALIDATION.md) before editing. Check the working tree and preserve unrelated edits. Use topic branches and isolated checkouts for parallel work. Coordinate interface changes in [ownership](docs/AGENT_COORDINATION.md).

## Invariants

- Ask for everyone’s agreement at every start. A shortcut may open Rewind. It cannot start a microphone session. Stop, cancellation and deletion take precedence over deferred work. A larger window or expanded automatic use needs a fresh agreement.
- Keep samples in bounded memory, with local SpeechAnalyzer transcription. Never add uploads, transcripts to logs, secret values to the client, or test fixtures from private conversations. Test [all seven languages](docs/MULTILINGUAL.md), including Arabic layout, Mandarin readings and Latin spelling. Verify profiles and deletion across switches. Distinguish synthetic inputs, human review and device measurements.
- Only the [private Debug pilot](docs/CONVERSATIONS.md) may transmit live voice to a mutually accepted, ready partner under ADR-13. Keep Rewind and practice isolated. Never upload audio for storage or AI. Exercise the synthetic end-to-end path with `scripts/test-pilot.sh` after backend setup.
- Keep third-party AI off by default. Disclose the actual processor and retention. Gate each request, including retries, suggestions, lessons and tutor turns. Invalidate outstanding work on revocation. Do not save uncertain answers automatically. Never classify recognition confidence as pronunciation accuracy.
- Update Swift wire types and Zod schemas together. Protect quotas and authentication server-side. Keep collecting and storing the least data possible. No automatic account, billing or cloud enrollment.
- Edit project.yml and Config, regenerate with XcodeGen and commit generated source plists where changed. Keep Local.xcconfig, Distribution.xcconfig, databases, developer certificates and .env out of Git. Never sign, upload, deploy, incur fees, change pricing or accept agreements without specific approval.

## Checks

Use Xcode 26 with an installed iOS 26 runtime, XcodeGen, Node 22.17.1 or later 22.x and Python 3. Run relevant checks after each change and all before a candidate.

```sh
swift test --package-path Packages/LanguifyKit
swift test --package-path Benchmarks
python3 -I -B Benchmarks/Tests/test_asr.py
(cd backend && npm ci && npm run typecheck && npm run typecheck:bench && npm run build && npm test && node --import tsx bench/replay-contracts.ts)
python3 -I Benchmarks/scripts/privacy_checks.py --source-only
scripts/test-ios.sh
git diff --check
```

Inspect new screenshots and distinguish compiled targets from executed test suites. Never use old derived data as evidence for a new commit. Run the [benchmark procedures](docs/benchmarks/Reproduction.md) for critical-path changes. Update backlog, current evidence and decision records as features change. Review the [release gates](docs/RELEASE_CHECKLIST.md) before making any launch claim.
