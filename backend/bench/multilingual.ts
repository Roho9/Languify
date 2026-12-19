// Exercise the exact Live Rewind pipeline on one invented household question
// in all seven languages. No microphone or remote endpoint. Review meanings,
// naturalness and register with speakers before claiming language quality.
// To retry a single case: node --import tsx bench/multilingual.ts gemma3:27b ar
import { execFileSync } from "node:child_process";
import { OllamaLanguageAI } from "../src/ai/ollama.js";
import { PROMPT_VERSION } from "../src/ai/prompts.js";
import { explainWithRetrieval, retrieve } from "../src/rewind/pipeline.js";
import { ExplainRequest, Language } from "../src/schemas.js";
import { smokeError } from "./multilingual-error.js";

const invitation: Record<Language, string> = {
  ta: "டீ வேணுமா?", ml: "ചായ വേണോ?", zh: "你想喝茶吗？", hi: "क्या आप चाय लेंगे?",
  es: "¿Quieres té?", ar: "هل تريد الشاي؟", fr: "Tu veux du thé ?",
};

const model = process.argv[2] ?? "gemma3:27b";
if (!["gemma3:27b", "gemma3:12b"].includes(model)) throw Error("Choose a local Gemma 3 variant.");
const languages = process.argv[3] === undefined ? Language.options : [Language.parse(process.argv[3])];
const baseUrl = "http://127.0.0.1:11434";
const tags = await (await fetch(baseUrl + "/api/tags", { redirect: "error", signal: AbortSignal.timeout(5000) })).json() as {
  models: { name: string; digest: string }[];
};
const installed = tags.models.find(m => m.name === model);
if (!installed) throw Error("Model missing. This check does not install models.");
const ai = new OllamaLanguageAI({ model, baseUrl, timeoutMs: 55_000, keepAlive: "1m" });
const commit = execFileSync("git", ["rev-parse", "HEAD"], { encoding: "utf8" }).trim();
const rows = [];
for (const language of languages) {
  const text = invitation[language];
  const request = ExplainRequest.parse({
    language, kind: "respond", question: "How can I say yes?",
    transcript: { language_code: language, primary: [{ text, start: 0, end: 3 }], english: [], window_seconds: 30 },
    learner: { comprehension: 4, speaking: 2, reading: 1 },
  });
  const start = performance.now();
  try {
    const { explanation, path } = await explainWithRetrieval(ai, request, retrieve(request));
    const { status, spoken_summary, heard, suggested_replies } = explanation;
    rows.push({ language, text, path, status, spoken_summary, heard, suggested_replies, ms: Math.round(performance.now() - start) });
  } catch (error) {
    rows.push({ language, text, status: "error", reason: smokeError(error), ms: Math.round(performance.now() - start) });
  }
  const row = rows.at(-1)!;
  console.error(language, row.reason ?? row.status, row.ms);
}
console.log(JSON.stringify({ commit, prompt: PROMPT_VERSION, model, digest: installed.digest, synthetic: true, humanReviewed: false,
  expected: "The speaker offers tea. Suggest a polite way to accept.", rows }, null, 2));
