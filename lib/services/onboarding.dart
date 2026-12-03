// Remembers whether this phone has already seen the first-launch onboarding.
import 'package:shared_preferences/shared_preferences.dart';

const _onboardingDoneKey = 'orbit_onboarding_done_v1';

/// True once the user has finished (or skipped) the onboarding.
Future<bool> hasSeenOnboarding() async {
  final prefs = await SharedPreferences.getInstance();
  return prefs.getBool(_onboardingDoneKey) ?? false;
}

Future<void> markOnboardingSeen() async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setBool(_onboardingDoneKey, true);
}
