# AI service selection

## Speech and synthesis

Use Apple’s on-device SpeechAnalyzer when the target locale and installed assets are available. Check model status at runtime. Historical Mac results for synthetic Tamil and English do not establish iPhone support or accuracy. Test [all seven languages](MULTILINGUAL.md), mixed-language speech, dialects and voice availability on real devices. Use the offline learning path when speech assets are unavailable. No remote speech recognition or speech synthesis fallback is authorized.

## Contextual explanations

Ollama with Gemma 3 is the local development default. The Claude adapter uses the Anthropic SDK with an explicitly configured model, structured output, bounded timeout and no automatic model retries. The static prompt can use ephemeral prompt caching. Both providers validate model responses and reject malformed content. Valid structure cannot guarantee correct meaning.

**Provider decision remains open.** Test hosted alternatives only with a founder-approved spend cap and data terms. [Anthropic API retention](https://privacy.claude.com/en/articles/7996866-how-long-do-you-store-my-organization-s-data) describes default deletion within 30 days with contractual, policy, service and legal exceptions. Verify the organization’s actual arrangement before enabling real text, including whether zero retention is available. A local model only keeps text on the developer machine when Ollama actually runs there. Audio stays on the phone. See [deployment costs](PRODUCTION_DEPLOYMENT.md).

For the latest local model path, read the [Rewind latency investigation](benchmarks/RewindLatency.md) and [paired benchmark instructions](../backend/bench/rewind-speed.md).

## Bilingual diagnostic, 2026-12-15

[Raw pilot runs](../Results/Raw/bilingual/) use eight invented text examples per model, four per language, including code-switching, polite address and a requested word absent from the transcript. One local run per model, no native-speaker scoring. Timings are wall-clock medians across all attempts including errors and clarifications. The first two runs precede the latest validators.

| Model | Median | Outcomes | Observed concern |
|---|---|---|---|
| Gemma 3 12B | 12.98 s | 6 answered, 1 clarification, 1 error | Spoken summaries for Tamil and Malayalam hunger examples contradicted the card glosses. |
| Gemma 3 27B | 18.43 s | 6 answered, 1 clarification, 1 uncertain | Malayalam *vishappundu* received an apparently confident “beneficial” interpretation in a meal context. |
| Gemma 3 27B after validation changes | 17.26 s | 5 answered, 1 clarification, 2 uncertain | The Malayalam hunger case now abstains. Review tense and assumptions about who is speaking. |
| Claude | Unmeasured | SDK test doubles only | Credentials, approved budget and a live comparison are outstanding. |

This small uncontrolled run does not establish a latency improvement. These examples motivated narrow abstention checks and consistent word-card playback. The guards detect specific contradictions, without establishing general accuracy. The [historical pilot](benchmarks/PerformanceBaselines.md) used different inputs. Offline replay of 98 archived Tamil responses admitted 94 and rejected 4 on script checks. Replay cannot measure current model quality.

Run from `backend/` with already installed local models. Record new results separately with model digest, Git SHA and prompt version.

```sh
node --import tsx bench/multilingual.ts gemma3:27b
node --import tsx bench/bilingual.ts gemma3:12b
node --import tsx bench/bilingual.ts gemma3:27b
node --import tsx bench/replay-contracts.ts
```

The multilingual command exercises the seven current Rewind pipelines with invented text. Append a single code such as `ar` to repeat one language. The bilingual commands retain historical Tamil and Malayalam inputs. Compare the English description, the native reply and its reading independently. A returned answer can still contain the wrong register, speaker gender or reading. Review the [current findings](MULTILINGUAL.md#evidence-and-limits).

## Benchmark plan (required before launch)

Run on real, consented recordings. Suggested set: 50 clips per language, family-dinner conditions (phone on table, 1 to 3 m), mixed ages and regions (for Malayalam: at least central and northern Kerala; for Tamil: Chennai and Madurai/Kongu speech), 30% code-switched.

Measure per clip:

1. Recognition: word error rate on a hand-romanised reference (normalise spelling variants with `PronunciationScorer.normalize`), and target-word hit rate (is the word the learner asked about present in the transcript?).
2. Explanation: two bilingual reviewers grade correctness of meaning in context (0 to 2), script correctness, transliteration readability, and whether ambiguity was handled (asked vs guessed).
3. Latency: transcription ms and explanation ms (the app already logs both per question, without content).
4. Measure total billed tokens and spend from provider reporting divided by answered questions. The app usage endpoint counts actions, not tokens.

Acceptance bar before a public release: target-word hit rate of at least 80% and meaning correctness of at least 90% on answered questions, with a clarification rather than a wrong answer for the remainder.

`backend/scripts/smoke-explain.ts` exercises the live model on on-device recognition of synthetic Tamil speech and is the starting point for the explanation half of this benchmark.
