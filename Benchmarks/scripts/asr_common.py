"""Shared manifest validation and language-aware ASR scoring (stdlib only)."""
import json
import re
import unicodedata
from pathlib import Path

from stats import approx_substring_distance, levenshtein
from tamil_romanize import skeleton

ROOT = Path(__file__).resolve().parents[2]
FIXTURES = json.loads((ROOT / "Benchmarks/Fixtures/asr_smoke.json").read_text())
TAMIL_PILOT = "asr_tamil_synthetic_v1"
LEGACY = {TAMIL_PILOT, TAMIL_PILOT + "_clean_normal", "asr_windows_v1"}


def is_tamil_baseline(aggregate):
    """Only apply the pilot's thresholds to its own full reference set."""
    return (aggregate.get("language", "ta") == "ta"
            and aggregate.get("dataset", TAMIL_PILOT) == TAMIL_PILOT
            and aggregate["overall"]["n_clips"] == 560
            and aggregate.get("locales", FIXTURES["ta"]["locales"]) == FIXTURES["ta"]["locales"])


def normalize(text, language):
    if language == "ta":
        return skeleton(text)  # Retain the published pilot's phonetic metric.
    text = unicodedata.normalize("NFC", text.casefold())
    if language == "ar":
        text = re.sub("[ـً-ْٰ]", "", text)  # tatweel, optional short vowels and shadda
    # Preserve Indic vowel signs, viramas and Latin accents. Split punctuation.
    letters = "".join(ch if unicodedata.category(ch)[0] in "LMN" else " " for ch in text)
    return " ".join(letters.split())


def target_cer(target, hypothesis, language):
    tokens = hypothesis.split()
    if language == "zh":
        # Unsegmented Han text has no reliable whitespace word boundaries.
        return approx_substring_distance(target, "".join(tokens)) / len(target)
    spans = ["".join(tokens[i:i + k]) for k in (1, 2, 3) for i in range(len(tokens) - k + 1)]
    if language == "ta":
        # Historical scoring allows attached particles at either end of a span.
        spans += [s[-len(target):] for s in spans if len(s) > len(target)] + [s[:len(target)] for s in spans if len(s) > len(target)]
    return min((levenshtein(target, span) / len(target) for span in spans), default=1.0)


def unique(items, key):
    index = {item[key]: item for item in items}
    if not index or len(index) != len(items):
        raise ValueError(f"Missing or duplicate {key} entries")
    return index


def load_run(path, root=ROOT):
    run = json.loads(Path(path).read_text())
    dataset = run["dataset"]
    manifest = json.loads((root / run.get("manifestPath", f"BenchmarkData/Manifests/{dataset}.json")).read_text())
    language = run.get("language", manifest.get("language", "ta" if dataset in LEGACY else None))
    if (language not in FIXTURES or manifest["dataset"] != dataset or manifest.get("language", language) != language
            or (dataset in LEGACY and language != "ta")):
        raise ValueError("Mismatched or unsupported dataset language")
    run["language"] = language
    locales = FIXTURES[language]["locales"]
    if run["locales"] not in (locales, locales[:1]):
        raise ValueError(f"Invalid locales for {language}")
    annotations = manifest.get("annotations")
    if dataset == "asr_windows_v1":
        annotations = annotations or "BenchmarkData/Annotations/tamil_pilot_v1.json"
    if not annotations:
        raise ValueError("A manifest must name its annotations file")
    data = json.loads((root / annotations).read_text())
    if data.get("language", language) != language:
        raise ValueError("Annotations language differs from the run")
    sentences = unique(data["sentences"], "id")
    clips = unique(manifest["clips"], "clip_id")
    unique(run["results"], "clipID")
    rows = []
    for r in run["results"]:
        clip = clips[r["clipID"]]
        if (clip["sentence_id"] != r.get("sentenceID", r.get("sentence_id"))
                or clip["condition"] != r["condition"] or clip["rate"] != r["rate"]):
            raise ValueError("Run and manifest clips do not match")
        sentence = sentences[clip["sentence_id"]]
        ids = clip.get("sentences") or [sentence["id"]]
        ref = normalize(" ".join(sentences[i]["text"] for i in ids), language)
        target = normalize(sentence["target"]["native"], language).replace(" ", "")
        if not target or not ref:
            raise ValueError("Empty normalized reference or target")
        hyps = unique(r["hypotheses"], "locale") if r["hypotheses"] else {}
        if not r.get("error") and set(hyps) != set(run["locales"]):
            raise ValueError("Missing or mismatched recognition locale")
        primary, english = (hyps.get(locale) for locale in locales)
        hyp = normalize(primary["text"], language) if primary else ""
        ref_c, hyp_c = ref.replace(" ", ""), hyp.replace(" ", "")
        rows.append(dict(raw=r, sentence=sentence, primary=primary, english=english, ref=ref, hyp=hyp,
                         cer=levenshtein(ref_c, hyp_c) / len(ref_c), exact=ref_c == hyp_c,
                         target_cer=target_cer(target, hyp, language)))
    return run, rows
