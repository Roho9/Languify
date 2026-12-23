# Paired Live Rewind checks

The runner compares two generation paths on the same local Gemma model. Each row times retrieval, generation, validation and any fallback. It excludes audio capture, iPhone transcription, authentication, network transit between devices and spoken delivery. Report those separately.

## Reproduce

Use Node 22.17.1 or later 22.x and an already installed Ollama model. Run these commands inside the backend directory. The script accepts only invented built-in cases and connects only to Ollama on loopback. It does not install, unload or modify a model.

    npm ci
    npm run typecheck:bench
    npm test -- test/rewind-speed.test.ts
    node --import tsx bench/rewind-speed.ts --mode paired --passes 2 > /tmp/rewind-pairs.jsonl
    node --import tsx bench/rewind-speed.ts --mode paired --passes 2 --group mixed > /tmp/rewind-mixed.jsonl
    node --import tsx bench/rewind-speed-report.ts /tmp/rewind-pairs.jsonl /tmp/rewind-mixed.jsonl --review /tmp/rewind-review.csv > /tmp/rewind-report.json

Choose fresh file names each run. The report writes its CSV only if that path is unused. The runner emits a complete row per request on stdout and short progress messages on stderr. The scorer rejects duplicate, missing and mismatched pairs. It exits with status 1 after writing a report if the candidate introduced a flag. Investigate all flags, including cases that failed both paths.

- Mode defaults to paired. It alternates the first arm across fixtures and reverses the order on successive passes. Separate full and compact runs can be compared by passing both JSONL files to the report command. This preserves pre-change measurements but cannot remove order effects. Use the same model, model digest, runtime, inputs and seeds. Use the same source version within each arm. Run on stable external power and keep the Mac otherwise idle. Compare decodeTokensPerSecond for similar calls in both arms. A large change can obscure the effect of the format. The overOneMinute count flags severe overruns of the 55-second deadline, including possible machine suspension. The report keeps these attempts. Repeat the paired test under stable conditions before drawing speed conclusions. matchedOutputTokens sums all calls for each matched answer when token counts are available.
- The model defaults to Gemma 3 27B. Pass --model gemma3:12b only for a separate experiment. The benchmark adds an explicit [Ollama seed](https://docs.ollama.com/modelfile) to both arms, starting at 42 and increasing by one per pass. Use --seed 100 for a different start. All other options are those selected by the adapter. Seed control helps reproducibility but does not make results portable across versions or eliminate measurement noise.
- Use --languages ta,ml,zh,hi,es,ar,fr to select languages and --group dinner,tea,sentence,word,ambiguous,absent to select groups. These are the defaults. Include mixed explicitly to exercise the longer window. Each group has one fixture per language, so the small sample cannot establish production tail latency or equal translation quality.
- Before calling the pipeline, the runner checks [model residency](https://docs.ollama.com/api/ps). A resident model can still have a cold prompt cache. A nonresident model can still benefit from filesystem caching. Track load time, prompt tokens, generated tokens and [timings returned by Ollama](https://docs.ollama.com/api/usage). The row includes a hash of each system prompt and schema. A second generation is counted in the elapsed time and the multiCalls count. Confirm the exercised paths with the hashes. Same initial schema and system typically means both requests used the full path.
- The report separates all elapsed times, matched answered pairs passing both screens and matched pairs that also had both models resident. It includes cold and error counts per arm, scenario and language. The median averages the middle two measurements for an even sample. P95 uses nearest rank. In a group of seven it equals the maximum. Deterministic clarification must never be presented as model speed. Always show missing answers, controls, fallback counts and check failures alongside timings.

## Quality checks

| Group | Expected behavior |
|---|---|
| dinner | Recover the requested expression from the original slow dinner examples, with the contextual sense of wanting or needing, or drinking in Arabic. |
| tea | Preserve an offer of tea and suggest an affirmative reply to the explicit acceptance request. |
| sentence | Retain the train departure at six without inventing an arrival or time of day. |
| word | Locate the supplied word for a key in a new question. |
| ambiguous | Return both distinct candidates in a clarification without generating a translation. |
| absent | Withhold translation when the selected recognizer returned only English. Empty input is handled before model submission. |
| mixed | In a 120-second window, interpret the final negative about buying a ticket despite a preceding affirmative, an affirmative recognition alternative, English mixing and Romanized Indian-language transcripts. |

The checks cover response structure, expected status, native script, selected words, a small set of lexical cues, speaker and time additions, and negative polarity. They can flag valid paraphrases or miss plausible errors. Review the raw synthetic rows for sentence meaning, native spelling, reading, pronunciation hints, politeness, dialect, example quality, missing context and added claims. The CSV is a paired diagnostic sheet. Hide mode and shuffle order before independent speaker review using the [rubric](../../docs/benchmarks/TranslationReviewRubric.md). Only the full review can assess language quality.
