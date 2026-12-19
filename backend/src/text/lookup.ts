import { pinyin } from "pinyin-pro";
import type { Language } from "../schemas.js";
import { skeleton } from "./skeleton.js";

// Search keys only. These approximate a learner's spelling for retrieval.
// Never display them as pronunciation, transcript text or translations.
const mandarin = new Intl.Segmenter("zh-Hans", { granularity: "word" });
function lookupWords(text: string, language: Language): { start: number; end: number }[] {
  if (language === "zh") {
    return Array.from(mandarin.segment(text))
      .filter(part => part.isWordLike)
      .map(({ segment, index }) => ({ start: index, end: index + segment.length }));
  }
  // Keep combining marks, split French elisions so "ecole" finds "l’école".
  return Array.from(text.matchAll(/[\p{L}\p{M}\p{N}\u200c\u200d]+/gu), match =>
    ({ start: match.index, end: match.index + match[0].length }));
}

/** Bound expression length and preserve the exact spelling, spacing and
 * punctuation of the source, even when the recogniser omits word spaces. */
export function* lookupSpans(text: string, language: Language, hint: string): Generator<string> {
  const words = lookupWords(text, language);
  const count = language === "zh" ? 5 : Math.min(5, Math.max(2, lookupWords(hint, language).length));
  for (let i = 0; i < words.length; i++) {
    const { start, end } = words[i];
    // ICU can segment 喝茶 as one word. Accept a hint for just 茶 too.
    if (language === "zh" && end - start > 1) {
      yield* text.slice(start, end).match(/\p{Script=Han}/gu) ?? [];
    }
    for (let j = i; j < words.length && j < i + count; j++) {
      if (words[j].end - start > 64) break;
      if (j > i && /[^\s'’‐-]/u.test(text.slice(words[j - 1].end, words[j].start))) break;
      yield text.slice(start, words[j].end);
    }
  }
}

const devanagari: Record<string, string> = {
  क: "k", ख: "kh", ग: "g", घ: "gh", ङ: "n", च: "ch", छ: "chh", ज: "j", झ: "jh", ञ: "n",
  ट: "t", ठ: "th", ड: "d", ढ: "dh", ण: "n", त: "t", थ: "th", द: "d", ध: "dh", न: "n",
  प: "p", फ: "ph", ब: "b", भ: "bh", म: "m", य: "y", र: "r", ल: "l", व: "v", श: "sh",
  ष: "sh", स: "s", ह: "h",
};
const vowels: Record<string, string> = {
  अ: "a", आ: "a", इ: "i", ई: "i", उ: "u", ऊ: "u", ऋ: "ri", ए: "e", ऐ: "ai", ओ: "o", औ: "au",
  "ा": "a", "ि": "i", "ी": "i", "ु": "u", "ू": "u", "ृ": "ri", "े": "e", "ै": "ai", "ो": "o", "ौ": "au",
  "ं": "n", "ँ": "n", "ः": "h", "्": "",
};

function hindi(text: string) {
  const chars = [...text.normalize("NFD").replace(/\u093C/gu, "")];
  return chars.map((c, i) => {
    const next = chars[i + 1];
    if (!devanagari[c]) return vowels[c] ?? c;
    // Do not insert an inherent vowel after terminal consonants, before a
    // vowel sign or at an explicit conjunct boundary.
    return devanagari[c] + (devanagari[next] || next === "ं" || next === "ँ" ? "a" : "");
  }).join("");
}

const arabic: Record<string, string> = {
  ا: "a", أ: "a", إ: "i", آ: "a", ب: "b", ت: "t", ث: "th", ج: "j", ح: "h", خ: "kh",
  د: "d", ذ: "dh", ر: "r", ز: "z", س: "s", ش: "sh", ص: "s", ض: "d", ط: "t", ظ: "z",
  ع: "", غ: "gh", ف: "f", ق: "q", ك: "k", ل: "l", م: "m", ن: "n", ه: "h", و: "w",
  ي: "y", ة: "a", ى: "a", ء: "", ؤ: "w", ئ: "y",
};

export function lookupKey(text: string, language: Language): string {
  if (language === "ta" || language === "ml") return skeleton(text).replaceAll(" ", "");
  let key = text.normalize("NFC").toLowerCase();
  if (language === "zh" && /\p{Script=Han}/u.test(key)) key = pinyin(key, { toneType: "none" });
  if (language === "hi") key = hindi(key);
  if (language === "ar") {
    // Compare the same noun with or without a visible definite article.
    key = key.replace(/(?:^|\s)(?:ا[\u064B-\u0652]*ل[\u064B-\u0652]*|al-)(?=\p{L})/gu, "")
      .replaceAll("ī", "y").replaceAll("ū", "w");
    key = [...key].map((c) => arabic[c] ?? c).join("");
  }
  if (language === "es") key = key.replaceAll("ñ", "ny");
  key = key.normalize("NFD").replaceAll("œ", "oe").replace(/[^a-z]/g, "");
  if (language === "ar") {
    // Most short vowels are absent in ordinary Arabic text. Preserve the
    // consonant sequence and refuse near matches to short keys downstream.
    const consonants = key.replace(/ai$|ee|ii/g, "y").replace(/oo|uu/g, "w").replace(/[aeiou]/g, "");
    // Shadda (gemination) is often absent in the Arabic spelling.
    return consonants.length < 2 ? key.replace(/([aeiou])\1+/g, "$1") : consonants.replace(/([a-z])\1+/g, "$1");
  }
  // A final 儿 can be represented with an attached -r in the reading.
  if (language === "zh") return key.replace(/([aeiou])er$/, "$1r");
  if (language === "hi") return key.replaceAll("w", "v").replace(/ay$/, "ai").replaceAll("ee", "i").replaceAll("oo", "u").replace(/([aiu])\1+/g, "$1");
  return key;
}
