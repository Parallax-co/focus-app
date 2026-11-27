// Shared date/stat helpers (startOfDay, streaks, week maths).
import 'storage.dart';

const int dayMs = 86400000;

int startOfDay(int ts) {
  final d = DateTime.fromMillisecondsSinceEpoch(ts);
  return DateTime(d.year, d.month, d.day).millisecondsSinceEpoch;
}

/// Monday 00:00 of the week containing [date].
DateTime weekMonday(DateTime date) {
  final diff = (date.weekday + 6) % 7; // weekday: Mon=1..Sun=7
  final d = DateTime(date.year, date.month, date.day);
  return DateTime(d.year, d.month, d.day - diff);
}

Map<int, int> dailyTotals(List<Session> sessions) {
  final map = <int, int>{};
  for (final s in sessions) {
    final key = startOfDay(s.startTime);
    map[key] = (map[key] ?? 0) + s.durationMs;
  }
  return map;
}

/// Consecutive days ending today that have any study time.
int streakFrom(Map<int, int> daily) {
  var streak = 0;
  var check = startOfDay(DateTime.now().millisecondsSinceEpoch);
  while (daily.containsKey(check)) {
    streak++;
    check = _prevDay(check);
  }
  return streak;
}

/// Previous calendar day's start (DST-safe, unlike subtracting 86400000).
int _prevDay(int dayStart) {
  final d = DateTime.fromMillisecondsSinceEpoch(dayStart);
  return DateTime(d.year, d.month, d.day - 1).millisecondsSinceEpoch;
}

int prevDay(int dayStart) => _prevDay(dayStart);

int addDays(int dayStart, int days) {
  final d = DateTime.fromMillisecondsSinceEpoch(dayStart);
  return DateTime(d.year, d.month, d.day + days).millisecondsSinceEpoch;
}
