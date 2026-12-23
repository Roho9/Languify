// This runner accepts only built-in, invented data. Its stdout is synthetic
// evidence for speaker review. Never connect it to a microphone or journal.
// Usage and interpretation are in rewind-speed.md.
import { execFileSync } from "node:child_process";
import { createHash } from "node:crypto";
import { parseArgs } from "node:util";
import { OllamaLanguageAI } from "../src/ai/ollama.js";
import { PROMPT_VERSION } from "../src/ai/prompts.js";
import { Language } from "../src/schemas.js";
import { explainWithRetrieval, retrieve } from "../src/rewind/pipeline.js";
import { smokeError } from "./multilingual-error.js";
import { groups, speedCases, type SpeedCase } from "./rewind-speed-cases.js";

const { values } = parseArgs({ options: {
  mode: { type: "string", default: "paired" },
  model: { type: "string", default: "gemma3:27b" },
  group: { type: "string" }, languages: { type: "string" },
  passes: { type: "string", default: "1" }, seed: { type: "string", default: "42" },
} });
const { mode, model } = values;
type Mode = "full" | "compact";
if (mode !== "paired" && mode !== "full" && mode !== "compact") throw Error("Choose full, compact or paired.");
if (!["gemma3:27b", "gemma3:12b"].includes(model)) throw Error("Choose an installed local Gemma 3 variant.");
const passes = Number(values.passes);
const seed = Number(values.seed);
if (!Number.isInteger(passes) || passes < 1 || passes > 20 || !Number.isSafeInteger(seed) || seed < 0) {
  throw Error("Choose 1 to 20 passes and a nonnegative integer seed.");
}
function select(options: readonly string[], input?: string) {
  const selected = input?.split(",") ?? options;
  if (!selected.every(item => options.includes(item))) throw Error("Expected one or more of " + options.join(","));
  return selected;
}
const languages = select(Language.options, values.languages);
const scenarios = select(groups, values.group ?? groups.filter(g => g !== "mixed").join(","));
const cases = speedCases.filter(c => languages.includes(c.language) && scenarios.includes(c.scenario));
const baseUrl = "http://127.0.0.1:11434";
async function get<T>(path: string): Promise<T> {
  const response = await fetch(baseUrl + "/api/" + path, { redirect: "error", signal: AbortSignal.timeout(5000) });
  if (!response.ok) throw Error("Local Ollama metadata unavailable.");
  return response.json() as Promise<T>;
}
const tags = await get<{ models: { name: string; digest: string }[] }>("tags");
const digest = tags.models.find(m => m.name === model)?.digest;
if (!digest) throw Error("Model missing. This runner does not install models.");
const ollama = (await get<{ version: string }>("version")).version;
const commit = execFileSync("git", ["rev-parse", "HEAD"], { encoding: "utf8" }).trim();
const dirty = !!execFileSync("git", ["status", "--porcelain", "--", "src"], { encoding: "utf8" }).length;
const hash = (value: unknown) => createHash("sha256").update(JSON.stringify(value)).digest("hex");
const meta = { synthetic: true, humanReviewed: false, commit, dirty, prompt: PROMPT_VERSION, model, digest, ollama };
type Call = { system: string; schema: string; promptTokens?: number; outputTokens?: number;
  loadMs?: number; promptMs?: number; decodeMs?: number; totalMs?: number; done?: string };
const ms = (ns?: number) => ns === undefined ? undefined : ns / 1e6;

async function measure(c: SpeedCase, rewindMode: Mode, pass: number) {
  const resident = (await get<{ models: { digest: string }[] }>("ps")).models.some(m => m.digest === digest);
  const trialSeed = seed + pass;
  const calls: Call[] = [];
  const readings: Promise<void>[] = [];
  const instrumented: typeof fetch = async (url, init) => {
    if (String(url) !== baseUrl + "/api/chat") throw Error("Only local chat is allowed.");
    const payload = JSON.parse(String(init?.body));
    payload.options.seed = trialSeed;
    const call: Call = { system: hash(payload.messages[0].content), schema: hash(payload.format) };
    calls.push(call);
    const response = await fetch(url, { ...init, redirect: "error", body: JSON.stringify(payload) });
    // Let production consume the response normally. Inspect numeric fields
    // from a copy without logging raw model output or exposing invalid text.
    readings.push(response.clone().json().then(data => {
      Object.assign(call, { promptTokens: data.prompt_eval_count, outputTokens: data.eval_count,
        loadMs: ms(data.load_duration), promptMs: ms(data.prompt_eval_duration), decodeMs: ms(data.eval_duration),
        totalMs: ms(data.total_duration), done: data.done_reason });
    }).catch(() => undefined));
    return response;
  };
  const options = { model, baseUrl, timeoutMs: 55_000, keepAlive: "5m", rewindMode };
  const ai = new OllamaLanguageAI(options, instrumented);
  const start = performance.now();
  let result;
  try {
    const { explanation, path } = await explainWithRetrieval(ai, c.request, retrieve(c.request));
    result = { status: explanation.status, path, explanation };
  } catch (error) {
    result = { status: "error", reason: smokeError(error) };
  }
  const elapsedMs = performance.now() - start;
  await Promise.all(readings);
  const row = { ...meta, id: c.id, language: c.language, group: c.scenario, input: hash(c.request),
    mode: rewindMode, seed: trialSeed, resident: calls.length ? resident : null, elapsedMs, calls, ...result };
  console.log(JSON.stringify(row));
  console.error(c.id, rewindMode, result.status, Math.round(elapsedMs) + "ms", calls.length + " call(s)");
}

for (let pass = 0; pass < passes; pass++) {
  for (const [i, c] of cases.entries()) {
    // Alternate which arm goes first, then reverse the order on a repeat.
    const arms: Mode[] = mode !== "paired" ? [mode] :
      (pass + i) % 2 === 0 ? ["full", "compact"] : ["compact", "full"];
    for (const arm of arms) await measure(c, arm, pass);
  }
}
