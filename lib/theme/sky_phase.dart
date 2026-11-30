// The time of day the app's sky shows. With the "시간" screen mode the whole
// background (and light/dark) follows it: morning and day are light, evening
// and night dark.
//
// For screenshots, force a phase with --dart-define=SKY_PHASE=evening.
enum SkyPhase { morning, day, evening, night }

const _forcedPhase = String.fromEnvironment('SKY_PHASE');

SkyPhase skyPhaseAt(DateTime t) {
  for (final p in SkyPhase.values) {
    if (p.name == _forcedPhase) return p;
  }
  final h = t.hour;
  if (h >= 5 && h < 10) return SkyPhase.morning;
  if (h >= 10 && h < 17) return SkyPhase.day;
  if (h >= 17 && h < 20) return SkyPhase.evening;
  return SkyPhase.night;
}

extension SkyPhaseDark on SkyPhase {
  bool get isDark => this == SkyPhase.evening || this == SkyPhase.night;
}
