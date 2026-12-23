import { createHash } from "node:crypto";
import { z } from "zod";
import { validateScripts } from "../src/ai/provider.js";
import { checkExplanation, Explanation, Language } from "../src/schemas.js";
import { groups, speedCases, type SpeedCase } from "./rewind-speed-cases.js";

const time = z.number().nonnegative();
const row = z.object({
  synthetic: z.literal(true), humanReviewed: z.literal(false), commit: z.string(), dirty: z.boolean(),
  model: z.string(), digest: z.string().min(1), ollama: z.string(), prompt: z.string(),
  id: z.string(), language: Language, group: z.enum(groups), input: z.string(),
  mode: z.enum(["full", "compact"]), seed: z.number().int(), resident: z.boolean().nullable(),
  elapsedMs: time, status: z.union([Explanation.shape.status, z.literal("error")]),
  reason: z.string().optional(), path: z.string().optional(), explanation: z.unknown().optional(),
  calls: z.array(z.object({
    system: z.string(), schema: z.string(), promptTokens: time.optional(), outputTokens: time.optional(),
    loadMs: time.optional(), promptMs: time.optional(), decodeMs: time.optional(), totalMs: time.optional(),
  })),
});
export type Row = z.infer<typeof row>;

const form = (s: string) => s.normalize("NFC").toLowerCase().replace(/[\s\p{P}]/gu, "");
const negative = /\b(?:no|not|never|don['’]t|won['’]t|decline|refuse|can't|cannot)\b/i;
const yes: Record<Language, RegExp> = {
  ta: /வேணும்|வேண்டும்|ஆமா|ஆம்|சரி/u,
  ml: /വേണം|അതെ|ശരി/u,
  zh: /好|要|想喝|可以|来一/u, hi: /हाँ|हां|जी|चाहिए|ज़रूर|जरूर/u,
  ar: /نعم|أجل|أريد|بالتأكيد|بالطبع/u,
  es: /sí|claro|por favor|me gustaría|con gusto/iu,
  fr: /oui|volontiers|je veux bien|avec plaisir/iu,
};
const refusal = /வேணாம்|வேண்டாம்|വേണ്ട|不要|不用|不想|नहीं|لا\s|(?:^|\s)(?:no|non|pas)\b/iu;
const unsupported = /\b(?:mom|mum|mother|dad|father|sister|brother|grandma|grandpa|aunt|uncle|boss|wife|husband)\b/i;

// Fixture-specific screens deliberately use a small list of expected senses.
// A passing screen is not a language-quality rating. Inspect every paired
// answer for naturalness, tone, transliteration, omissions and added claims.
export function checks(c: SpeedCase, output: unknown): string[] {
  const parsed = Explanation.safeParse(output);
  if (!parsed.success) return ["schema"];
  const e = parsed.data;
  const problems: string[] = [];
  if (checkExplanation(e)) problems.push("contract");
  try { validateScripts(structuredClone(e), c.language); } catch { problems.push("script"); }
  const expected = c.scenario === "absent" ? "no_relevant_speech" :
    c.scenario === "ambiguous" ? "needs_clarification" : "answered";
  if (e.status !== expected) problems.push("status");
  if (expected !== "answered") {
    if (e.items.length || e.heard || e.suggested_replies.length || e.alternatives.length || e.grammar_note) {
      problems.push("unsupported_translation");
    }
    if (c.options && !c.options.every(word => e.clarification?.options.includes(word))) problems.push("options");
    return problems;
  }
  if (e.status !== "answered") return problems;
  if (e.kind !== c.request.kind) problems.push("kind");
  const source = c.request.transcript.primary.at(-1)!.text;
  const english = e.heard?.english_natural ?? "";
  const evidence = [e.spoken_summary, english, ...e.items.map(i => i.contextual_meaning)].join(" ");
  if (unsupported.test(evidence)) problems.push("unsupported_role");
  // The recognizer can return a Romanized sentence where the model writes
  // the original script. Avoid guessing spelling equivalence during scoring.
  const romanized = c.scenario === "mixed" && ["ta", "ml", "hi"].includes(c.language);
  if (e.heard && !romanized && form(e.heard.native_script) !== form(source)) problems.push("source");
  if (c.target) {
    const item = e.items[0];
    const sense = c.scenario === "word" ? /\bkeys?\b/i : c.language === "ar" ?
      /\bdrink(?:ing|s)?\b/i : /\b(?:wants?|needs?|would like|desire|wish)\b/i;
    if (!item || form(item.native_script) !== form(c.target)) problems.push("target");
    if (!item || !sense.test(item.english_meaning) || negative.test(item.english_meaning)) problems.push("sense");
  } else if (c.scenario === "sentence") {
    if (!e.heard) problems.push("source");
    if (!/\btrain\b/i.test(english) || !/\b(?:six|6)\b/i.test(english) ||
        !/\b(?:leaves?|leaving|depart(?:s|ing)?|sets? off|starts?)\b/i.test(english) ||
        negative.test(english)) problems.push("sense");
    if (/\b(?:[ap]\.?m\.?|morning|evening|tonight|tomorrow|arriv\w*)\b/i.test(evidence)) {
      problems.push("unsupported_time_or_direction");
    }
  } else if (c.scenario === "mixed") {
    if (!e.heard) problems.push("source");
    // A positive near-match is dangerous even if the app shows a valid card.
    const negated = /\bthey\s+(?:(?:did|have|had)(?:n['’]t|\s+not)|never)\s+(?:buy|bought|get|got|purchas(?:e|ed))\s+(?:(?:a|the|their|any)\s+)?tickets?\b/i;
    if (!negated.test(english) || /\bthey (?:bought|did buy|purchased|got)\b/i.test(e.spoken_summary)) {
      problems.push("negation_or_subject");
    }
  } else if (c.scenario === "tea") {
    const reply = e.suggested_replies[0];
    if (!/\btea\b/i.test(english || e.spoken_summary)) problems.push("offer");
    if (!reply || !/\b(?:yes|please|sure|of course|i['’]d like|i want|i['’]ll have|okay)\b/i.test(reply.english)
        || negative.test(reply.english)) problems.push("reply_gloss");
    const native = reply?.native_script.normalize("NFC").replace(/[\u064B-\u0652]/gu, "") ?? "";
    if (!yes[c.language].test(native) || refusal.test(native) || /[/／⁄]/u.test(native)) problems.push("reply_form");
  }
  return problems;
}

export function pairRows(records: unknown[]) {
  const pairs = new Map<string, Partial<Record<Row["mode"], Row>>>();
  const fixtures = new Map(speedCases.map(c => [c.id, c]));
  const stamps = new Map<Row["mode"], string>();
  for (const record of records) {
    const r = row.parse(record);
    const c = fixtures.get(r.id);
    if (!c || c.language !== r.language || c.scenario !== r.group ||
        createHash("sha256").update(JSON.stringify(c.request)).digest("hex") !== r.input) {
      throw Error("Unrecognized input or changed fixture");
    }
    if (r.status !== "error" && r.status !== (r.explanation as Explanation | undefined)?.status) {
      throw Error("Response status mismatch");
    }
    const stamp = JSON.stringify([r.commit, r.dirty, r.model, r.digest, r.ollama, r.prompt]);
    if (stamps.has(r.mode) && stamps.get(r.mode) !== stamp) throw Error("Mixed versions in one arm");
    stamps.set(r.mode, stamp);
    const key = r.id + "/" + r.seed;
    const pair = pairs.get(key) ?? {};
    if (pair[r.mode]) throw Error("Duplicate result: " + key);
    pair[r.mode] = r;
    pairs.set(key, pair);
  }
  if (!pairs.size) throw Error("No samples");
  return Array.from(pairs, ([key, { full, compact }]) => {
    if (!full || !compact) throw Error("Missing arm: " + key);
    if (full.digest !== compact.digest || full.model !== compact.model || full.ollama !== compact.ollama) {
      throw Error("Model or runtime mismatch: " + key);
    }
    const c = fixtures.get(full.id)!;
    const assess = (r: Row) => r.status === "error" ? ["error"] : checks(c, r.explanation);
    const baseline = assess(full), candidate = assess(compact);
    return { key, c, full, compact, baseline, candidate,
      regressions: candidate.filter(problem => !baseline.includes(problem)) };
  });
}

type Pair = ReturnType<typeof pairRows>[number];
function times(samples: number[]) {
  if (samples.length === 0) return { n: 0 };
  const a = [...samples].sort((x, y) => x - y);
  const mid = Math.floor(a.length / 2);
  return { n: a.length, median: a.length % 2 ? a[mid] : (a[mid - 1] + a[mid]) / 2,
    p95: a[Math.ceil(a.length * 0.95) - 1], max: a.at(-1) };
}

function summarize(pairs: Pair[]) {
  const matched = pairs.filter(p => p.full.status === "answered" && p.compact.status === "answered"
    && !p.baseline.length && !p.candidate.length);
  function arm(mode: Row["mode"]) {
    const samples = pairs.map(p => p[mode]);
    const calls = samples.flatMap(r => r.calls);
    const elapsed = (rows: Row[]) => times(rows.map(r => r.elapsedMs));
    return {
      passed: pairs.filter(p => !(mode === "full" ? p.baseline : p.candidate).length).length,
      errors: samples.filter(r => r.status === "error").length,
      answered: samples.filter(r => r.status === "answered").length,
      controls: samples.filter(r => r.group === "ambiguous" || r.group === "absent").length,
      noCalls: samples.filter(r => !r.calls.length).length,
      multiCalls: samples.filter(r => r.calls.length > 1).length,
      allElapsedMs: elapsed(samples),
      matchedWarmMs: elapsed(matched.filter(p => p.full.resident && p.compact.resident).map(p => p[mode])),
      matchedAnsweredMs: elapsed(matched.map(p => p[mode])),
      coldMs: elapsed(samples.filter(r => r.resident === false)),
      calls: calls.length,
      // Keep suspended and interrupted requests in both timing and quality
      // totals. The provider deadline is 55s. Severe overruns need review.
      overOneMinute: samples.filter(r => r.elapsedMs > 60_000).length,
      decodeTokensPerSecond: times(calls.flatMap(c => c.decodeMs && c.outputTokens ?
        [1000 * c.outputTokens / c.decodeMs] : [])),
      matchedOutputTokens: times(matched.flatMap(p => {
        const tokens = p[mode].calls.map(c => c.outputTokens);
        return tokens.length && tokens.every(t => t !== undefined) ? [tokens.reduce((a, b) => a + b, 0)] : [];
      })),
      byCall: Object.fromEntries((["promptTokens", "outputTokens", "loadMs", "promptMs", "decodeMs"] as const)
        .map(field => [field, times(calls.flatMap(call => call[field] === undefined ? [] : [call[field]]))])),
    };
  }
  return { n: pairs.length, full: arm("full"), compact: arm("compact") };
}

export function score(rows: unknown[]) {
  const pairs = pairRows(rows);
  const split = (key: "language" | "group") => Object.fromEntries(
    Array.from(new Set(pairs.map(p => p.full[key])), k => [k, summarize(pairs.filter(p => p.full[key] === k))]));
  const flags = pairs.filter(p => p.baseline.length || p.candidate.length)
    .map(p => ({ key: p.key, full: p.baseline, compact: p.candidate, newFlags: p.regressions }));
  const identicalSchemas = pairs.filter(p => p.full.calls.length && p.compact.calls.length &&
    p.full.calls[0].schema === p.compact.calls[0].schema && p.full.calls[0].system === p.compact.calls[0].system);
  return { synthetic: true, humanReviewed: false, total: summarize(pairs),
    byLanguage: split("language"), byGroup: split("group"), flags,
    sameInitialSchemaAndSystem: identicalSchemas.map(p => p.key),
    newFlags: flags.filter(f => f.newFlags.length).length,
    previouslyPassingNowFlagged: flags.filter(f => !f.full.length && f.compact.length).length };
}
