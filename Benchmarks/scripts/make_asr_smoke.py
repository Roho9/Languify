#!/usr/bin/env python3 -I
"""Make a small synthetic speech check. Keep the historical Tamil pilot untouched."""
import argparse
import json
import re
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
from asr_common import FIXTURES, ROOT
from make_asr_dataset import RATE, read, say


def select_voice(listing, locale):
    # Voice names may include spaces and regional qualifiers.
    pattern = rf"^(.+?)\s+{re.escape(locale.replace('-', '_'))}\s+#"
    voices = re.findall(pattern, listing, re.MULTILINE)
    if not voices and locale == "ar-SA":
        # macOS may list its general Arabic voice under the world region.
        # This changes only the synthetic speaker, never the recognizer locale.
        return select_voice(listing, "ar-001")
    if not voices:
        raise ValueError(f"No {locale} voice listed by say. Install a matching macOS voice or supply a separate manifest.")
    return min(voices, key=len), locale


def generate(language, listing, root=ROOT):
    fixture = FIXTURES[language]
    voice, voice_locale = select_voice(listing, fixture["locales"][0])
    dataset = f"asr_smoke_{language}_v1"
    directory = root / "BenchmarkData/Audio" / dataset
    directory.mkdir(parents=True, exist_ok=True)
    sentences, clips = [], []
    for i, sample in enumerate(fixture["samples"], 1):
        sentence = f"{language}-{i}"
        path = directory / f"sample-{i}.wav"
        say(sample["text"], voice, 185, path)
        if not any(read(path)):
            raise ValueError(f"No speech synthesized for {sentence}")
        words = sample.get("english_words", [])
        sentences.append(dict(id=sentence, text=sample["text"], target={"native": sample["target"]},
                              category="codeswitch" if words else "everyday", english_words=words))
        clips.append(dict(clip_id=sentence, sentence_id=sentence, condition="clean", rate="normal",
                          path=str(path.relative_to(root))))
    annotations = directory / "annotations.json"
    annotations.write_text(json.dumps(dict(language=language, sentences=sentences), ensure_ascii=False, indent=1))
    manifest = dict(dataset=dataset, language=language, annotations=str(annotations.relative_to(root)),
                    source_label=f"SYNTHETIC smoke check, macOS voice {voice} ({voice_locale}), provisional text, single speaker",
                    sample_rate=RATE, clips=clips)
    path = directory / "manifest.json"
    path.write_text(json.dumps(manifest, ensure_ascii=False, indent=1))
    return path


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("language", choices=FIXTURES)
    args = parser.parse_args()
    try:
        voices = subprocess.check_output(["say", "-v", "?"], text=True)
        print(generate(args.language, voices).relative_to(ROOT))
    except (ValueError, subprocess.CalledProcessError, OSError) as exc:
        parser.error(str(exc))
