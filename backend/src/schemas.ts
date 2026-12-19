import { z } from "zod";

// Wire contracts shared with the iOS app (LanguifyKit). Keys are snake_case
// because the app encodes with `.convertToSnakeCase`.

export const Language = z.enum(["ta", "ml", "zh", "hi", "es", "ar", "fr"]);
export type Language = z.infer<typeof Language>;

export const LANGUAGE_NAMES: Record<Language, string> = {
  ta: "Tamil", ml: "Malayalam", zh: "Mandarin Chinese", hi: "Hindi",
  es: "Spanish", ar: "Modern Standard Arabic", fr: "French",
};

export const QuestionKind = z.enum(["auto", "word", "sentence", "expression", "gist", "respond", "grammar", "pronunciation"]);

const Segment = z.object({
  text: z.string().max(2_000),
  start: z.number().nonnegative(),
  end: z.number().nonnegative(),
  confidence: z.number().min(0).max(1).nullish(),
  alternatives: z.array(z.string().max(2_000)).max(10).default([]),
});

export const Transcript = z.object({
  language_code: Language,
  primary: z.array(Segment).max(200),
  english: z.array(Segment).max(200),
  // Two minutes is the longest rewind window the app offers.
  window_seconds: z.number().positive().max(120.001),
}).refine((t) => {
  const segments = [...t.primary, ...t.english];
  // Allow small recognition timestamp rounding at the end of the audio.
  if (segments.some((s) => s.start > s.end || s.end > t.window_seconds + 0.5)) return false;
  if (!segments.some((s) => s.text.trim())) return false;
  const size = segments.reduce((n, s) => n + s.text.length + s.alternatives.reduce((m, a) => m + a.length, 0), 0);
  return size <= 24_000;
}, "invalid transcript");
export type Transcript = z.infer<typeof Transcript>;

export const Learner = z.object({
  comprehension: z.number().int().min(1).max(5),
  speaking: z.number().int().min(1).max(5),
  reading: z.number().int().min(1).max(5),
  recent_words: z.array(z.string().max(80)).max(20).default([]),
});
export type Learner = z.infer<typeof Learner>;

export const ExplainRequest = z.object({
  language: Language,
  question: z.string().trim().min(1).max(500),
  kind: QuestionKind,
  sounds_like: z.string().max(120).nullish(),
  user_context: z.string().max(300).nullish(),
  transcript: Transcript,
  learner: Learner,
  clarification: z.object({ question: z.string().max(300), chosen_option: z.string().max(200) }).nullish(),
  detail_level: z.enum(["concise", "detailed"]).default("concise"),
}).refine((r) => r.language === r.transcript.language_code, "language mismatch");
export type ExplainRequest = z.infer<typeof ExplainRequest>;

/** Server-side input to the model. `phonetic_match` is set only by the
 * server's retrieval step; clients cannot send it (Zod strips unknown keys). */
export type ExplainInput = ExplainRequest & { phonetic_match?: { surface: string; utterance: number } };

// ---- Model output (structured outputs). Optional fields are nullable rather
// than omitted so every key is present for the constrained decoder.

const text = (limit = 1000) => z.string().trim().min(1).max(limit);
const optionalNote = z.string().trim().max(1000).nullable();
const Phrase = z.object({
  native_script: z.string().trim().max(1000),
  transliteration: text(),
  english: text(),
});

const VocabularyItem = z.object({
  native_script: z.string().trim().max(400),
  transliteration: text(80),
  english_meaning: text(200),
  contextual_meaning: text(),
  pronunciation_hint: text(300),
  part_of_speech: optionalNote,
  register: z.enum(["formal", "informal", "neutral", "unknown"]),
  usage_note: optionalNote,
  cultural_note: optionalNote,
  regional_note: optionalNote,
  example: Phrase.nullable(),
  related: z.array(text(120)).max(10),
});

export const Explanation = z.object({
  status: z.enum(["answered", "needs_clarification", "no_relevant_speech", "uncertain"]),
  kind: QuestionKind,
  spoken_summary: text(420),
  heard: z
    .object({
      native_script: z.string().trim().max(1000),
      transliteration: text(),
      english_natural: text(),
      literal_gloss: optionalNote,
    })
    .nullable(),
  items: z.array(VocabularyItem).max(5),
  suggested_replies: z.array(Phrase).max(3),
  grammar_note: optionalNote,
  clarification: z.object({ question: text(300), options: z.array(text(200)).min(2).max(4) }).nullable(),
  alternatives: z.array(z.object({ transliteration: text(200), english_meaning: text(400) })).max(5),
  uncertainty_note: optionalNote,
});
export type Explanation = z.infer<typeof Explanation>;

/** Server-side checks beyond the schema, mirroring LanguifyKit's validator. */
export function checkExplanation(e: Explanation): string | null {
  if (!e.spoken_summary.trim()) return "empty spoken_summary";
  if (e.status === "needs_clarification") {
    const choices = new Set(e.clarification?.options.map((s) => s.trim().toLowerCase()).filter(Boolean));
    if (!e.clarification?.question.trim() || choices.size < 2) return "clarification without two distinct options";
  } else if (e.clarification) return "unexpected clarification";
  if (e.status === "uncertain" && !e.uncertainty_note?.trim()) return "uncertain without an explanation";
  if (e.status === "no_relevant_speech" && (e.items.length || e.heard || e.suggested_replies.length || e.grammar_note || e.alternatives.length)) {
    return "translation provided for absent speech";
  }
  if (e.status === "answered" && e.kind === "respond" && !e.suggested_replies.length) {
    return "reply request answered without a suggested reply";
  }
  if (e.status === "answered" && e.items.length === 0 && !e.heard && e.suggested_replies.length === 0 && !e.grammar_note) {
    return "answered without content";
  }
  return null;
}

// ---- Tutor

export const TutorRequest = z.object({
  language: Language,
  scenario: z.string().trim().min(1).max(200),
  history: z
    .array(
      z.object({
        id: z.string().max(64).optional(),
        role: z.enum(["tutor", "learner"]),
        transliteration: z.string().max(1_000),
        native_script: z.string().max(1_000).default(""),
        english: z.string().max(1_000).default(""),
      }),
    )
    .max(40),
  learner_utterance: z.string().max(1_000),
  learner_utterance_confidence: z.number().min(0).max(1).nullish(),
  learner: Learner,
});
export type TutorRequest = z.infer<typeof TutorRequest>;

export const TutorResponse = z.object({
  reply: Phrase,
  correction: z.object({ natural: Phrase, explanation: text() }).nullable(),
  encouragement: text(500),
  assessment: z.object({
    fluency: z.number().min(0).max(1),
    grammar: z.number().min(0).max(1),
    complete_sentence: z.boolean(),
    used_english: z.boolean(),
  }),
});
export type TutorResponse = z.infer<typeof TutorResponse>;

// ---- Proactive suggestions

export const SuggestionsRequest = z.object({
  language: Language,
  transcript: Transcript,
  learner: Learner,
  known_words: z.array(z.string().max(80)).max(200).default([]),
}).refine((r) => r.language === r.transcript.language_code && r.transcript.primary.some((s) => s.text.trim()), "missing primary transcript");
export type SuggestionsRequest = z.infer<typeof SuggestionsRequest>;

export const SuggestionsResponse = z.object({ items: z.array(VocabularyItem).max(5) });

// ---- Lessons

export const LessonRequest = z.object({
  language: Language,
  focus: z.enum(["listening", "speaking", "vocabulary", "pronunciation", "sentenceConstruction", "grammar"]),
  words: z
    .array(z.object({ transliteration: z.string().max(80), english: z.string().max(200), context: z.string().max(400).nullish() }))
    .max(15),
  learner: Learner,
});
export type LessonRequest = z.infer<typeof LessonRequest>;

export const Lesson = z.object({
  title: text(200),
  goal: text(500),
  steps: z.array(
    z.object({
      kind: z.enum(["explain", "listen_and_repeat", "build_sentence", "speak_prompt"]),
      prompt: text(),
      model: Phrase.nullable(),
      tip: optionalNote,
    }),
  ).min(1).max(8),
});
export type Lesson = z.infer<typeof Lesson>;
