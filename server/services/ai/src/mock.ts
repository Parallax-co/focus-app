// AI_MOCK=true: canned answers instead of calling OpenAI, so the app can be
// tested end to end with no API key and no cost.
import type { QuizQuestion } from "./routes/quiz.js";

export function mockSummary(noteText: string, photoCount: number): string {
  const preview = noteText.trim().slice(0, 40) || "(노트 없음)";
  return `📚 주요 주제
- [테스트 모드] 실제 AI가 아닌 예시 요약이에요
- 노트 앞부분: ${preview}

💡 핵심 개념
- 사진 ${photoCount}장을 받았어요
- AI_MOCK=false 로 바꾸고 OPENAI_API_KEY 를 넣으면 진짜 요약이 나와요

❓ 복습 질문
1. 서버가 잘 연결됐나요?
2. 다음엔 무엇을 공부할까요?`;
}

export function mockQuiz(count: number): QuizQuestion[] {
  return Array.from({ length: count }, (_, i) => ({
    question: `[테스트 모드] 예시 문제 ${i + 1}: 정답은 몇 번일까요?`,
    options: ["첫 번째", "두 번째", "세 번째", "네 번째"],
    answerIndex: i % 4,
    explanation: "테스트용 문제예요. AI_MOCK=false 로 바꾸면 노트로 만든 진짜 문제가 나와요.",
  }));
}
