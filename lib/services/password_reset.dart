import 'dart:convert';

import 'package:http/http.dart' as http;

import 'config.dart';

/// Calls the existing api/request-password-reset route (sends a Resend email).
Future<void> requestPasswordReset(String email) async {
  final res = await http.post(
    Uri.parse('$apiBaseUrl/api/request-password-reset'),
    headers: {'Content-Type': 'application/json'},
    body: jsonEncode({'email': email}),
  );
  if (res.statusCode < 200 || res.statusCode >= 300) {
    String? errorMessage;
    try {
      final body = jsonDecode(utf8.decode(res.bodyBytes));
      if (body is Map && body['error'] is String) {
        errorMessage = body['error'] as String;
      }
    } catch (_) {}
    throw Exception(errorMessage ?? '비밀번호 재설정 이메일을 보내지 못했습니다.');
  }
}
