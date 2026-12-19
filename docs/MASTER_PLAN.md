# Engineering backlog

Updated 2026-12-19. [Status](STATUS.md) records evidence. P0 blocks the public launch. P1 protects quality before a broader beta. Owner names refer to [workstreams](AGENT_COORDINATION.md). Each row separates implementation and observed acceptance.

| ID / phase | Priority · owner | Dependencies | Status · acceptance | Evidence · open constraint |
|---|---|---|---|---|
| LF-00 · Audit | P0 · Architecture, QA | None | Complete when source, history, feasibility and runnable baselines are recorded | Clean main at 61e1006, 69 core, 6 harness, 38 API tests. Local simulator service denied. |
| LF-10 · Capture | P0 · Audio | LF-00 | Implemented. Stop must clear and prevent stale writes, reset cannot restart paused input, no recording before agreement | cb70219, b167849, 03795cf. Pending A1–A16 and E1–E5 on hardware. |
| LF-11 · Platform | P0 · Apple | LF-10 | Implemented guarded shortcuts and route confirmation. Verify no leaked answers after disconnect, clear fallbacks for unavailable Siri and models | e3daf55 and [device gates](DEVICE_VALIDATION.md). Needs iPhone, AirPods, language assets. |
| LF-20 · Rewind | P0 · Intelligence | LF-10 | Text-only consent and validation implemented. Per language require ≥80% target hits and ≥90% correct meanings among answers plus abstention review | Synthetic probes found incorrect glosses. 253ce99 adds guards. Natural recordings with permission and bilingual reviewers missing. |
| LF-21 · Journal | P0 · Architecture | LF-00 | Offline save, topic search, edit, duplicate protection, export and deletion implemented. Require durable reopen and migration, no silent save loss | f5c43ad, 03795cf, Mac tests. Verify on-device restart and optional iCloud deletion. |
| LF-30 · Learning | P1 · Pedagogy | LF-21 | Offline family reply → save → review implemented. No scientific pronunciation claim. Verify progress and practice on real voices | bfd8139, a6ada19, package tests. Needs speaker review and voice asset audit. |
| LF-31 · Multilingual practice | P0 · Pedagogy, Speech and QA | LF-11, LF-20, LF-30 | Seven languages have equal offline coverage and independent progress. Require review of all 42 exchanges and 147 entries, plus voice, locale, switch, privacy and reply checks per language | [Research and test matrix](MULTILINGUAL.md). Linguistic and physical-device sign-off open. |
| LF-40 · Presentation | P1 · UX, QA | LF-30 | Inspect screens, largest text size, dark mode, VoiceOver, Reduce Motion. Approve icon provenance and listing images | 61c2b34, [design](DESIGN.md). Simulator evidence in status. Hardware and visual sign-off open. |
| LF-50 · Hosted API | P0 · Infrastructure | LF-00 | Local hardening implemented. Verify install ownership, TLS boundary, persistent recovery and spend ceiling in staging | 081b7b5, dc61990. Gateway, attestation, hosting and processor approval outstanding. |
| LF-51 · Billing and account | P1 · Apple, Infrastructure | LF-50, founder decision | Deferred and gated. Require Apple revocation, purchase binding, grace and revocation tests and approved terms before enabling | Guest release defaults, c741ae6. No price or subscription activation. |
| LF-60 · Safety | P0 · Privacy, Review | LF-10, LF-20, LF-50 | Initial review complete. Require device and network tests plus final independent review of exact candidate | [Threat model](SECURITY_REVIEW.md), 16 source checks. Remaining cloud, logging, legacy identity and retention questions. |
| LF-70 · TestFlight | P0 · Release | LF-11, LF-20, LF-31, LF-40, LF-50, LF-60 | Blocked. Validate signed archive and distribute only after founder approval | Team assets, verified API and iPhone acceptance required. |
| LF-80 · Store | P0 · Release, founder | LF-70 | Draft packet ready. Require approved copy, screenshots, rating, disclosures, legal review and explicit submission approval | [Packet](APP_STORE_RELEASE.md). No submission or public availability. |

Next, prioritize a private hardware session with invented inputs, then a consented language evaluation. In parallel build and validate the authenticated private gateway against the guest contract before enabling real cloud text.
