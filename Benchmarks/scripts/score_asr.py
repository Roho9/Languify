#!/usr/bin/env python3 -I
"""Scores an ASR run (Results/Raw/asr/*.json) against its manifest
annotations and writes Results/Aggregated/asr_<runID>.json.

Usage: python3 -I Benchmarks/scripts/score_asr.py [Results/Raw/asr/<run>.json]
Defaults to the newest full Tamil pilot run.
"""
import json
import math
import sys
from collections import defaultdict
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
from stats import auroc, bootstrap_ci, levenshtein, mean, percentile, wilson  # noqa: E402
from asr_common import TAMIL_PILOT, load_run, normalize
from tamil_romanize import latin_words  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]


def newest_full_run():
    runs = sorted((ROOT / "Results/Raw/asr").glob("*.json"))
    for path in reversed(runs):
        run = json.loads(path.read_text())
        if run["dataset"] == TAMIL_PILOT and len(run["results"]) == 560:
            return path
    raise ValueError("Supply the path to a raw speech run. No full Tamil pilot found.")


def finite(value):
    # JSON has no NaN. A tiny smoke test may have no misses, hits or confidence.
    if isinstance(value, dict):
        return {key: finite(item) for key, item in value.items()}
    if isinstance(value, (list, tuple)):
        return [finite(item) for item in value]
    return None if isinstance(value, float) and not math.isfinite(value) else value


def score(run_path: Path, root=ROOT):
    run, scored = load_run(run_path, root)
    language = run["language"]
    rows = []
    for result in scored:
        r, s = result["raw"], result["sentence"]
        primary, en = result["primary"], result["english"]
        ref, hyp = result["ref"], result["hyp"]
        # Latin letters alone don't identify English in e.g. Spanish.
        if language != "ta" and s["category"] == "codeswitch" and not s.get("english_words"):
            raise ValueError("Provide english_words for code-switched annotations")
        english = [normalize(w, language) for w in s.get("english_words", latin_words(s["text"]) if language == "ta" else [])]
        primary_words = set(hyp.split())
        en_words = set(normalize(en["text"], language).split()) if en else set()
        rows.append(dict(
            clip=r["clipID"], sentence=s["id"], category=s["category"], condition=r["condition"], rate=r["rate"], snr=r.get("snrDb"),
            cer=result["cer"],
            wer=levenshtein(ref.split(), hyp.split()) / len(ref.split()) if language != "zh" else None,
            exact=result["exact"],
            target_hit=result["target_cer"] <= 0.2,
            english_total=len(english),
            english_primary=sum(w in primary_words for w in english),
            english_en=sum(w in en_words for w in english),
            english_union=sum(w in primary_words or w in en_words for w in english),
            conf_mean=primary.get("meanConfidence") if primary else None,
            conf_min=primary.get("minConfidence") if primary else None,
            latency_primary=primary["latencyMs"] if primary else None,
            latency_combined=r["combinedLatencyMs"],
            audio_s=r["audioSeconds"],
            error=r.get("error"),
        ))

    def summarize(subset, label):
        groups = defaultdict(list)
        for x in subset:
            groups[x["sentence"]].append(x)
        hits = sum(x["target_hit"] for x in subset)
        exact = sum(x["exact"] for x in subset)
        cer = [x["cer"] for x in subset]
        lat = [x["latency_combined"] for x in subset]
        rtf = [x["latency_primary"] / 1000 / x["audio_s"] for x in subset if x["latency_primary"] and x["audio_s"]]
        summary = dict(
            label=label, n_clips=len(subset), n_sentences=len(groups),
            cer_mean=mean(cer), cer_ci95=bootstrap_ci(groups, lambda xs: mean([x["cer"] for x in xs])),
            wer_mean=mean([x["wer"] for x in subset]) if language != "zh" else None,
            wer_ci95=bootstrap_ci(groups, lambda xs: mean([x["wer"] for x in xs])) if language != "zh" else None,
            target_hit_rate=hits / len(subset), target_hit_ci95=wilson(hits, len(subset)),
            exact_rate=exact / len(subset),
            latency_ms=dict(p50=percentile(lat, 50), p90=percentile(lat, 90), p95=percentile(lat, 95), max=max(lat) if lat else None),
            primary_real_time_factor_p50=percentile(rtf, 50),
            errors=sum(1 for x in subset if x["error"]),
        )

        if language == "ta":
            summary["ta_real_time_factor_p50"] = summary["primary_real_time_factor_p50"]
        return summary

    def cond_key(x):
        if x["condition"] == "clean":
            return f"clean/{x['rate']}"
        if x["condition"] in ("pink_noise", "english_babble"):
            return f"{x['condition']}/{x['snr']:+.0f}dB"
        return x["condition"]

    by_condition = defaultdict(list)
    for x in rows:
        by_condition[cond_key(x)].append(x)
    order = ["clean/slow", "clean/normal", "clean/fast", "pink_noise/+20dB", "pink_noise/+10dB", "pink_noise/+0dB", "pink_noise/-5dB", "english_babble/+10dB", "english_babble/+0dB", "overlapping_speaker"]
    order += sorted(set(by_condition) - set(order))
    conditions = [summarize(by_condition[k], k) for k in order if k in by_condition]

    clean = by_condition.get("clean/normal", [])
    categories = []
    for cat in dict.fromkeys(["everyday", "uncommon", "idiom", "codeswitch"] + [x["category"] for x in clean]):
        sub = [x for x in clean if x["category"] == cat]
        if sub:
            categories.append(summarize(sub, f"clean/normal/{cat}"))

    cs = [x for x in clean if x["category"] == "codeswitch"]
    en_total = sum(x["english_total"] for x in cs)
    primary_hits = sum(x["english_primary"] for x in cs)
    union = sum(x["english_union"] for x in cs)
    if language == "ta":
        # Preserve the historical pilot's best-per-clip convention.
        union = sum(max(x["english_primary"], x["english_en"]) for x in cs)
    english = dict(
        n_english_words=en_total,
        recall_primary_model=primary_hits / en_total if en_total else None,
        recall_primary_ci95=wilson(primary_hits, en_total) if en_total else None,
        recall_en_model=sum(x["english_en"] for x in cs) / en_total if en_total and len(run["locales"]) > 1 else None,
        recall_union=union / en_total if en_total and len(run["locales"]) > 1 else None,
    )
    if language == "ta":
        english.update(recall_ta_model=english["recall_primary_model"], recall_ta_ci95=english["recall_primary_ci95"])

    # Does recogniser confidence flag target-word misses? (all conditions)
    with_conf = [x for x in rows if x["conf_min"] is not None and x["conf_mean"] is not None]
    calibration = dict(
        n=len(with_conf),
        auroc_min_conf_detects_target_miss=auroc([1 - x["conf_min"] for x in with_conf if not x["target_hit"]], [1 - x["conf_min"] for x in with_conf if x["target_hit"]]),
        mean_conf_when_hit=mean([x["conf_mean"] for x in with_conf if x["target_hit"]]),
        mean_conf_when_miss=mean([x["conf_mean"] for x in with_conf if not x["target_hit"]]),
        miss_rate_when_min_conf_below_0_5=(lambda s: sum(not x["target_hit"] for x in s) / len(s) if s else None)([x for x in with_conf if x["conf_min"] < 0.5]),
        miss_rate_when_min_conf_at_least_0_5=(lambda s: sum(not x["target_hit"] for x in s) / len(s) if s else None)([x for x in with_conf if x["conf_min"] >= 0.5]),
    )

    out = dict(
        source_run=str(run_path.relative_to(root)), language=language, dataset=run["dataset"], locales=run["locales"],
        metadata=run["metadata"], source_label=run["sourceLabel"], mode=run["mode"],
        overall=summarize(rows, "all"), conditions=conditions, categories_clean_normal=categories,
        english_in_codeswitch=english, confidence_calibration=calibration,
        worst_clean_examples=sorted(([dict(clip=x["clip"], cer=x["cer"]) for x in clean]), key=lambda d: -d["cer"])[:8],
        cold_start_first_clip_ms=rows[0]["latency_combined"] if rows else None,
    )
    out = finite(out)
    dest = root / "Results/Aggregated" / f"asr_{run['metadata']['runID']}.json"
    dest.parent.mkdir(parents=True, exist_ok=True)
    dest.write_text(json.dumps(out, ensure_ascii=False, indent=1, allow_nan=False))
    return out, dest


def main():
    path = Path(sys.argv[1]) if len(sys.argv) > 1 else newest_full_run()
    if not path.is_absolute():
        path = ROOT / path
    out, dest = score(path)
    print(f"Run {out['metadata']['runID']}  ({out['language']}, {out['source_label']})  mode={out['mode']}")
    print(f"{'condition':24} {'clips':>5} {'CER':>6} {'95% CI':>15} {'WER':>6} {'target hit':>10} {'95% CI':>15} {'lat p50':>8} {'p95':>6}")
    for c in out["conditions"] + out["categories_clean_normal"]:
        wer = f"{c['wer_mean']:.3f}" if c['wer_mean'] is not None else "n/a"
        print(f"{c['label']:24} {c['n_clips']:5} {c['cer_mean']:6.3f} [{c['cer_ci95'][0]:.3f},{c['cer_ci95'][1]:.3f}] {wer:>6} {c['target_hit_rate']*100:9.1f}% [{c['target_hit_ci95'][0]*100:5.1f},{c['target_hit_ci95'][1]*100:5.1f}] {c['latency_ms']['p50']:8.0f} {c['latency_ms']['p95']:6.0f}")
    print("English words in code-switched speech:", json.dumps(out["english_in_codeswitch"]))
    print("Confidence calibration:", json.dumps(out["confidence_calibration"]))
    print("Cold start first clip ms:", out["cold_start_first_clip_ms"])
    print("Worst clean/normal:")
    for w in out["worst_clean_examples"][:5]:
        print("  ", w)
    print(f"Wrote {dest.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
