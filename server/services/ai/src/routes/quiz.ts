// POST /api/generate-quiz
// body:  { noteText, aiSummary, subject, difficulty: "easy"|"medium"|"hard", type: "mcq" }
// reply: { questions: [{ question, options: string[4], answerIndex: 0..3, explanation }] }
import { envFlag, envInt, HttpError, rateLimit, requireUser } from "@orbit/common";
import type { FastifyInstance } from "fastify";

import { mockQuiz } from "../mock.js";
import { chat, parseJson } from "../openai.js";
import { QUIZ_QUESTION_COUNT, quizPrompt, type Difficulty } from "../prompts.js";

const DAY_SECONDS = 24 * 60 * 60;
const DIFFICULTIES: Difficulty[] = ["easy", "medium", "hard"];

export interface QuizQuestion {
  question: string;
  options: string[];
  answerIndex: number;
  explanation: string;
}

interface QuizBody {
  noteText?: unknown;
  aiSummary?: unknown;
  subject?: unknown;
  difficulty?: unknown;
  type?: unknown;
}

const text = (value: unknown, fallback = "") => (typeof value === "string" ? value : fallback);

/** Keeps only well-formed 4-choice questions. */
function validQuestions(parsed: unknown): QuizQuestion[] {
  const root = parsed as { questions?: unknown; quiz?: unknown } | unknown[];
  const list = Array.isArray(root) ? root : (root?.questions ?? root?.quiz ?? []);
  if (!Array.isArray(list)) return [];

  return list.flatMap((item): QuizQuestion[] => {
    const q = item as Partial<QuizQuestion>;
    const ok =
      typeof q?.question === "string" &&
      typeof q.explanation === "string" &&
      Array.isArray(q.options) &&
      q.options.length === 4 &&
      q.options.every((option) => typeof option === "string" && option.trim()) &&
      Number.isInteger(q.answerIndex) &&
      q.answerIndex! >= 0 &&
      q.answerIndex! < 4;
    return ok ? [q as QuizQuestion] : [];
  });
}

/** Shuffles the options so the right answer isn't always in the same place. */
function shuffleOptions(q: QuizQuestion): QuizQuestion {
  const order = [0, 1, 2, 3];
  for (let i = order.length - 1; i > 0; i--) {
    const j = Math.floor(Math.random() * (i + 1));
    [order[i], order[j]] = [order[j]!, order[i]!];
  }
  return {
    ...q,
    options: order.map((i) => q.options[i]!),
    answerIndex: order.indexOf(q.answerIndex),
  };
}

export async function quizRoutes(app: FastifyInstance) {
  app.post<{ Body: QuizBody }>("/api/generate-quiz", async (req) => {
    const body = req.body ?? {};
    const noteText = text(body.noteText);
    const aiSummary = text(body.aiSummary);
    const subject = text(body.subject, "기타").slice(0, 50) || "기타";
    const difficulty = DIFFICULTIES.includes(body.difficulty as Difficulty)
      ? (body.difficulty as Difficulty)
      : "medium";

    if (!noteText.trim() && !aiSummary.trim()) {
      throw new HttpError(400, "노트와 AI 요약이 모두 비어있어요. 퀴즈를 생성할 수 없습니다.");
    }

    const uid = await requireUser(req);
    await rateLimit(
      `quiz:${uid}`,
      envInt("AI_DAILY_LIMIT_QUIZ", 40),
      DAY_SECONDS,
      "오늘 AI 퀴즈 한도를 모두 썼어요. 내일 다시 시도해 주세요.",
    );

    if (envFlag("AI_MOCK")) return { questions: mockQuiz(QUIZ_QUESTION_COUNT) };

    const reply = await chat({
      content: quizPrompt(noteText, aiSummary, subject, difficulty),
      maxTokens: 6000,
      reasoningEffort: difficulty === "hard" ? "medium" : "low",
      json: true,
    });

    let questions: QuizQuestion[];
    try {
      questions = validQuestions(parseJson(reply)).map(shuffleOptions);
    } catch {
      questions = [];
    }
    if (questions.length === 0) {
      req.log.warn({ uid, reply: reply.slice(0, 300) }, "quiz reply had no valid questions");
      throw new HttpError(502, "퀴즈 형식이 올바르지 않습니다. 다시 시도해주세요.");
    }

    req.log.info({ uid, difficulty, count: questions.length }, "quiz created");
    return { questions };
  });
}
