import type { Explanation, ExplainInput, Lesson, LessonRequest, SuggestionsRequest, TutorRequest, TutorResponse } from "../schemas.js";
import type { z } from "zod";
import type { SuggestionsResponse } from "../schemas.js";

/**
 * Language intelligence behind the API. The Claude implementation is the
 * production provider; tests inject a fake. Swapping providers means writing
 * another class against this interface, nothing else changes.
 */
export interface LanguageAI {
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

/**
 * An absent script is preferable to a guessed one. Mixed Latin terms are
 * fine, but a claimed native rendering has to contain a letter of that
 * language. Apply the same check to nested examples, replies and corrections.
 */
export function validateScripts<T>(value: T, language: "ta" | "ml"): T {
  const expected = language === "ta" ? /(?=\p{L})\p{Script=Tamil}/u : /(?=\p{L})\p{Script=Malayalam}/u;
  const other = language === "ta" ? /\p{Script=Malayalam}/u : /\p{Script=Tamil}/u;
  function visit(node: unknown) {
    if (!node || typeof node !== "object") return;
    for (const [field, item] of Object.entries(node)) {
      if (field === "native_script" && typeof item === "string" && item.trim() && (!expected.test(item) || other.test(item))) {
        throw new AIProviderError("invalid native script", "invalid_output");
      }
      visit(item);
    }
  }
  visit(value);
  return value;
}
