import type { Language, Explanation, ExplainInput, Lesson, LessonRequest, SuggestionsRequest, TutorRequest, TutorResponse } from "../schemas.js";
import type { z } from "zod";
import type { SuggestionsResponse } from "../schemas.js";

/**
 * Language intelligence behind the API. The Claude implementation is the
 * production provider; tests inject a fake. Swapping providers means writing
 * another class against this interface, nothing else changes.
 */
export interface LanguageAI {
  prewarm?(): Promise<void>;
  explain(req: ExplainInput): Promise<Explanation>;
  tutorTurn(req: TutorRequest): Promise<TutorResponse>;
  suggestions(req: SuggestionsRequest): Promise<z.infer<typeof SuggestionsResponse>>;
  lesson(req: LessonRequest): Promise<Lesson>;
}

/** Thrown when the provider is unreachable or returns unusable output. */
export class AIProviderError extends Error {
  constructor(
    message: string,
    readonly kind: "unavailable" | "rate_limited" | "invalid_output" | "refused" | "timeout",
  ) {
    super(message);
  }
}

const LATIN = /\p{Script=Latin}/u;
const scripts: Record<Language, RegExp> = {
  ta: /\p{Script=Tamil}/u,
  ml: /\p{Script=Malayalam}/u,
  zh: /\p{Script=Han}/u,
  hi: /\p{Script=Devanagari}/u,
  es: LATIN,
  ar: /\p{Script=Arabic}/u,
  fr: LATIN,
};

// Require a real letter. Numerals and punctuation alone never identify a
// language. Mixed English words remain valid in non-Latin conversations.
// A Latin script check cannot distinguish French, Spanish and English.
function validRendering(text: string, expected: RegExp): boolean {
  let found = false;
  for (const c of text.normalize("NFC")) {
    // Modifier apostrophes, Arabic elongation and iteration marks are not
    // independent base letters identifying a script.
    if (!/\p{L}/u.test(c) || /\p{Lm}/u.test(c)) continue;
    if (expected.test(c)) found = true;
    else if (!LATIN.test(c)) return false;
  }
  return found;
}

/** Validate parsed model output including nested corrections and examples.
 * For Latin languages use the original spelling throughout, including TTS,
 * instead of presenting an invented second spelling for the same phrase. */
export function validateScripts<T>(value: T, language: Language): T {
  const expected = scripts[language];
  function visit(node: unknown) {
    if (!node || typeof node !== "object") return;
    const phrase = node as Record<string, unknown>;
    const native = phrase.native_script;
    const reading = phrase.transliteration;
    if (typeof native === "string" && native.trim() && !validRendering(native, expected)) {
      throw new AIProviderError("invalid native script", "invalid_output");
    }
    if (typeof reading === "string" && !validRendering(reading, LATIN)) {
      throw new AIProviderError("invalid transliteration", "invalid_output");
    }
    if (expected === LATIN && typeof native === "string" && typeof reading === "string") {
      const spelling = (native.trim() || reading).normalize("NFC");
      // Keep both fields inside their Zod limits even for short vocabulary entries.
      if ("english_meaning" in phrase && spelling.length > 80) {
        throw new AIProviderError("invalid vocabulary length", "invalid_output");
      }
      phrase.native_script = spelling;
      phrase.transliteration = spelling;
    }
    for (const child of Object.values(phrase)) visit(child);
  }
  visit(value);
  return value;
}
