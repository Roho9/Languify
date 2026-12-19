import { describe, expect, it } from "vitest";
import { buildApp } from "../src/app.js";
import { OllamaLanguageAI } from "../src/ai/ollama.js";
import { validateScripts } from "../src/ai/provider.js";
import { AppleIdentityVerifier, TokenService } from "../src/auth/tokens.js";
import { DEFAULT_CATALOG } from "../src/quota/plans.js";
import { InMemoryUsageStore } from "../src/quota/store.js";
import { retrieve } from "../src/rewind/pipeline.js";
import { checkMeaning } from "../src/rewind/meaningCheck.js";
import { ExplainRequest, Explanation, LANGUAGE_NAMES, Language } from "../src/schemas.js";

// All inputs are invented. The synthetic transport below exercises the
// provider boundary without sending anything to a remote model or Apple.
const tea: Record<Language, [string, string, string]> = {
  ta: ["தேநீர்", "thaeneer", "Tamil script"],
  ml: ["ചായ", "chaaya", "Malayalam script"],
  zh: ["茶", "chá", "Hanyu Pinyin"],
  hi: ["चाय", "chaay", "Devanagari"],
  es: ["té", "té", "Spanish spelling"],
  ar: ["شاي", "shāy", "Arabic script"],
  fr: ["thé", "thé", "French spelling"],
};
const learner = { comprehension: 4, speaking: 2, reading: 1 };
function request(language: Language, text: string, sounds_like?: string) {
  return ExplainRequest.parse({
    language, question: "What did they mean?", kind: "word", sounds_like, learner,
    transcript: { language_code: language, primary: [{ text, start: 0, end: 1 }], english: [], window_seconds: 30 },
  });
}

function answer(native_script: string, transliteration: string) {
  const phrase = { native_script, transliteration, english: "tea" };
  return Explanation.parse({
    kind: "word", status: "answered", spoken_summary: "They mentioned tea.", heard: null,
    items: [{ native_script, transliteration, english_meaning: "tea", contextual_meaning: "a drink",
      pronunciation_hint: "Listen closely.", register: "neutral", part_of_speech: "noun",
      usage_note: null, cultural_note: null, regional_note: null, related: [], example: phrase }],
    suggested_replies: [phrase], grammar_note: null, clarification: null, alternatives: [], uncertainty_note: null,
  });
}

describe.each(Language.options)("end-to-end wire contract %s", (language) => {
  const [native, reading, convention] = tea[language];
  const phrase = { native_script: native, transliteration: reading, english: "tea" };
  const input = request(language, native);
  const output = answer(native, reading);

  it("routes all four features through the selected language convention and rejects a nested script mismatch", async () => {
    const prompts: string[] = [];
    let response: unknown;
    const ai = new OllamaLanguageAI({ baseUrl: "http://test.invalid", model: "synthetic", keepAlive: "0s", timeoutMs: 2000 },
      async (_url, init) => {
        prompts.push(JSON.parse(String(init?.body)).messages[1].content);
        return Response.json({ message: { content: JSON.stringify(response) } });
      });
    const store = new InMemoryUsageStore();
    const tokens = new TokenService("local-test-secret-only-no-network-requests", store);
    const app = await buildApp({
      ai, store, tokens, catalog: DEFAULT_CATALOG, logLevel: "silent",
      apple: new AppleIdentityVerifier("test", async () => { throw Error("unexpected request"); }),
      transactions: { resolve: async () => { throw Error("unexpected purchase"); } },
    });
    const subject = "install:multilingual-test";
    const headers = { authorization: "Bearer " + (await tokens.issue(subject)).token };
    const post = (url: string, payload: object) => app.inject({ method: "POST", url, payload, headers });
    try {
      response = output;
      const result = await post("/v1/rewind/explain", input);
      expect(result.statusCode).toBe(200);
      expect(result.json()).toEqual(output);
      const bad = { ...input, transcript: { ...input.transcript, language_code: language === "ta" ? "hi" : "ta" } };
      expect((await post("/v1/rewind/explain", bad)).statusCode).toBe(400);
      expect((await post("/v1/suggestions", bad)).statusCode).toBe(400);
      await store.setEntitlement(subject, { tier: "premium", expiresAt: new Date(Date.now() + 60_000) });
      response = { reply: phrase, correction: { natural: phrase, explanation: "Try this." },
        encouragement: "Well done.", assessment: { fluency: 0.5, grammar: 0.5, complete_sentence: false, used_english: true } };
      const tutor = await post("/v1/tutor/turn", { language, learner, scenario: "Tea at home", history: [], learner_utterance: "tea" });
      expect(tutor.statusCode).toBe(200);
      expect(tutor.json().correction.natural).toEqual(phrase);
      response = { items: output.items };
      expect((await post("/v1/suggestions", input)).json()).toEqual(response);
      const lessonInput = { language, learner, words: [], focus: "speaking" };
      const step = { kind: "listen_and_repeat", prompt: "Repeat it.", model: phrase, tip: null };
      response = { title: "Tea", goal: "Order a drink", steps: [step] };
      expect((await post("/v1/lessons", lessonInput)).json()).toEqual(response);
      response = { title: "Tea", goal: "Order a drink", steps: [
        { ...step, model: { ...phrase, native_script: language === "ta" ? "चाय" : "தேநீர்" } },
      ] };
      expect((await post("/v1/lessons", lessonInput)).statusCode).toBe(502);
      expect(prompts).toHaveLength(5);
      for (const prompt of prompts) {
        expect(prompt).toContain("Language: " + LANGUAGE_NAMES[language]);
        expect(prompt).toContain(convention);
      }
    } finally {
      await app.close();
    }
  });

  it("accepts its own script mixed with English but rejects other letters and numeric-only claims", () => {
    expect(validateScripts({ native_script: native + " meeting" }, language)).toBeTruthy();
    for (const text of ["123 १२३ ١٢٣", native + " Ж", "..."]) {
      expect(() => validateScripts({ items: [{ example: { native_script: text } }] }, language)).toThrow(/native script/);
    }
    expect(() => validateScripts({ transliteration: "茶" }, language)).toThrow(/transliteration/);
  });
});

describe("multilingual lookup and abstention", () => {
  it.each([
    ["zh", "饿", "è", "饿"], ["zh", "我没听懂", "wǒ méi tīngdǒng", "我没听懂"],
    ["zh", "哪儿", "nǎr", "哪儿"], ["ar", "أمي", "ummī", "أمي"],
    ["hi", "एक बार फिर", "ek baar phir", "एक बार फिर"], ["hi", "समझ नहीं आया", "samajh nahin aaya", "समझ नहीं आया"],
    ["hi", "समझ में आई", "samajh mein aayi", "समझ में आई"],
    ["fr", "encore une fois", "encore une fois", "encore une fois"],
    ["fr", "je n’ai pas compris", "je n'ai pas compris", "je n’ai pas compris"],
    ["zh", "回家吃饭吧", "chi1 fan4", "吃饭"], ["zh", "你想喝茶吗？", "chá", "茶"],
    ["hi", "मुझे पानी चाहिए", "paani", "पानी"], ["hi", "चाय चाहिए", "chai", "चाय"],
    ["ar", "هل تريد الشاي؟", "shay", "الشاي"], ["ar", "مَرْحَبًا بك", "marhaba", "مَرْحَبًا"],
    ["es", "¿Vienes mañana?", "manana", "mañana"], ["fr", "voici l’école", "ecole", "école"],
  ] as const)("matches %s without altering original text: %s", (language, text, hint, surface) => {
    expect(retrieve(request(language, text, hint))).toMatchObject({ kind: "single", candidate: { surface } });
  });

  it("retains ambiguity across Mandarin homophones instead of selecting the first match", () => {
    expect(retrieve(request("zh", "妈妈，马", "ma"))).toMatchObject({ kind: "ambiguous" });
  });

  it.each([["es", "mañana"], ["fr", "l’école"]] as const)("preserves original spelling on %s responses", (language, native) => {
    expect(validateScripts({ native_script: native, transliteration: "changed" }, language).transliteration).toBe(native);
    expect(validateScripts({ native_script: "", transliteration: native }, language).native_script).toBe(native);
  });

  it.each([
    ["zh", "饿", "è"], ["hi", "भूख", "bhookh"], ["ar", "جَائِع", "jāʾiʿ"], ["es", "hambre", "hambre"], ["fr", "faim", "faim"],
  ] as const)("withholds an explicit contradictory gloss in %s", (language, native, reading) => {
    const guarded = checkMeaning(request(language, native), answer(native, reading));
    expect(guarded.status).toBe("uncertain");
    expect(guarded.items).toEqual([]);
    expect(guarded.suggested_replies).toEqual([]);
  });
});

describe("script and context safeguards", () => {
  it("accepts modifier letters in an Arabic reading and rejects an Arabic-only placeholder", () => {
    expect(validateScripts({ native_script: "عائلة", transliteration: "ʿāʾila" }, "ar")).toBeTruthy();
    expect(() => validateScripts({ native_script: "ـ" }, "ar")).toThrow(/native script/);
  });

  it.each([["hi", "आओ।बैठो।"], ["ar", "أين؟هنا."], ["zh", "请坐。喝茶吗？"]] as const)(
    "does not isolate an ambiguous multi-sentence %s segment", (language, text) => {
      const input = request(language, text);
      input.transcript.primary.push({ ...input.transcript.primary[0], start: 2, end: 3 });
      expect(retrieve({ ...input, kind: "sentence", question: "What did the previous sentence mean?" })).toBeNull();
    });
});
