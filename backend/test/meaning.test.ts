import { describe, expect, it } from "vitest";
import { checkMeaning } from "../src/rewind/meaningCheck.js";
import { checkExplanation, ExplainRequest, Explanation, type Language } from "../src/schemas.js";

function lookup(language: Language, text: string, target: string) {
  return ExplainRequest.parse({
    language, question: "What does that mean?", kind: "word", sounds_like: target,
    transcript: { language_code: language, primary: [{ text, start: 0, end: 3 }], english: [], window_seconds: 5 },
    learner: { comprehension: 4, speaking: 1, reading: 1 },
  });
}

function answer(transliteration: string, native_script: string, meaning: string) {
  return Explanation.parse({
    status: "answered", kind: "word", spoken_summary: meaning,
    items: [{ native_script, transliteration, english_meaning: meaning, contextual_meaning: meaning,
      pronunciation_hint: transliteration, part_of_speech: null, register: "informal",
      usage_note: null, cultural_note: null, regional_note: null, example: null, related: [] }],
    heard: null, suggested_replies: [], grammar_note: null, alternatives: [], clarification: null, uncertainty_note: null,
  });
}

describe("guard against contradictory high-frequency glosses", () => {
  it.each([
    ["ml", "enikku nalla vishappundu namukku kazhikkaam", "vishappundu", "വിഷപ്പണ്ട്", "it will be beneficial"],
    ["ta", "enakku romba pasikkuthu saapida polaamaa", "pasikkuthu", "பசிக்கிறது", "it pleases me"],
  ] as const)("withholds the observed %s pilot error from playback and saving", (language, text, target, native, meaning) => {
    const request = lookup(language, text, target);
    const result = checkMeaning(request, answer(target, native, meaning));
    expect(result.status).toBe("uncertain");
    expect(result.items).toEqual([]);
    expect(JSON.stringify(result)).not.toContain(meaning);
    expect(checkExplanation(Explanation.parse(result))).toBeNull();
  });

  it("allows a plausible gloss and leaves unrelated words in the same conversation alone", () => {
    const request = lookup("ml", "enikku nalla vishappundu namukku kazhikkaam", "vishappundu");
    const correct = answer("vishappundu", "വിശപ്പുണ്ട്", "feeling hungry");
    const other = answer("namukku", "നമുക്ക്", "for us");
    expect(checkMeaning(request, correct)).toBe(correct);
    expect(checkMeaning({ ...request, sounds_like: "namukku" }, other)).toBe(other);
  });
});
