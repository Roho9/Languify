// Offline regression against committed synthetic Tamil cases. Replays stored
// output only. It cannot measure current provider quality or model latency.
import { readFileSync } from "node:fs";
import { join } from "node:path";
import { validateScripts } from "../src/ai/provider.js";
import { checkMeaning } from "../src/rewind/meaningCheck.js";
import { retrieve } from "../src/rewind/pipeline.js";
import { checkExplanation, ExplainRequest, Explanation } from "../src/schemas.js";
import { buildCases, root, toRequest } from "./cases.js";

const run = "context-ollama-f320a5e-retrieval_on-20261022T211117Z";
const { outcomes }: { outcomes: { id: string; output: unknown }[] } = JSON.parse(
  readFileSync(join(root, "Results/Raw/context", run + ".json"), "utf8"),
);
const requests = new Map(buildCases().map((c) => [c.id, ExplainRequest.parse(toRequest(c))]));
const counts = { schema: 0, status: 0, script: 0, withheld: 0, admitted: 0 };
let previousSegmentSelected = 0;
for (const row of outcomes) {
  const request = requests.get(row.id);
  if (!request) throw new Error("Missing matching synthetic input");
  const match = retrieve(request);
  if (row.id.startsWith("sb-") && match?.kind === "previous" && match.segment === request.transcript.primary[1]) {
    previousSegmentSelected++;
  }
  const parsed = Explanation.safeParse(row.output);
  if (!parsed.success) { counts.schema++; continue; }
  if (checkExplanation(parsed.data)) { counts.status++; continue; }
  try { validateScripts(parsed.data, request.language); }
  catch { counts.script++; continue; }
  if (checkMeaning(request, parsed.data) !== parsed.data) { counts.withheld++; continue; }
  counts.admitted++;
}
console.log(JSON.stringify({ run, count: outcomes.length, previousSegmentSelected, counts }, null, 2));
