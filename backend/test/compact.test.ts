import { describe, expect, it } from "vitest";
import { fixture } from "../bench/rewind-speed-cases.js";
import { compactSchema } from "../src/ai/compact.js";
import { OllamaLanguageAI, type OllamaOptions } from "../src/ai/ollama.js";
import { explainWithRetrieval, retrieve } from "../src/rewind/pipeline.js";
import { checkExplanation, Explanation, type ExplainInput, Language, LANGUAGE_NAMES } from "../src/schemas.js";

// Synthetic provider responses. No server, network, microphone or real speech.
const model = (data: unknown) => Response.json({ message: { content: JSON.stringify(data) } });
const compact = (answer: unknown) => model({ answer });
const uncertain: Explanation = {
  status: "uncertain", kind: "sentence", spoken_summary: "Could you ask them to repeat it?",
  uncertainty_note: "Two readings fit.", heard: null, items: [], suggested_replies: [],
  grammar_note: null, clarification: null, alternatives: [],
};

function scripted(responses: (Response | Error)[], options: Partial<OllamaOptions> = {}) {
  const calls: { format: { required: string[] }; messages: { content: string }[]; signal: AbortSignal }[] = [];
  const ai = new OllamaLanguageAI({
    baseUrl: "http://test.invalid", model: "synthetic", timeoutMs: 5_000, keepAlive: "1m", ...options,
  }, async (_url, init) => {
    const next = responses[calls.length];
    calls.push({ ...JSON.parse(String(init?.body)), signal: init?.signal });
    if (!next) throw Error("Unexpected extra call");
    if (next instanceof Error) throw next;
    return next;
  });
  return { ai, calls };
}

const readings: Record<Language, [key: string, tea: string, yes: string, yesReading: string]> = {
  ta: ["Saavi enge?", "Tee venumaa?", "ஆமாம், வேணும்.", "Aamaam, venum."],
  ml: ["Thaakkol evide?", "Chaaya veno?", "വേണം, നന്ദി.", "Venam, nandi."],
  zh: ["Yàoshi zài nǎlǐ?", "Nǐ xiǎng hē chá ma?", "好，谢谢。", "Hǎo, xièxie."],
  hi: ["Chaabi kahaan hai?", "Kyaa aap chaay lenge?", "हाँ, धन्यवाद।", "Haan, dhanyavaad."],
  ar: ["Ayna al-miftāḥ?", "Hal turīd ash-shāy?", "نعم، شكرًا.", "Naʿam, shukran."],
  es: ["¿Dónde está la llave?", "¿Quieres té?", "Sí, gracias.", "Sí, gracias."],
  fr: ["Où est la clé ?", "Tu veux du thé ?", "Oui, merci.", "Oui, merci."],
};

describe.each(Language.options)("compact Rewind in %s", language => {
  const [keyReading, teaReading, yes, yesReading] = readings[language];
  const latin = language === "fr" || language === "es";
  const tea = fixture(language, "tea").request;
  const source = tea.transcript.primary[0].text;
  const phrase = { sentenceNative: source, translation: "Would you like tea?", ...(!latin && { reading: teaReading }) };

  it("passes phonetic evidence and expands the complete vocabulary item, cue and example", async () => {
    const c = fixture(language, "word");
    const question = c.request.transcript.primary[0].text;
    const reading = latin ? c.target : c.request.sounds_like;
    const answer = {
      sentenceNative: question, translation: "Where is the key?", word: c.target, meaning: "key",
      context: "The key someone is looking for.", pronunciation_hint: "Listen for the first vowel.", register: "neutral",
      example: question, exampleEnglish: "Where is the key?",
      ...(!latin && { reading: keyReading, pronunciation: reading, exampleReading: keyReading }),
    };
    const { ai, calls } = scripted([compact(answer)]);
    const { path, explanation } = await explainWithRetrieval(ai, c.request, retrieve(c.request));
    expect(calls).toHaveLength(1);
    expect(calls[0].format.required).toEqual(["answer"]);
    expect(calls[0].messages[1].content).toContain(c.target!);
    expect(path).toBe("model_with_phonetic_hint");
    expect(checkExplanation(Explanation.parse(explanation))).toBeNull();
    expect(explanation.heard).toMatchObject({ native_script: question, transliteration: keyReading });
    expect(explanation.items).toHaveLength(1);
    expect(explanation.items[0]).toMatchObject({
      native_script: c.target, transliteration: reading, english_meaning: "key",
      contextual_meaning: answer.context, pronunciation_hint: answer.pronunciation_hint, register: "neutral",
      example: { native_script: question, transliteration: keyReading, english: answer.exampleEnglish },
    });
    expect(explanation.spoken_summary).toContain("key");
    expect(calls[0].messages[0].content).toContain("pronouncing the actual word");
    expect(calls[0].messages[1].content).toContain("pronunciation_hint");
  });

  it("preserves a single speakable reply, spelling, reading and gloss", async () => {
    const { ai, calls } = scripted([compact({
      ...phrase, reply: yes, english: "Yes, thank you.", ...(!latin && { replyReading: yesReading }),
    })]);
    const result = await ai.explain(tea);
    expect(calls).toHaveLength(1);
    expect(calls[0].format.required).toEqual(["answer"]);
    expect(Explanation.parse(result)).toMatchObject({
      kind: "respond", status: "answered",
      heard: { native_script: source, transliteration: teaReading, english_natural: phrase.translation },
      suggested_replies: [{ native_script: yes, transliteration: yesReading, english: "Yes, thank you." }],
    });
    expect(compactSchema({ ...tea, question: "How would I respond in " + LANGUAGE_NAMES[language] + "?" })).toBeDefined();
  });

  it("expands a sentence and a gist without fabricating vocabulary", async () => {
    const summary = "They offered tea.";
    const { ai, calls } = scripted([compact(phrase), compact({ ...phrase, summary })]);
    for (const [kind, question] of [["sentence", "What did that sentence mean?"], ["gist", "Can you explain what was just said?"]] as const) {
      const result = await ai.explain({ ...tea, kind, question });
      expect(checkExplanation(Explanation.parse(result))).toBeNull();
      expect(result).toMatchObject({ status: "answered", kind, items: [], suggested_replies: [],
        heard: { native_script: source, transliteration: teaReading, english_natural: phrase.translation } });
      expect(result.spoken_summary).toContain(kind === "gist" ? summary : phrase.translation);
    }
    expect(calls.map(c => c.format.required)).toEqual([["answer"], ["answer"]]);
  });

  it("clarifies ambiguous lookups before inference and withholds translations for absent speech", async () => {
    const { ai, calls } = scripted([compact("absent")]);
    const ambiguous = fixture(language, "ambiguous");
    const result = await explainWithRetrieval(ai, ambiguous.request, retrieve(ambiguous.request));
    expect(result.explanation.clarification?.options).toEqual(expect.arrayContaining(ambiguous.options!));
    expect(calls).toHaveLength(0);
    const absent = await ai.explain(fixture(language, "absent").request);
    expect(checkExplanation(Explanation.parse(absent))).toBeNull();
    expect(absent).toMatchObject({ status: "no_relevant_speech", heard: null, items: [],
      alternatives: [], suggested_replies: [], grammar_note: null, clarification: null });
    expect(calls).toHaveLength(1);
  });

  it("preserves negation, affirmative alternatives, English and earlier turns in a mixed window", async () => {
    const request = fixture(language, "mixed").request;
    // Withhold a confident interpretation when the recognizer alternatives conflict.
    const responses = compactSchema(request) ? [compact("review"), model(uncertain)] : [model(uncertain)];
    const { ai, calls } = scripted(responses);
    expect(await ai.explain(request)).toEqual(uncertain);
    for (const call of calls) {
      const prompt = call.messages[1].content;
      for (const segment of [...request.transcript.primary, ...request.transcript.english]) {
        expect(prompt).toContain(segment.text);
        for (const text of segment.alternatives) expect(prompt).toContain(text);
      }
      expect(prompt).toContain("0.96");
      expect(prompt).toContain("0.18");
      expect(prompt).toContain("115.0-119.0s");
    }
  });
});

describe("compact routing and fallback", () => {
  const request = fixture("zh", "sentence").request;
  const sentence = { sentenceNative: "火车六点出发。", translation: "The train leaves at six.", reading: "Huǒchē liù diǎn chūfā." };

  it("reserves detailed, unrelated, imprecise and user-specific questions for the full path", async () => {
    const transcript = request.transcript;
    const full: ExplainInput[] = [
      { ...request, detail_level: "detailed" },
      { ...request, user_context: "We are travelling." },
      { ...request, clarification: { question: "Which?", chosen_option: "The train" } },
      { ...request, transcript: { ...transcript, primary: [], english: transcript.primary } },
      { ...request, transcript: { ...transcript, primary: [{ ...transcript.primary[0], confidence: 0.59 }] } },
      { ...request, kind: "grammar" }, { ...request, kind: "expression" }, { ...request, kind: "auto" },
      { ...request, question: "Compare their tones and explain the difference." },
      { ...request, sounds_like: "huo" }, fixture("zh", "word").request,
    ];
    const { ai, calls } = scripted(full.map(() => model(uncertain)));
    for (const input of full) expect(await ai.explain(input)).toEqual(uncertain);
    expect(calls).toHaveLength(full.length);
    expect(calls.every(c => c.format.required.includes("spoken_summary"))).toBe(true);
    expect(calls[1].messages[1].content).toContain("We are travelling.");
    expect(calls[2].messages[1].content).toContain("The train");
  });

  it("keeps the rollback mode available for a normally eligible request", async () => {
    const { ai, calls } = scripted([model(uncertain)], { rewindMode: "full" });
    expect(await ai.explain(request)).toEqual(uncertain);
    expect(calls[0].format.required).toContain("spoken_summary");
  });

  it.each([
    ["review", () => compact("review")],
    ["absent on a native utterance", () => compact("absent")],
    ["missing required fields", () => compact({ sentenceNative: sentence.sentenceNative })],
    ["broken response envelope", () => new Response("{")],
    ["invalid JSON", () => Response.json({ message: { content: "{" } })],
    ["token cap", () => Response.json({ done_reason: "length" })],
    ["changed departure time", () => compact({ ...sentence, sentenceNative: "火车七点出发。" })],
    ["missing subject", () => compact({ ...sentence, sentenceNative: "六点出发。" })],
    ["invalid source", () => compact({ ...sentence, sentenceNative: "Привет" })],
    ["invalid reading", () => compact({ ...sentence, reading: "你好" })],
    ["oversize summary", () => compact({ ...sentence, translation: "x".repeat(500) })],
  ] as const)("uses one validated fallback under the same deadline on %s", async (_reason, first) => {
    const { ai, calls } = scripted([first(), model(uncertain)]);
    expect(await ai.explain(request)).toEqual(uncertain);
    expect(calls).toHaveLength(2);
    expect(calls[0].format.required).toEqual(["answer"]);
    expect(calls[1].format.required).toContain("spoken_summary");
    expect(calls[0].signal).toBeInstanceOf(AbortSignal);
    expect(calls[1].signal).toBe(calls[0].signal);
    expect(calls[1].messages[1].content).toContain(sentence.sentenceNative);
  });

  it("keeps the negative from the final turn even with a conflicting alternative", async () => {
    const input = fixture("es", "mixed").request;
    const wrong = { sentenceNative: "Ellos compraron el boleto.", translation: "They bought the ticket." };
    const { ai, calls } = scripted([compact(wrong), model(uncertain)]);
    expect(await ai.explain(input)).toEqual(uncertain);
    expect(calls).toHaveLength(2);
  });

  it("withholds an invented native quote when English speech is repeated as its translation", async () => {
    const input = fixture("zh", "absent").request;
    const { ai, calls } = scripted([compact({ sentenceNative: "我们锁了门才离开。",
      translation: input.transcript.primary[0].text, reading: "Wǒmen suǒ le mén cái líkāi." })]);
    expect(await ai.explain(input)).toMatchObject({ status: "no_relevant_speech", heard: null, items: [] });
    expect(calls).toHaveLength(1);
  });

  it("does not present an echoed English transcript as a French quote", async () => {
    const input = fixture("fr", "absent").request;
    const original = input.transcript.primary[0].text;
    const { ai, calls } = scripted([compact({ sentenceNative: original,
      translation: "Nous avons fermé la porte avant de partir. (" + original + ")" })]);
    expect(await ai.explain(input)).toMatchObject({ status: "no_relevant_speech", heard: null });
    expect(calls).toHaveLength(1);
  });

  it("reviews a suspicious English echo rather than discarding earlier Latin-script turns", async () => {
    const input = fixture("fr", "absent").request;
    const original = input.transcript.primary[0].text;
    input.transcript.primary.unshift({ text: "Tu veux du thé ?", start: 0, end: 1, alternatives: [] });
    const { ai, calls } = scripted([compact({ sentenceNative: original, translation: original }), model(uncertain)]);
    expect(await ai.explain(input)).toEqual(uncertain);
    expect(calls).toHaveLength(2);
  });

  it("matches the final sentence instead of persisting the whole segment", async () => {
    const input = structuredClone(request);
    input.transcript.primary[0].text = "我们到车站了。火车六点出发。";
    const { ai, calls } = scripted([compact(sentence)]);
    expect((await ai.explain(input)).heard?.native_script).toBe(sentence.sentenceNative);
    expect(calls).toHaveLength(1);
  });

  it("asks for the recognized version when a romanized alternative changes a failed quote", async () => {
    const input = fixture("ta", "mixed").request;
    const { ai, calls } = scripted([compact({ sentenceNative: "அவங்க டிக்கெட் வாங்கலா",
      translation: "They should buy a ticket.", reading: "avanga ticket vaangala" })]);
    const result = await ai.explain(input);
    expect(checkExplanation(result)).toBeNull();
    expect(result.status).toBe("needs_clarification");
    const last = input.transcript.primary.at(-1)!;
    expect(result.clarification?.options).toEqual([last.text, ...last.alternatives]);
    expect(result.heard).toBeNull();
    expect(result.items).toEqual([]);
    expect(result.spoken_summary).not.toContain("ticket");
    expect(calls).toHaveLength(1);
  });

  it("withholds an affirmative guess that echoes Latin text instead of the native script", async () => {
    const input = fixture("ta", "mixed").request;
    const text = input.transcript.primary.at(-1)!.text;
    const { ai, calls } = scripted([compact({ sentenceNative: text, translation: "They bought a ticket.", reading: text })]);
    const result = await ai.explain(input);
    expect(result.status).toBe("needs_clarification");
    expect(result.heard).toBeNull();
    expect(result.items).toEqual([]);
    expect(calls).toHaveLength(1);
  });

  it("does not use an oversized alternative as a clarification", async () => {
    const input = fixture("ta", "mixed").request;
    input.transcript.primary.at(-1)!.alternatives = ["x".repeat(101)];
    const { ai, calls } = scripted([compact({ sentenceNative: "அவங்க", translation: "They", reading: "avanga" }), model(uncertain)]);
    expect(await ai.explain(input)).toEqual(uncertain);
    expect(calls).toHaveLength(2);
  });

  it("checks a romanized source against the model reading", async () => {
    const input = fixture("hi", "mixed").request;
    const result = { sentenceNative: "उन्होंने टिकट नहीं खरीदा।", translation: "They did not buy the ticket.",
      reading: "Unhone ticket nahin kharida." };
    input.transcript.primary.at(-1)!.alternatives = [];
    const { ai, calls } = scripted([compact(result), compact({ ...result, reading: "Unhone ticket kharida." }), model(uncertain)]);
    expect((await ai.explain(input)).heard?.native_script).toBe(result.sentenceNative);
    expect(await ai.explain(input)).toEqual(uncertain);
    expect(calls).toHaveLength(3);
  });

  it("rejects a plausible earlier word for the unhinted last-word shortcut", async () => {
    const { request } = fixture("es", "dinner");
    const input = { ...request, sounds_like: undefined, question: "What did that last word mean?" };
    const phrase = { sentenceNative: request.transcript.primary[0].text, translation: "What do you want to drink?",
      word: "quieres", meaning: "you want", context: "What you want to drink", pronunciation_hint: "Stress the first syllable.",
      register: "informal", example: "¿Quieres té?", exampleEnglish: "Do you want tea?" };
    const { ai, calls } = scripted([compact(phrase), model(uncertain), compact({ ...phrase, word: "tomar",
      meaning: "to drink", pronunciation_hint: "Stress the last syllable.", example: "¿Quieres tomar té?" })]);
    expect(await ai.explain(input)).toEqual(uncertain);
    expect((await ai.explain(input)).items[0].native_script).toBe("tomar");
    expect(calls).toHaveLength(3);
  });

  it("does not strip numbers from romanized speech during comparison", async () => {
    const input = fixture("hi", "sentence").request;
    input.transcript.primary[0].text = "Train 6 baje chalegi.";
    const shifted = { sentenceNative: "ट्रेन ७ बजे चलेगी।", translation: "The train leaves at seven.",
      reading: "Train 7 baje chalegi." };
    const { ai } = scripted([compact(shifted), model(uncertain)]);
    expect(await ai.explain(input)).toEqual(uncertain);
  });

  it("never accepts an answer for a different word that happens to be in the same sentence", async () => {
    const input = fixture("es", "word").request;
    const wrong = { sentenceNative: input.transcript.primary[0].text, translation: "Where is the key?",
      word: "dónde", meaning: "where", context: "Asks for a location.", pronunciation_hint: "Stress the first syllable.",
      register: "neutral", example: "¿Dónde estás?", exampleEnglish: "Where are you?" };
    const { ai, calls } = scripted([compact(wrong), model({ ...uncertain, kind: "word" })]);
    const { explanation } = await explainWithRetrieval(ai, input, retrieve(input));
    expect(explanation.status).toBe("uncertain");
    expect(calls).toHaveLength(2);
    expect(calls[1].messages[1].content).toContain("llave");
  });

  it.each([
    ["terminated body", new TypeError("terminated"), "unavailable"],
    ["timed out body", new DOMException("late", "TimeoutError"), "timeout"],
  ] as const)("treats a %s as transport failure without an extra generation", async (_reason, error, kind) => {
    const stream = new ReadableStream({ start(controller) { controller.error(error); } });
    const { ai, calls } = scripted([new Response(stream), model(uncertain)]);
    await expect(ai.explain(request)).rejects.toMatchObject({ kind });
    expect(calls).toHaveLength(1);
  });

  it("rejects a malformed full fallback without a third call", async () => {
    const { ai, calls } = scripted([compact("review"), model({ ...uncertain, status: "answered" })]);
    await expect(ai.explain(request)).rejects.toMatchObject({ kind: "invalid_output" });
    expect(calls).toHaveLength(2);
  });

  it.each([
    ["timeout", new DOMException("late", "TimeoutError"), "timeout"],
    ["abort", new DOMException("cancelled", "AbortError"), "timeout"],
    ["network", new TypeError("offline"), "unavailable"],
    ["overload", new Response(null, { status: 503 }), "unavailable"],
    ["missing model", new Response(null, { status: 404 }), "unavailable"],
  ] as const)("does not start another generation after %s", async (_reason, failure, kind) => {
    const { ai, calls } = scripted([failure]);
    await expect(ai.explain(request)).rejects.toMatchObject({ kind });
    expect(calls).toHaveLength(1);
  });
});
