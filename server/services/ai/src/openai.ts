// Calls OpenAI's Chat Completions API. The key lives only in this container's
// environment (OPENAI_API_KEY), never in the app.
import { env, envInt, HttpError } from "@orbit/common";

export type ContentPart =
  | { type: "text"; text: string }
  | { type: "image_url"; image_url: { url: string; detail?: "low" | "high" | "auto" } };

export interface ChatOptions {
  content: string | ContentPart[];
  maxTokens: number;
  reasoningEffort?: "low" | "medium" | "high";
  json?: boolean;
}

export const openaiModel = () => env("OPENAI_MODEL", "gpt-5.6-terra");

export async function chat(options: ChatOptions): Promise<string> {
  const apiKey = env("OPENAI_API_KEY");
  if (!apiKey) throw new HttpError(503, "AI 서버 설정이 끝나지 않았어요. (OPENAI_API_KEY 없음)");

  let response: Response;
  try {
    response = await fetch(`${env("OPENAI_BASE_URL", "https://api.openai.com/v1")}/chat/completions`, {
      method: "POST",
      headers: { "Content-Type": "application/json", Authorization: `Bearer ${apiKey}` },
      body: JSON.stringify({
        model: openaiModel(),
        reasoning_effort: options.reasoningEffort ?? "low",
        messages: [{ role: "user", content: options.content }],
        max_completion_tokens: options.maxTokens,
        ...(options.json ? { response_format: { type: "json_object" } } : {}),
      }),
      // The app gives up after 65 s, so stop a little before that.
      signal: AbortSignal.timeout(envInt("OPENAI_TIMEOUT_MS", 58_000)),
    });
  } catch (error) {
    if ((error as Error).name === "TimeoutError") {
      throw new HttpError(504, "AI 응답이 너무 오래 걸려 중단했어요. 다시 시도해주세요.");
    }
    throw new HttpError(502, "AI 서버에 연결하지 못했어요. 잠시 후 다시 시도해주세요.");
  }

  const data = (await response.json().catch(() => null)) as
    | { choices?: { message?: { content?: string } }[]; error?: { message?: string } }
    | null;

  if (!response.ok) {
    console.error("[openai]", response.status, data?.error?.message ?? data);
    throw new HttpError(502, `AI 요청이 실패했어요. (OpenAI ${response.status})`);
  }

  const text = data?.choices?.[0]?.message?.content?.trim();
  if (!text) throw new HttpError(502, "AI가 빈 응답을 보냈어요. 다시 시도해주세요.");
  return text;
}

/** Parses a JSON reply, tolerating ```json fences around it. */
export function parseJson(text: string): unknown {
  try {
    return JSON.parse(text);
  } catch {
    return JSON.parse(text.replace(/```json|```/g, "").trim());
  }
}
