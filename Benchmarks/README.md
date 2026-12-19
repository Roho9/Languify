# Speech recognition checks

Run from the repository root on macOS 26 or later with Xcode 26 and Python 3.
The offline tests use generated data, mock transcripts and archived Tamil results.
They require neither a microphone nor a speech model.

```sh
swift test --package-path Benchmarks
python3 -I -B Benchmarks/Tests/test_asr.py
```

## Run a synthetic check on a Mac

Choose one language code. Each check uses three provisional sentences, including
a switch into English. The recognizer requests the same two locales as the app.
The raw run records Apple's resolved locales in its metadata.

| Language | Code | Primary | English |
| --- | --- | --- | --- |
| Tamil | ta | ta-IN | en-IN |
| Malayalam | ml | ml-IN | en-IN |
| Mandarin Chinese | zh | zh-CN | en-US |
| Hindi | hi | hi-IN | en-IN |
| Spanish | es | es-MX | en-US |
| Modern Standard Arabic | ar | ar-SA | en-US |
| French | fr | fr-FR | en-US |

```sh
python3 -I -B Benchmarks/scripts/make_asr_smoke.py es
(cd Benchmarks && swift run -c release LanguifyBench asr --language es)
# Substitute the run ID printed above.
python3 -I -B Benchmarks/scripts/score_asr.py Results/Raw/asr/<runID>.json
```

The generator uses a local macOS voice and writes audio, annotations and the
manifest under the ignored `BenchmarkData/Audio/asr_smoke_es_v1/` directory.
For Arabic it can also use a general `ar-001` voice. The manifest identifies the
voice and region separately from the requested `ar-SA` recognizer. Missing voices,
silent audio and unsupported recognizers are errors. Voice and model availability
vary by Mac. The first file-mode run may download Apple's speech models.

For a single pass, append `--locales es-MX`. Use `--buffer` or `--vad` to test
in-memory audio once the models are installed. For stage timings and transcriber
configurations run `asr-profile --language es` and `asr-variants --language es`
in place of `asr --language es`. Both accept a repository-relative WAV path.

## Compare runs

Use `--manifest PATH` for additional datasets. Follow the generated manifest
and annotation format, using repository-relative paths, unique clip IDs and
a stable dataset ID. Set `language` in the manifest and tag English words
explicitly with `english_words` on each code-switched sentence. Use synthetic
inputs. Raw runs contain hypotheses, so keep private speech out of the repository.

```sh
python3 -I -B Benchmarks/scripts/compare_asr.py Results/Raw/asr/<base>.json Results/Raw/asr/<candidate>.json
```

Paired comparisons require identical ordered clips, dataset, language and locale
selection. They omit the first clip for model warm-up. The original no-argument
commands still target the [Tamil pilot](../docs/benchmarks/Reproduction.md).
Only that full pilot has thresholds in the regression check.

The scorer preserves the historical Tamil phonetic metric. Other languages use
case-folded Unicode text and retain accents and Indic vowel signs. Arabic omits
optional vowel marks, shadda and tatweel. Mandarin uses character error rate and
substring matching, with word error rate left unset because word boundaries
are unavailable. A romanized hypothesis can differ from a native-script reference.
Compare runs within each language. These small synthetic checks cannot establish
recognition quality for real families, accents, iPhones or AirPods.
