import 'package:firebase_auth/firebase_auth.dart';

/// Base URL of the Vercel deployment that hosts the /api routes
/// (generate-quiz, request-password-reset, summarize).
/// Override with --dart-define=API_BASE_URL=https://...
const String apiBaseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'https://monotask-lock-in.vercel.app',
);

/// JSON headers plus the signed-in user's Firebase ID token, so the Vercel
/// routes can refuse calls that don't come from a logged-in Orbit user.
Future<Map<String, String>> apiHeaders() async {
  final token = await FirebaseAuth.instance.currentUser?.getIdToken();
  return {
    'Content-Type': 'application/json',
    if (token != null) 'Authorization': 'Bearer $token',
  };
}

/// Friendly errors for the server's login check and daily AI limit.
void checkApiLimits(int status) {
  if (status == 401) throw Exception('로그인이 만료됐어요. 다시 로그인한 뒤 시도해 주세요.');
  if (status == 429) throw Exception('오늘 AI 사용 한도를 모두 썼어요. 내일 다시 시도해 주세요.');
}
