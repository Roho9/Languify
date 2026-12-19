import { pinyin } from "pinyin-pro";
import type { Language } from "../schemas.js";
import { skeleton } from "./skeleton.js";

// Search keys only. These approximate a learner's spelling for retrieval.
// Never display them as pronunciation, transcript text or translations.
const mandarin = new Intl.Segmenter("zh-Hans", { granularity: "word" });
export function lookupWords(text: string, language: Language): string[] {
  if (language === "zh") {
    return Array.from(mandarin.segment(text), (part) => part.isWordLike ? part.segment : "").filter(Boolean);
  }
  // Keep combining marks on their base character, split French elisions at
  // the apostrophe so a hint like "ecole" can find "l’école".
  return text.match(/[\p{L}\p{M}\p{N}\u200c\u200d]+/gu) ?? [];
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
    return consonants.length < 2 ? key.replace(/([aeiou])\1+/g, "$1") : consonants;
  }
  if (language === "hi") return key.replaceAll("w", "v").replace(/ay$/, "ai").replaceAll("ee", "i").replaceAll("oo", "u").replace(/([aiu])\1+/g, "$1");
  return key;
}
