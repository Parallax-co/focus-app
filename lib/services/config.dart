/// Base URL of the Vercel deployment that hosts the /api routes
/// (generate-quiz, request-password-reset, summarize).
/// Override with --dart-define=API_BASE_URL=https://...
const String apiBaseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'https://monotask-lock-in.vercel.app',
);
