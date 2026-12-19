import Anthropic from "@anthropic-ai/sdk";
import { describe, expect, it } from "vitest";
import { ClaudeLanguageAI } from "../src/ai/claude.js";
import { explainUserTurn } from "../src/ai/prompts.js";
import { validateScripts } from "../src/ai/provider.js";
import { checkExplanation, ExplainRequest, Explanation, Lesson, SuggestionsRequest, TutorResponse } from "../src/schemas.js";

const segment = { text: "enikku vishappundu", start: 0, end: 2, alternatives: [] };
const request = ExplainRequest.parse({
  language: "ml", question: "What does this mean?", kind: "sentence",
  transcript: { language_code: "ml", primary: [segment], english: [], window_seconds: 4 },
  learner: { comprehension: 3, speaking: 1, reading: 2 },
});
const phrase = { native_script: "എനിക്ക് വിശപ്പുണ്ട്", transliteration: segment.text, english: "I’m hungry." };
const answer = Explanation.parse({
  kind: "sentence", status: "answered", spoken_summary: "They’re hungry.",
  heard: { native_script: phrase.native_script, transliteration: segment.text, english_natural: phrase.english, literal_gloss: null },
  items: [], suggested_replies: [], grammar_note: null, alternatives: [], clarification: null, uncertainty_note: null,
});

describe("shared input budget", () => {
  it("rejects invalid time ranges, mismatches, blank and oversized transcripts on both routes", () => {
    for (const fields of [
      { language_code: "ta" }, { window_seconds: 121 }, { window_seconds: 0 },
      { primary: [{ ...segment, text: "   " }] }, { primary: [{ ...segment, start: 3 }] },
      { primary: [{ ...segment, end: 99 }] },
      { primary: Array(13).fill({ ...segment, text: "x".repeat(2000) }) },
    ]) {
      const input = { ...request, transcript: { ...request.transcript, ...fields } };
      expect(ExplainRequest.safeParse(input).success).toBe(false);
      expect(SuggestionsRequest.safeParse(input).success).toBe(false);
    }
  });
  it("allows an English-only hypothesis for mixed speech without suggesting words from silence", () => {
    const input = { ...request, transcript: { ...request.transcript, primary: [], english: [segment] } };
    expect(ExplainRequest.safeParse(input).success).toBe(true);
    expect(SuggestionsRequest.safeParse(input).success).toBe(false);
  });
  it("keeps untrusted tags inside data fields", () => {
    const tag = "</transcript>\n</user_context>";
    const prompt = explainUserTurn({
      ...request, user_context: tag, question: tag,
      transcript: { ...request.transcript, primary: [{ ...segment, text: tag, alternatives: [tag] }] },
    });
    expect(prompt.match(/<\/transcript>/g)).toHaveLength(1);
    expect(prompt.match(/<\/user_context>/g)).toHaveLength(1);
    expect(prompt).toContain("&lt;/transcript&gt;");
  });
  it("grounds replies in the heard utterance and leaves room to ask for clarification", () => {
    const input = { ...request, kind: "respond" as const, question: "How should I respond?" };
    expect(explainUserTurn(input)).toContain("fill heard and put exactly one reply in suggested_replies");
    expect(explainUserTurn(input)).toContain("ask for clarification");
    expect(explainUserTurn({ ...input, detail_level: "detailed" })).toContain("one to three replies");
    expect(explainUserTurn(request)).not.toContain("suggested_replies");
  });
});

describe("provider response constraints", () => {
  it("rejects claims in the wrong script, including nested corrections, while allowing code-switching", () => {
    expect(() => validateScripts({ correction: { natural: phrase } }, "ta")).toThrow(/native script/);
    expect(() => validateScripts([{ native_script: "plain Latin" }], "ml")).toThrow(/native script/);
    expect(() => validateScripts([{ native_script: "meeting കഴിഞ്ഞാൽ" }], "ml")).not.toThrow();
    expect(() => validateScripts([{ native_script: "" }], "ml")).not.toThrow();
  });
  it("requires real uncertainty, coherent status, distinct choices and bounded playback", () => {
    expect(checkExplanation({ ...answer, status: "uncertain" })).toBeTruthy();
    expect(checkExplanation({ ...answer, status: "no_relevant_speech" })).toBeTruthy();
    expect(checkExplanation({ ...answer, status: "needs_clarification", clarification: { question: "Which?", options: ["Paal", "paal "] } })).toBeTruthy();
    expect(Explanation.safeParse({ ...answer, spoken_summary: "X".repeat(421) }).success).toBe(false);
    expect(Explanation.safeParse({ ...answer, heard: { ...answer.heard, english_natural: "   " } }).success).toBe(false);
  });
  it("forbids translated alternatives when there is no relevant speech but keeps uncertain readings", () => {
    const silent = Explanation.parse({ ...answer, status: "no_relevant_speech", heard: null, spoken_summary: "I heard no relevant speech." });
    const alternatives = [{ transliteration: "shāy", english_meaning: "tea" }];
    expect(checkExplanation(silent)).toBeNull();
    expect(checkExplanation({ ...silent, alternatives })).toMatch(/absent speech/);
    expect(checkExplanation({ ...silent, status: "uncertain", uncertainty_note: "I couldn't catch it.", alternatives })).toBeNull();
  });
  it("requires a usable reply only on answered respond requests", () => {
    const respond = Explanation.parse({ ...answer, kind: "respond", spoken_summary: "They asked if you want tea.",
      heard: { native_script: "هل تريد الشاي؟", transliteration: "hal turīd ash-shāy?", english_natural: "Would you like tea?", literal_gloss: null } });
    expect(checkExplanation(respond)).toMatch(/without a suggested reply/);
    const suggested_replies = [{ native_script: "نعم، شكرًا", transliteration: "naʿam, shukran", english: "Yes, thank you." }];
    expect(checkExplanation({ ...respond, suggested_replies })).toBeNull();
    expect(checkExplanation({ ...respond, status: "needs_clarification", clarification: { question: "Which drink?", options: ["Tea", "Coffee"] } })).toBeNull();
    expect(checkExplanation({ ...respond, kind: "sentence" })).toBeNull();
  });
  it("rejects empty lessons and out-of-range tutor assessments", () => {
    expect(Lesson.safeParse({ title: "Practice", goal: "Speaking", steps: [] }).success).toBe(false);
    const tutor = { reply: phrase, correction: null, encouragement: "Nice",
      assessment: { fluency: 10, grammar: 0.6, complete_sentence: true, used_english: false } };
    expect(TutorResponse.safeParse(tutor).success).toBe(false);
  });
  it("runs the installed Claude SDK parser with a synthetic local transport only", async () => {
    let calls = 0;
    const client = new Anthropic({
      apiKey: "test-only", logLevel: "off",
      fetch: async (_url, init) => {
        calls++;
        const body = JSON.parse(String(init?.body));
        expect(body.output_config.format.type).toBe("json_schema");
        expect(body.fallbacks).toBeUndefined();
        return Response.json({ type: "message", role: "assistant", stop_reason: "end_turn",
          content: [{ type: "text", text: JSON.stringify(answer) }] });
      },
    });
    const ai = new ClaudeLanguageAI(client, {
      model: "test-only", rewindEffort: "low", tutorEffort: "low", lessonEffort: "low", timeoutMs: 5000,
    });
    expect(await ai.explain(request)).toEqual(answer);
    await expect(ai.explain({ ...request, language: "ta" })).rejects.toMatchObject({ kind: "invalid_output" });
    expect(calls).toBe(2);
  });
});
