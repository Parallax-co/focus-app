// POST /api/summarize
// body:  { noteText: string, images: string[] }   (images = data URLs or https URLs)
// reply: { summary: string }
import { envFlag, envInt, rateLimit, requireUser } from "@orbit/common";
import type { FastifyInstance } from "fastify";

import { mockSummary } from "../mock.js";
import { chat, type ContentPart } from "../openai.js";
import { summaryPrompt } from "../prompts.js";

const MAX_IMAGES = 10;
const DAY_SECONDS = 24 * 60 * 60;
const EMPTY_SUMMARY =
  "노트나 사진이 없어 AI 요약을 만들지 않았어요. 다음 공부 때 짧은 메모나 사진을 남기면 더 좋은 요약을 받을 수 있어요.";

interface SummarizeBody {
  noteText?: unknown;
  images?: unknown;
  /** Older clients sent OpenAI-style blocks: { type: "image_url", image_url: { url } }. */
  imageBlocks?: unknown;
}

function isImageUrl(value: unknown): value is string {
  return (
    typeof value === "string" &&
    (value.startsWith("data:image/") || value.startsWith("https://"))
  );
}

function collectImages(body: SummarizeBody): string[] {
  const fromImages = Array.isArray(body.images) ? body.images.filter(isImageUrl) : [];
  const fromBlocks = Array.isArray(body.imageBlocks)
    ? body.imageBlocks
        .map((block) => (block as { image_url?: { url?: unknown } })?.image_url?.url)
        .filter(isImageUrl)
    : [];
  return [...fromImages, ...fromBlocks].slice(0, MAX_IMAGES);
}

export async function summarizeRoutes(app: FastifyInstance) {
  app.post<{ Body: SummarizeBody }>("/api/summarize", async (req) => {
    const body = req.body ?? {};
    const noteText = typeof body.noteText === "string" ? body.noteText : "";
    const images = collectImages(body);

    // Nothing to summarise: answer without spending an AI call.
    if (!noteText.trim() && images.length === 0) return { summary: EMPTY_SUMMARY };

    const uid = await requireUser(req);
    await rateLimit(
      `summary:${uid}`,
      envInt("AI_DAILY_LIMIT_SUMMARY", 40),
      DAY_SECONDS,
      "오늘 AI 요약 한도를 모두 썼어요. 내일 다시 시도해 주세요.",
    );

    if (envFlag("AI_MOCK")) return { summary: mockSummary(noteText, images.length) };

    const content: ContentPart[] = [
      { type: "text", text: summaryPrompt(noteText, images.length) },
      ...images.map((url) => ({ type: "image_url" as const, image_url: { url, detail: "high" as const } })),
    ];
    const summary = await chat({ content, maxTokens: 4000, reasoningEffort: "low" });

    req.log.info({ uid, photos: images.length, chars: summary.length }, "summary created");
    return { summary };
  });
}
