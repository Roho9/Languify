import { z } from "zod";
import { compactSchema, compactSystem, expandAnswer } from "./compact.js";
import {
  Explanation,
  Lesson,
  SuggestionsResponse,
  TutorResponse,
  checkExplanation,
  type ExplainInput,
  type LessonRequest,
  type SuggestionsRequest,
  type TutorRequest,
} from "../schemas.js";
import { AIProviderError, validateScripts, type LanguageAI } from "./provider.js";
import {
  EXPLAIN_SYSTEM,
  LESSON_SYSTEM,
  SUGGESTIONS_SYSTEM,
  TUTOR_SYSTEM,
  explainUserTurn,
  lessonUserTurn,
  suggestionsUserTurn,
  tutorUserTurn,
} from "./prompts.js";

export interface OllamaOptions {
  /** Ollama server, e.g. http://127.0.0.1:11434 */
  baseUrl: string;
  /** Any pulled model, e.g. gemma3:27b */
  model: string;
  timeoutMs: number;
  /** How long Ollama keeps the model in memory between requests. */
  keepAlive: string;
  /** The full schema remains available for paired evaluation and rollback. */
  rewindMode?: "compact" | "full";
}

/**
 * Free, local provider using an open-weight model served by Ollama. Nothing
 * leaves the machine running Ollama. Uses Ollama's structured outputs
 * (`format` = JSON schema), then validates with the same Zod schemas and
 * semantic checks as the Claude provider, so a weaker model can return a
 * worse answer but never a malformed one.
 */
export class OllamaLanguageAI implements LanguageAI {
  constructor(
    private readonly options: OllamaOptions,
    private readonly fetchImpl: typeof fetch = fetch,
  ) {}

  /** An empty chat loads installed weights before the first question. No
   * conversation, authentication data or generated answer is involved. */
  async prewarm(): Promise<void> {
    const url = new URL("/api/chat", this.options.baseUrl);
    if (!["127.0.0.1", "[::1]"].includes(url.hostname) || this.options.keepAlive === "0") return;
    const response = await this.fetchImpl(url, {
      method: "POST", redirect: "error", signal: AbortSignal.timeout(Math.min(this.options.timeoutMs, 15_000)),
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ model: this.options.model, stream: false, keep_alive: this.options.keepAlive, messages: [] }),
    });
    if (!response.ok || (await response.json()).done !== true) {
      throw new AIProviderError("ollama preload failed", "unavailable");
    }
  }

  async explain(req: ExplainInput): Promise<Explanation> {
    const signal = AbortSignal.timeout(this.options.timeoutMs);
    const schema = this.options.rewindMode === "full" ? undefined : compactSchema(req);
    if (schema) {
      try {
        const compact = await this.call(compactSystem(req.kind), explainUserTurn(req, Object.keys(schema.shape.answer.options[0].shape)), schema, 480, signal, 0);
        const explanation = expandAnswer(req, compact);
        if (explanation) return explanation;
      } catch (error) {
        // One fallback for an invalid generation only. Never retry a network
        // error, model timeout or overload, or extend the request deadline.
        if (!(error instanceof AIProviderError && error.kind === "invalid_output")) throw error;
      }
      if (signal.aborted) throw new AIProviderError("ollama timeout", "timeout");
    }
    const result = await this.call(EXPLAIN_SYSTEM, explainUserTurn(req), Explanation, req.detail_level === "detailed" ? 1_400 : 800, signal);
    const problem = checkExplanation(result);
    if (problem) throw new AIProviderError(`explanation failed validation: ${problem}`, "invalid_output");
    return validateScripts(result, req.language);
  }

  async tutorTurn(req: TutorRequest): Promise<TutorResponse> {
    return validateScripts(await this.call(TUTOR_SYSTEM, tutorUserTurn(req), TutorResponse, 600), req.language);
  }

  async suggestions(req: SuggestionsRequest): Promise<z.infer<typeof SuggestionsResponse>> {
    return validateScripts(await this.call(SUGGESTIONS_SYSTEM, suggestionsUserTurn(req), SuggestionsResponse, 1_500), req.language);
  }

  async lesson(req: LessonRequest): Promise<Lesson> {
    return validateScripts(await this.call(LESSON_SYSTEM, lessonUserTurn(req), Lesson, 2_000), req.language);
  }

  /**
   * `maxTokens` caps generation (Ollama `num_predict`). Without a cap a
   * structured-output generation occasionally ran unbounded in benchmarks;
   * the cap keeps every call inside the request timeout. A truncated answer
   * fails validation and is reported, never shown.
   */
  private async call<T extends z.ZodType>(system: string, user: string, schema: T, maxTokens: number,
    signal: AbortSignal = AbortSignal.timeout(this.options.timeoutMs), temperature = 0.2): Promise<z.infer<T>> {
    let response: Response;
    try {
      response = await this.fetchImpl(new URL("/api/chat", this.options.baseUrl), {
        method: "POST",
        redirect: "error",
        headers: { "content-type": "application/json" },
        signal,
        body: JSON.stringify({
          model: this.options.model,
          stream: false,
          keep_alive: this.options.keepAlive,
          format: z.toJSONSchema(schema),
          // Low temperature: explanations should be stable, not creative.
          options: { temperature, num_predict: maxTokens },
          messages: [
            { role: "system", content: system },
            { role: "user", content: user },
          ],
        }),
      });
    } catch (error) {
      if (error instanceof DOMException && (error.name === "TimeoutError" || error.name === "AbortError")) {
        throw new AIProviderError("ollama timeout", "timeout");
      }
      throw new AIProviderError("ollama unreachable; is `ollama serve` running?", "unavailable");
    }

    if (response.status === 404) {
      throw new AIProviderError(`model ${this.options.model} not found; run \`ollama pull ${this.options.model}\``, "unavailable");
    }
    if (!response.ok) {
      throw new AIProviderError(`ollama status ${response.status}`, "unavailable");
    }

    let content: unknown;
    try {
      const body = (await response.json()) as { message?: { content?: string }; done_reason?: string };
      if (body.done_reason === "length") throw new AIProviderError("ollama output hit the token cap", "invalid_output");
      content = JSON.parse(body.message?.content ?? "");
    } catch (error) {
      if (error instanceof AIProviderError) throw error;
      if (error instanceof DOMException && ["TimeoutError", "AbortError"].includes(error.name)) throw new AIProviderError("ollama timeout", "timeout");
      if (!(error instanceof SyntaxError)) throw new AIProviderError("ollama response interrupted", "unavailable");
      throw new AIProviderError("ollama returned invalid JSON", "invalid_output");
    }
    const parsed = schema.safeParse(content);
    if (!parsed.success) throw new AIProviderError("ollama output did not match schema", "invalid_output");
    return parsed.data;
  }
}
