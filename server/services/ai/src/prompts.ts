// Every prompt the AI service sends, in one place so they are easy to tune.

export type Difficulty = "easy" | "medium" | "hard";

export const QUIZ_QUESTION_COUNT = 10;

export function summaryPrompt(noteText: string, photoCount: number): string {
  const note = noteText.trim();

  if (photoCount > 0) {
    return `당신은 학습 도우미입니다. 학생이 공부 세션을 마쳤고, ${photoCount}장의 사진과 노트를 첨부했습니다.

먼저 모든 사진을 순서대로 자세히 보고 거기에 적힌 글씨, 다이어그램, 표, 공식 등 모든 내용을 읽어내세요. 손글씨여도 최선을 다해 읽으세요. 여러 사진이 있다면 사진들이 연관된 내용일 수도 있다는 점을 고려하세요.

${note ? `학생이 추가로 작성한 노트:\n"""\n${note}\n"""` : "학생이 작성한 노트는 없습니다."}

사진에서 읽어낸 모든 내용과 노트를 종합해서 학습 요약을 한국어로 작성해주세요. 사진의 내용이 중심이 되어야 합니다.

형식:

📚 주요 주제
- 사진과 노트에서 다룬 핵심 주제 2~3개

💡 핵심 개념 / 내용
- 사진에 적힌 중요한 개념, 정의, 공식, 예시를 구체적으로 정리 (3~6개)

❓ 복습 질문
1. 사진의 내용을 활용한 자기 테스트 질문 2~3개

만약 일부 사진을 읽을 수 없거나 글씨를 알아볼 수 없다면, 솔직하게 그렇게 말해주세요.`;
  }

  return `당신은 학습 도우미입니다.

학생 노트:
"""
${note}
"""

이 노트를 바탕으로 간결하고 구조화된 학습 요약을 한국어로 작성해주세요.

형식:

📚 주요 주제
- 핵심 주제 2~3개

💡 핵심 개념
- 중요한 개념 / 정의 / 공식 2~3개

❓ 복습 질문
1. 자기 테스트 질문 2개`;
}

const DIFFICULTY_INSTRUCTIONS: Record<Difficulty, string> = {
  easy: `난이도: 쉬움
- 노트의 핵심 사실을 직접 묻는 문제로 구성하세요
- 명확한 정의나 분명한 사실을 다루세요
- 오답 보기는 정답과 확실히 구분되게 만드세요
- 노트를 한 번 읽은 사람이면 대부분 풀 수 있어야 합니다`,
  medium: `난이도: 보통
- 노트 내용을 응용하거나 추론해야 풀 수 있는 문제를 섞으세요
- 절반 정도는 직접적인 사실, 절반 정도는 개념 응용으로 구성하세요
- 오답 보기 중 1~2개는 헷갈릴 만하게 만드세요
- 노트를 잘 이해한 사람이 풀 수 있는 수준이어야 합니다`,
  hard: `난이도: 어려움
- 깊은 이해와 비판적 사고가 필요한 문제 위주로 구성하세요
- 흔히 오해하기 쉬운 개념이나 미묘한 차이를 묻는 문제를 만드세요
- 오답 보기는 모두 그럴듯하게, 부분적으로만 맞는 보기도 포함하세요
- 노트를 완벽히 이해한 사람만 풀 수 있는 수준이어야 합니다`,
};

export function quizPrompt(
  noteText: string,
  aiSummary: string,
  subject: string,
  difficulty: Difficulty,
): string {
  return `당신은 한국어 학습 도우미입니다. 학생의 공부 노트와 AI 요약을 바탕으로 4지선다 객관식 퀴즈 ${QUIZ_QUESTION_COUNT}개를 만들어주세요.

과목: ${subject}

학생 노트:
"""
${noteText.trim() || "(노트 없음)"}
"""

AI 요약:
"""
${aiSummary.trim() || "(요약 없음)"}
"""

${DIFFICULTY_INSTRUCTIONS[difficulty]}

기본 요구사항:
- 정확히 ${QUIZ_QUESTION_COUNT}개의 문제를 만드세요
- 각 문제는 보기 4개 중 정답이 정확히 1개여야 합니다
- 노트와 요약에 있는 내용만으로 풀 수 있어야 합니다
- 각 문제마다 정답인 이유를 짧게 해설하세요
- 한국어로 작성하세요

응답은 다른 텍스트 없이 오직 아래 JSON 객체 형식으로만 작성하세요.
answerIndex는 options 배열에서 정답의 위치(0~3)입니다.

{
  "questions": [
    {
      "question": "문제 내용",
      "options": ["보기1", "보기2", "보기3", "보기4"],
      "answerIndex": 0,
      "explanation": "해설 내용"
    }
  ]
}`;
}
