import { AIProviderError } from "../src/ai/provider.js";

// Synthetic benchmark only. Never log a provider's message, response or stack.
const rejection = new Map([
  ["ollama output hit the token cap", "token_cap"],
  ["ollama returned invalid JSON", "json"],
  ["ollama output did not match schema", "schema"],
  ["invalid native script", "native_script"],
  ["invalid transliteration", "transliteration"],
  ["invalid vocabulary length", "vocabulary_length"],
]);

export function smokeError(error: unknown): string {
  if (!(error instanceof AIProviderError)) return "unknown";
  if (error.kind !== "invalid_output") return error.kind;
  const label = error.message.startsWith("explanation failed validation: ") ? "answer_constraints" : rejection.get(error.message);
  return label ? `invalid_output/${label}` : error.kind;
}
