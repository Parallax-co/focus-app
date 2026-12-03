// 객관식 (multiple choice) quiz generation through the Vercel API route.
import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'config.dart';

enum Difficulty { easy, medium, hard }

class QuizQuestion {
  final String question;
  final List<String> options; // 4 choices (2 if the server still sends O/X)
  final String answer; // index of the correct option, as a string ("0".."3")
  final String explanation;
  const QuizQuestion({
    required this.question,
    required this.options,
    required this.answer,
    required this.explanation,
  });
}

Future<List<QuizQuestion>> generateQuiz(
  String noteText,
  String aiSummary, {
  String subject = '기타',
  Difficulty difficulty = Difficulty.medium,
}) async {
  if (noteText.trim().isEmpty && aiSummary.trim().isEmpty) {
    throw Exception('노트와 AI 요약이 모두 비어있어요. 퀴즈를 생성할 수 없습니다.');
  }

  http.Response response;
  try {
    response = await http
        .post(
          Uri.parse('$apiBaseUrl/api/generate-quiz'),
          headers: await apiHeaders(),
          body: jsonEncode({
            'noteText': noteText,
            'aiSummary': aiSummary,
            'subject': subject,
            'difficulty': difficulty.name,
            'type': 'mcq',
          }),
        )
        .timeout(const Duration(seconds: 65)); // server allows up to 60s
  } on TimeoutException {
    throw Exception('퀴즈 생성 시간이 너무 오래 걸렸어요. 다시 시도해주세요.');
  }

  checkApiLimits(response.statusCode);
  final data = jsonDecode(utf8.decode(response.bodyBytes));
  if (response.statusCode < 200 || response.statusCode >= 300) {
    final err = data is Map ? data['error'] : data;
    final message = err is String ? err : jsonEncode(err ?? data);
    throw Exception('API Error ${response.statusCode}: $message');
  }

  final raw = (data is Map ? data['questions'] : null) as List? ?? const [];
  final valid = <QuizQuestion>[];
  for (final q in raw) {
    if (q is! Map || q['question'] is! String || q['explanation'] is! String) {
      continue;
    }
    final options = q['options'];
    final idx = q['answerIndex'];
    if (options is List &&
        options.length >= 2 &&
        options.every((o) => o is String) &&
        idx is int &&
        idx >= 0 &&
        idx < options.length) {
      valid.add(
        QuizQuestion(
          question: q['question'] as String,
          options: options.cast<String>(),
          answer: '$idx',
          explanation: q['explanation'] as String,
        ),
      );
    } else if (q['answer'] == 'O' || q['answer'] == 'X') {
      // Older server deployment: still O/X. Show it as a two-choice question.
      valid.add(
        QuizQuestion(
          question: q['question'] as String,
          options: const ['O (맞다)', 'X (틀리다)'],
          answer: q['answer'] == 'O' ? '0' : '1',
          explanation: q['explanation'] as String,
        ),
      );
    }
  }
  if (valid.isEmpty) throw Exception('퀴즈 형식이 올바르지 않습니다. 다시 시도해주세요.');
  return valid;
}
