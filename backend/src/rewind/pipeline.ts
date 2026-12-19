import { checkMeaning } from "./meaningCheck.js";
import type { LanguageAI } from "../ai/provider.js";
import type { ExplainInput, ExplainRequest, Explanation, Transcript } from "../schemas.js";
import { classify, clarificationFor, findCandidates, type Retrieval as PhoneticRetrieval } from "./candidates.js";

export type ExplainPath = "model" | "model_with_phonetic_hint" | "phonetic_clarification" | "previous_utterance";
type Retrieval = PhoneticRetrieval | { kind: "previous"; segment: Transcript["primary"][number] };

const previousSentence = /^(?:(?:what did|what does|translate|explain|can you explain) )?(?:the )?(?:previous sentence|(?:sentence|one) before (?:that|this)(?: one)?)(?: mean)?[?.!]?$/i;

/** Prefer an explicit temporal reference over the model's most-recent bias.
 * Speech segments are not necessarily sentences, so leave overlapping and
 * multi-sentence results to contextual interpretation. */
export function retrieve(req: ExplainRequest, enabled = true): Retrieval | null {
  if (!enabled || req.clarification) return null;
  if (req.sounds_like) return classify(findCandidates(req));
  if ((req.kind === "sentence" || req.kind === "auto") && previousSentence.test(req.question.trim())) {
    const segments = req.transcript.primary.filter((s) => s.text.trim());
    const previous = segments.at(-2);
    const last = segments.at(-1);
    if (previous && last && previous.end <= last.start && ![previous, last].some((s) => /(?:[.?!]\s+|[。！？؟।]\s*)\S/u.test(s.text.trim()))) {
      return { kind: "previous", segment: previous };
    }
  }
  return null;
}

export async function explainWithRetrieval(
  ai: LanguageAI,
  req: ExplainRequest,
  retrieval: Retrieval | null,
): Promise<{ explanation: Explanation; path: ExplainPath }> {
  if (retrieval?.kind === "previous") {
    const selected = retrieval.segment;
    const { english } = req.transcript;
    const focused: ExplainInput = {
      ...req,
      kind: "sentence",
      question: "What does this utterance mean? Ask if the segment seems incomplete.",
      transcript: {
        ...req.transcript,
        primary: [selected],
        english: english.filter((s) => s.start >= selected.start - 0.25 && s.end <= selected.end + 0.25),
      },
    };
    return { explanation: checkMeaning(req, await ai.explain(focused)), path: "previous_utterance" };
  }
  if (retrieval?.kind === "ambiguous") {
    return { explanation: clarificationFor(req, retrieval.candidates), path: "phonetic_clarification" };
  }
  if (retrieval?.kind === "single") {
    const hinted: ExplainInput = { ...req, phonetic_match: { surface: retrieval.candidate.surface, utterance: retrieval.candidate.utterance } };
    return { explanation: checkMeaning(req, await ai.explain(hinted)), path: "model_with_phonetic_hint" };
  }
  return { explanation: checkMeaning(req, await ai.explain(req)), path: "model" };
}
