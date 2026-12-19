import type { ExplainRequest, Explanation, Language } from "../schemas.js";

// Narrow abstention checks for the hunger vocabulary in the synthetic pilot.
// Avoid pinyin-only rules, where multiple unrelated words can share a reading.
// These aliases are not a general-purpose transliterator or a translation
// dictionary. A match can withhold an answer, never supply a replacement.
const hunger: Record<Language, RegExp> = {
  ta: /^(?:pasikk(?:uthu|udhu|ithu|irathu|iradhu)|பசிக்குது|பசிக்கிது|பசிக்கிறது)$/u,
  zh: /^(?:饿|餓|饿了|餓了)$/u,
  hi: /^(?:भूख|bh[uū]u?kh)$/u,
  es: /^hambre$/u,
  ar: /^(?:جوع|جائع|جائعة|jūʿ|jāʾiʿ)$/u,
  fr: /^faim$/u,
  ml: /^(?:vi(?:sh|s)appu(?:ndu|ntu)|വിശപ്പുണ്ട്)$/u,
};
const hungerGloss = /\b(?:hungry|hunger|appetite|starving|famished|peckish)\b|\bfeel(?:s|ing)? like eating\b/i;
const normalize = (word: string) => word.normalize("NFC").trim().toLowerCase().replace(/^[\p{P}]+|[\p{P}]+$/gu, "");

export function checkMeaning(request: ExplainRequest, output: Explanation): Explanation {
  if (output.status !== "answered" && output.status !== "uncertain") return output;
  const matches = (word: string) => {
    // Prefer abstention only for the exact vocabulary item, never infer it
    // from an unrelated longer word or a phonetically similar expression.
    const key = normalize(word);
    return hunger[request.language].test(request.language === "ar" ? key.replace(/[\u064B-\u0652]/gu, "") : key);
  };
  const target = request.clarification?.chosen_option ?? request.sounds_like;
  const focused = !!target && matches(target) &&
    request.transcript.primary.some((s) => s.text.split(/\s+/).some(matches));
  const items = output.items.filter((item) => matches(item.transliteration) || matches(item.native_script));
  const conflict = items.some((item) => !hungerGloss.test(item.english_meaning));
  // If the provider respelled the requested word beyond recognition, use
  // the focused lookup only. Avoid judging unrelated words in a sentence.
  const unfounded = focused && items.length === 0 &&
    !hungerGloss.test(output.items[0]?.english_meaning ?? output.heard?.english_natural ?? output.spoken_summary);
  if (!conflict && !unfounded) return output;
  return {
    status: "uncertain", kind: request.kind,
    spoken_summary: "I’m unsure about that meaning. Could you check the word with the speaker?",
    uncertainty_note: "The suggested translation conflicts with a known meaning of this word.",
    items: [], heard: null, suggested_replies: [], grammar_note: null, alternatives: [], clarification: null,
  };
}
