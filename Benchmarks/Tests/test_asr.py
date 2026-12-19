"""Offline scoring checks using invented sentences and mock recognizer outputs."""
import json
import shutil
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts"))
import make_asr_smoke
from asr_common import FIXTURES, ROOT, is_tamil_baseline, load_run, normalize
from compare_asr import compare
from make_asr_dataset import write
from score_asr import score


class SpeechTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)

    def mock_run(self, language):
        primary, companion = FIXTURES[language]["locales"]
        listing = f"Test Voice  {primary.replace('-', '_')}   # example"
        with patch.object(make_asr_smoke, "say", side_effect=lambda *args: write(args[-1], [1, -1])):
            path = make_asr_smoke.generate(language, listing, self.root)
        manifest = json.loads(path.read_text())
        results = []
        for clip, sample in zip(manifest["clips"], FIXTURES[language]["samples"]):
            # Deliberately put English first, like a sorted parallel run can.
            hypotheses = [dict(locale=companion, text="meeting", latencyMs=10),
                          dict(locale=primary, text=sample["text"], latencyMs=12)]
            results.append(dict(clipID=clip["clip_id"], sentenceID=clip["sentence_id"], condition="clean", rate="normal",
                                hypotheses=hypotheses, combinedLatencyMs=14, audioSeconds=2))
        run = dict(language=language, dataset=manifest["dataset"], manifestPath=str(path.relative_to(self.root)),
                   sourceLabel=manifest["source_label"], metadata={"runID": f"asr-{language}", "notes": []},
                   mode="parallel", locales=[primary, companion], results=results)
        raw = self.root / f"{language}.json"
        raw.write_text(json.dumps(run))
        return raw

    def test_all_languages_round_trip(self):
        for language in FIXTURES:
            with self.subTest(language=language):
                raw = self.mock_run(language)
                output, path = score(raw, self.root)
                self.assertEqual(output, json.loads(path.read_text()))
                self.assertNotIn("NaN", path.read_text())
                self.assertEqual(output["overall"]["target_hit_rate"], 1)
                self.assertEqual(output["overall"]["cer_mean"], 0)
                self.assertEqual(output["overall"]["wer_mean"], None if language == "zh" else 0)
                self.assertEqual(output["english_in_codeswitch"]["n_english_words"], 1)
                self.assertEqual(output["english_in_codeswitch"]["recall_en_model"], 1)
                self.assertFalse(is_tamil_baseline(output))

    def test_preserves_language_distinctions(self):
        for language, a, b in [("es", "año", "ano"), ("fr", "où", "ou"), ("hi", "दिन", "दीन"),
                               ("ml", "കല", "കാല"), ("zh", "家", "加"), ("ar", "أمل", "امل")]:
            self.assertNotEqual(normalize(a, language), normalize(b, language))
        self.assertEqual(normalize("مَرْحَبًا", "ar"), normalize("مرحبا", "ar"))
        self.assertEqual(normalize("CAFE\u0301", "fr"), "café")

    def test_general_arabic_voice_keeps_its_region(self):
        self.assertEqual(make_asr_smoke.select_voice("Voice ar_001  # example", "ar-SA"), ("Voice", "ar-001"))

    def test_denies_invalid_voice_and_empty_audio(self):
        with self.assertRaises(ValueError):
            make_asr_smoke.select_voice("Other Voice  es_ES   # hola", "es-MX")
        with patch.object(make_asr_smoke, "say", side_effect=lambda *args: write(args[-1], [0, 0])):
            with self.assertRaises(ValueError):
                make_asr_smoke.generate("es", "Voice  es_MX   # hola", self.root)

    def test_mismatched_manifest_and_locales_rejected(self):
        raw = self.mock_run("es")
        run = json.loads(raw.read_text())
        for changed in [dict(language="fr"), dict(locales=["es-MX", "en-IN"]), dict(results=[]),
                        dict(results=run["results"] * 2)]:
            raw.write_text(json.dumps({**run, **changed}))
            with self.assertRaises(ValueError):
                load_run(raw, self.root)
        run["results"][0]["hypotheses"].pop()
        raw.write_text(json.dumps(run))
        with self.assertRaises(ValueError):
            load_run(raw, self.root)

    def test_matching_pairs_only(self):
        first, second = self.mock_run("fr"), self.mock_run("hi")
        with patch("compare_asr.load_run", side_effect=lambda path: load_run(path, self.root)):
            self.assertEqual(compare(first, first)["by_condition"][-1]["n"], 2)
            with self.assertRaises(ValueError):
                compare(first, second)
            run = json.loads(first.read_text())
            run["results"].reverse()
            second.write_text(json.dumps(run))
            with self.assertRaises(ValueError):
                compare(first, second)

    def test_published_tamil_metrics(self):
        # Work on a copy. Never regenerate a committed result in place.
        raw = ROOT / "Results/Raw/asr/asr-20261022T184830Z.json"
        expected = json.loads((ROOT / "Results/Aggregated" / f"asr_{raw.name}").read_text())
        (self.root / "BenchmarkData").symlink_to(ROOT / "BenchmarkData")
        output, _ = score(Path(shutil.copy(raw, self.root)), self.root)
        self.assertTrue(is_tamil_baseline(output))
        self.assertFalse(is_tamil_baseline({**output, "language": "es"}))
        self.assertFalse(is_tamil_baseline({**output, "dataset": "another"}))
        for key in ("overall", "english_in_codeswitch", "confidence_calibration"):
            self.assertEqual(expected[key], {k: output[key][k] for k in expected[key]})
        for row in expected["conditions"]:
            actual = next(c for c in output["conditions"] if c["label"] == row["label"])
            self.assertEqual(row, {k: actual[k] for k in row})


if __name__ == "__main__":
    unittest.main()
