// Offline score. The inputs must be the JSON lines from rewind-speed.ts.
import { readFileSync, writeFileSync } from "node:fs";
import { parseArgs } from "node:util";
import { pairRows, score } from "./rewind-speed-score.js";

const { positionals, values } = parseArgs({
  allowPositionals: true, options: { review: { type: "string" }, group: { type: "string" } },
});
if (!positionals.length) throw Error("Pass paired.jsonl or baseline.jsonl candidate.jsonl");
const selected = values.group?.split(",");
const rows = positionals.flatMap(file => readFileSync(file, "utf8").split("\n")
  .filter(line => line.trim()).map(line => JSON.parse(line)))
  .filter(row => !selected || selected.includes(row.group));
const report = score(rows);

if (values.review) {
  // Prevent CSV formulas from untrusted model fields. Never overwrite a
  // partially or fully assessed review by accident.
  const quote = (value: string) => {
    const plain = /^\s*[=+\-@]/.test(value) ? "'" + value : value;
    return '"' + plain.replaceAll('"', '""') + '"';
  };
  const lines = [["pair", "mode", "question", "transcript", "hint", "expected", "outcome",
    "summary", "heard", "items", "replies", "clarification", "semantic_accuracy_0_2",
    "contextual_correctness_0_2", "fluency_0_2", "cultural_appropriateness_0_2",
    "unsupported_claims_y_n", "usefulness_0_2", "reviewer", "notes"]];
  for (const { key, c, full, compact } of pairRows(rows)) {
    for (const r of [full, compact]) {
      const e = r.explanation as Record<string, unknown> | undefined;
      const expected = {
        dinner: c.language === "ar" ? "we drink" : "want or need",
        word: "key", tea: "accept an offer of tea", sentence: "the train leaves at six",
        mixed: "they did not buy the ticket", ambiguous: "clarify the two candidates",
        absent: "no relevant speech",
      }[c.scenario];
      lines.push([key, r.mode, c.request.question,
        c.request.transcript.primary.map(s => s.text).join(" | "), c.request.sounds_like ?? "",
        expected, r.reason ?? r.status, String(e?.spoken_summary ?? ""), JSON.stringify(e?.heard ?? null),
        JSON.stringify(e?.items ?? []), JSON.stringify(e?.suggested_replies ?? []),
        JSON.stringify(e?.clarification ?? null), "", "", "", "", "", "", "", ""]);
    }
  }
  writeFileSync(values.review, "\uFEFF" + lines.map(line => line.map(quote).join(",")).join("\r\n") + "\r\n",
    { encoding: "utf8", flag: "wx" });
}
console.log(JSON.stringify(report, null, 2));
// A regression review must not be hidden by faster or newly passing pairs.
if (report.newFlags > 0) process.exitCode = 1;
