# Physical iPhone validation

No physical-device case has been marked passed. Use [the executable checklist](TESTING_CHECKLIST.md) as the single case register and [the Instruments protocol](benchmarks/DeviceTestProtocol.md) for suspended, warm, long-running and interrupted workloads. Record build SHA, exact hardware, OS build, route and language model version for each attempt. Use invented speech or material cleared for this purpose. Keep recordings and private transcripts out of Git and issue trackers.

| Order | Coverage | Pass condition |
|---|---|---|
| 1 | A1–A16, E1–E5 · start, denial, interruption, restart, pause, reset, call, stop, deletion | Mic state matches visible state. No late capture, unintended upload, stale save or automatic restart after reset. |
| 2 | D1–D10 · [all seven languages](MULTILINGUAL.md), English mixing, models, switches and offline behavior | Record asset availability and output script for each locale. Distinguish a missing model from silence. Check [evaluation thresholds](AI_PROVIDERS.md) with reviewers per language. |
| 3 | B and C · Siri, lock, foreground/background, wired and Bluetooth | Start opens the app. Stop works. Any unauthorised playback or exposed content blocks release. Always test the in-app alternative. |
| 4 | F and G · privacy, durable storage, optional sync, accessibility | Reopen after local saves, upgrades and deletion. Retry deletion after network loss. No accidental re-sync. Test VoiceOver, contrast, large type and Reduce Motion. Run account and billing cases only in an approved test environment. |
| 5 | D1–D6 in the performance protocol · energy, latency and memory | Compare repeated idle, listening, lock and question runs. No unbounded growth after filling the ring. Establish device budgets from captured p50 and p95, battery, thermal and error data. |

For each failure record reproduction, expected behavior, observed state, severity and retest SHA. Separate unsupported functionality from regressions. A device-specific failure must result in a verified fallback or narrower claims before release.

## Live Rewind response time

Use the [seven-language cases](../backend/bench/rewind-speed.md) with invented speech. With everyone’s agreement and a private output route, repeat an authored question, then a novel sentence, a word hint, a negative sentence and an ambiguous request in each language. Record the interval from asking to the first audible **correct** answer separately from the card time. Check the card’s transcript and timing details. Count local matches, fallbacks, wrong answers, timeouts and abstentions. Include first use after idle and warm runs. Keep only timings and aggregate judgments.

Repeat with a 120-second window, competing questions, weak speech, mixed English and a disconnected service. Check that an old response never replaces a newer card or interrupts its automatic speech. Stop during transcription and generation, switch language and disconnect AirPods before playback. Verify the guest usage count stays unchanged on a local match. [Rewind measurements](benchmarks/RewindLatency.md) exclude device and audio costs.

## Private calls

Use [H1–H9](TESTING_CHECKLIST.md#h-conversations--private-debug-only-physical-checks-pending) on both devices with the existing Rewind cases before and after. Verify AirPods HFP voice separately from Rewind’s preferred built-in input and private A2DP response route. Measure first correct **audible** answer in addition to time to card. No physical result may be inferred from a socket, simulator, microphone icon or Mac benchmark.
