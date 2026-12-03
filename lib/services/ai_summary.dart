// AI study summary. The RN app called OpenAI directly from the client with an
// embedded key; this version calls the server route api/summarize.ts instead
// (added to the Vercel project alongside generate-quiz.ts), so no key ships
// in the app.
import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'config.dart';

Future<String> fetchAiSummary(
  String noteText,
  List<String> photoDataUrls,
) async {
  final hasPhotos = photoDataUrls.isNotEmpty;
  if (noteText.trim().isEmpty && !hasPhotos) {
    return '노트나 사진이 없어 AI 요약을 만들지 않았어요. 다음 공부 때 짧은 메모나 사진을 남기면 더 좋은 요약을 받을 수 있어요.';
  }

  http.Response response;
  try {
    response = await http
        .post(
          Uri.parse('$apiBaseUrl/api/summarize'),
          headers: await apiHeaders(),
          body: jsonEncode({'noteText': noteText, 'images': photoDataUrls}),
        )
        .timeout(const Duration(seconds: 65)); // server allows up to 60s
  } on TimeoutException {
    throw Exception('AI 요약 시간이 너무 오래 걸려 중단했어요. 다시 시도해주세요.');
  }

  checkApiLimits(response.statusCode);
  if (response.statusCode < 200 || response.statusCode >= 300) {
    throw Exception(
      'API Error ${response.statusCode}: ${utf8.decode(response.bodyBytes)}',
    );
  }
  final data = jsonDecode(utf8.decode(response.bodyBytes));
  final summary = (data is Map ? data['summary'] : null) as String?;
  return (summary == null || summary.trim().isEmpty)
      ? '요약을 생성할 수 없습니다.'
      : summary.trim();
}
