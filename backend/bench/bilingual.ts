// A deliberately small developer diagnostic. Only fixed, invented inputs are
// accepted. Run with local, already-pulled models and review the output manually.
import { execFileSync } from "node:child_process";
import { OllamaLanguageAI } from "../src/ai/ollama.js";
import { ExplainRequest } from "../src/schemas.js";
import { explainWithRetrieval, retrieve } from "../src/rewind/pipeline.js";

const examples = [
  ["ta", "enakku romba pasikkuthu saapida polaamaa", "pasikkuthu", "பசிக்குது", "hungry"],
  ["ml", "enikku nalla vishappundu namukku kazhikkaam", "vishappundu", "വിശപ്പുണ്ട്", "hungry"],
  ["ta", "meeting mudinjathum veettukku varen", "mudinjathum", "முடிஞ்சதும்", "as soon as it ends"],
  ["ml", "meeting kazhinjaal udane veettil varaam", "kazhinjaal", "കഴിഞ്ഞാൽ", "when it ends"],
  ["ta", "paatti neenga saaptingalaa", "neenga", "நீங்க", "you (respectful)"],
  ["ml", "ammachi ningal chaaya kudicho", "ningal", "നിങ്ങൾ", "you (respectful)"],
  ["ta", "innikki office pogala", "mazhai", null, "absent"],
  ["ml", "innu office poyilla", "mazha", null, "absent"],
] as const;

const url = "http://127.0.0.1:11434";
const model = process.argv[2] ?? "gemma3:27b";
if (!["gemma3:12b", "gemma3:27b"].includes(model)) throw Error("Choose a local Gemma 3 variant.");
const tags = await (await fetch(url + "/api/tags")).json() as { models: {name:string, digest:string}[] };
const installed = tags.models.find(m => m.name === model);
if (!installed) throw Error("Model missing. This diagnostic does not install models.");
const ai = new OllamaLanguageAI({ model, baseUrl: url, timeoutMs: 60_000, keepAlive: "1m" });
const commit = execFileSync("git", ["rev-parse", "HEAD"], {encoding: "utf8"}).trim();
const rows = [];
for (const [language, text, target, spelling, gloss] of examples) {
  const request = ExplainRequest.parse({
    language, question: "What did the word that sounded like " + target + " mean?",
    kind: "word", sounds_like: target, detail_level: "concise",
    transcript: { language_code: language, primary: [{ text, start: 0, end: 3 }], english: [], window_seconds: 30 },
    learner: { comprehension: 4, speaking: 2, reading: 1 },
  });
  const start = performance.now();
  const input = { language, text, target, spelling, gloss };
  try {
    const { explanation, path } = await explainWithRetrieval(ai, request, retrieve(request));
    const { status, spoken_summary, items } = explanation;
    rows.push({ ...input, ms: Math.round(performance.now() - start), path, status, spoken_summary,
      items: items.map(({native_script, transliteration, english_meaning, register}) =>
        ({ native_script, transliteration, english_meaning, register })) });
  } catch {
    rows.push({ ...input, ms: Math.round(performance.now() - start), status: "error" });
  }
  console.error(language, target, rows.at(-1)?.status, rows.at(-1)?.ms);
}
console.log(JSON.stringify({ commit, model, digest: installed.digest, synthetic: true, humanReviewed: false, rows }, null, 2));
