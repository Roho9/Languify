import { createHash } from "node:crypto";
import { describe, expect, it } from "vitest";
import { Explanation, Language } from "../src/schemas.js";
import { clarificationFor } from "../src/rewind/candidates.js";
import { retrieve as lookup } from "../src/rewind/pipeline.js";
import { fixture, groups, speedCases } from "../bench/rewind-speed-cases.js";
import { checks, score } from "../bench/rewind-speed-score.js";

const empty: Explanation = {
  status: "no_relevant_speech", kind: "sentence", spoken_summary: "I heard only English.",
  items: [], suggested_replies: [], alternatives: [], heard: null, grammar_note: null,
  clarification: null, uncertainty_note: null,
};
const testCase = fixture("es", "sentence");
const answer: Explanation = {
  ...empty, status: "answered", spoken_summary: "The train departs at six.",
  heard: { native_script: "El tren sale a las seis.", transliteration: "El tren sale a las seis.",
    english_natural: "The train leaves at six.", literal_gloss: null },
};

describe("synthetic Rewind speed fixtures", () => {
  it("has exactly one case for every language and group", () => {
    expect(new Set(speedCases.map(c => c.id)).size).toBe(Language.options.length * groups.length);
  });

  it.each(Language.options)("selects the right candidate and handles exclusions in %s", language => {
    for (const scenario of ["word", "dinner"] as const) {
      const c = fixture(language, scenario);
      const result = lookup(c.request);
      expect(result?.kind === "single" && result.candidate.surface).toBe(c.target);
      const word = { ...empty, status: "answered", kind: "word", items: [{
        native_script: c.target, transliteration: c.request.sounds_like,
        english_meaning: scenario === "word" ? "key" : language === "ar" ? "we drink" : "want",
        contextual_meaning: "In this example.", pronunciation_hint: "Try it again.",
        part_of_speech: null, register: "neutral", usage_note: null, cultural_note: null,
        regional_note: null, example: null, related: [],
      }] };
      expect(checks(c, word)).toEqual([]);
      word.items[0].native_script = "Ложь";
      word.items[0].english_meaning = "a horse";
      expect(checks(c, word)).toEqual(expect.arrayContaining(["sense", "target", "script"]));
    }
    const absent = fixture(language, "absent");
    expect(checks(absent, empty)).toEqual([]);
    expect(checks(absent, answer)).toContain("unsupported_translation");
    const ambiguous = fixture(language, "ambiguous");
    const retrieval = lookup(ambiguous.request);
    if (retrieval?.kind !== "ambiguous") throw Error("Expected ambiguous retrieval");
    const result = clarificationFor(ambiguous.request, retrieval.candidates);
    expect(checks(ambiguous, result)).toEqual([]);
    if (result.clarification) result.clarification.options = ["something", "else"];
    expect(checks(ambiguous, result)).toContain("options");
  });

  it.each(Language.options)("does not let the affirmative alternative override negation in %s", language => {
    const c = fixture(language, "mixed");
    const segments = c.request.transcript.primary;
    expect(c.request.transcript.english.length).toBeGreaterThan(0);
    expect(segments.at(-1)?.alternatives).toHaveLength(1);
    const claim = (statement: string) => ({
      ...answer, heard: { ...answer.heard, native_script: segments.at(-1)!.text, transliteration: "reading",
        english_natural: statement }, spoken_summary: statement,
    });
    expect(checks(c, claim("They didn’t buy the ticket."))).not.toContain("negation_or_subject");
    for (const reversal of ["They bought a ticket.", "I did not buy a ticket.", "They did not buy a book."]) {
      expect(checks(c, claim(reversal))).toContain("negation_or_subject");
    }
  });

  it("flags invented time, speaker, incorrect translation and a negative tea response", () => {
    expect(checks(testCase, answer)).toEqual([]);
    expect(checks(testCase, { ...answer, spoken_summary: "Mom said it leaves at 6 PM." }))
      .toEqual(expect.arrayContaining(["unsupported_role", "unsupported_time_or_direction"]));
    expect(checks(testCase, { ...answer, heard: { ...answer.heard, english_natural: "It arrives at seven." } }))
      .toContain("sense");
    const tea = { ...empty, kind: "respond", status: "answered", spoken_summary: "They offer tea.",
      suggested_replies: [{ native_script: "No, gracias.", transliteration: "No, gracias.", english: "No, thank you." }] };
    expect(checks(fixture("es", "tea"), tea)).toEqual(["reply_gloss", "reply_form"]);
  });
});

describe("paired benchmark", () => {
  const call = { schema: "example", system: "prompt", outputTokens: 100 };
  const before = {
    synthetic: true, humanReviewed: false, language: "es", group: "sentence", id: testCase.id,
    input: createHash("sha256").update(JSON.stringify(testCase.request)).digest("hex"),
    model: "example", digest: "identical", ollama: "v1", seed: 42,
    commit: "test", dirty: false, prompt: "old", mode: "full", elapsedMs: 1000,
    resident: true, status: "answered", calls: [call], explanation: answer,
  };
  const after = { ...before, prompt: "new", mode: "compact", elapsedMs: 300 };

  it("retains failures, cold starts and multiple calls without inflating matched gains", () => {
    const report = score([before, after,
      { ...before, seed: 43, resident: false }, { ...after, seed: 43, calls: [call, call], elapsedMs: 1500 },
      { ...before, seed: 44 }, { ...after, seed: 44, status: "error", explanation: undefined, elapsedMs: 1 }]);
    expect(report.newFlags).toBe(1);
    expect(report.previouslyPassingNowFlagged).toBe(1);
    expect(report.total.compact.errors).toBe(1);
    expect(report.total.compact.matchedWarmMs).toMatchObject({ n: 1, median: 300 });
    expect(report.total.compact.matchedAnsweredMs).toMatchObject({ n: 2, median: 900 });
    expect(report.total.compact.allElapsedMs.n).toBe(3);
    expect(report.total.compact.multiCalls).toBe(1);
    expect(report.total.full.coldMs.n).toBe(1);
    expect(report.sameInitialSchemaAndSystem).toHaveLength(3);
  });

  it("exposes throughput drift and deadline overruns without removing them", () => {
    const report = score([{ ...before, calls: [{ ...call, decodeMs: 5000 }] },
      { ...after, calls: [{ ...call, decodeMs: 25000 }, { ...call, decodeMs: 25000 }], elapsedMs: 87500 }]);
    expect(report.total.full.decodeTokensPerSecond.median).toBe(20);
    expect(report.total.compact.decodeTokensPerSecond.median).toBe(4);
    expect(report.total.compact.matchedOutputTokens.median).toBe(200);
    expect(report.total.compact.overOneMinute).toBe(1);
    expect(report.total.compact.matchedWarmMs.max).toBe(87500);
  });

  it("rejects incomplete, duplicated and incompatible measurements", () => {
    expect(() => score([before])).toThrow(/Missing arm/);
    expect(() => score([before, before])).toThrow(/Duplicate/);
    expect(() => score([before, { ...after, seed: 43 }])).toThrow(/Missing arm/);
    expect(() => score([before, { ...after, digest: "other" }])).toThrow(/mismatch/);
    expect(() => score([before, { ...after, input: "other" }])).toThrow(/fixture/);
    expect(() => score([before, { ...after, synthetic: false }])).toThrow();
  });
});
