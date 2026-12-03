// Shared date/stat helpers (startOfDay, streaks, week maths).
import 'storage.dart';

const int dayMs = 86400000;

int startOfDay(int ts) {
  final date = DateTime.fromMillisecondsSinceEpoch(ts);
  return DateTime(date.year, date.month, date.day).millisecondsSinceEpoch;
}

/// Monday 00:00 of the week containing [date].
DateTime weekMonday(DateTime date) {
  final diff = (date.weekday + 6) % 7; // weekday: Mon=1..Sun=7
  final day = DateTime(date.year, date.month, date.day);
  return DateTime(day.year, day.month, day.day - diff);
}

Map<int, int> dailyTotals(List<Session> sessions) {
  final msByDay = <int, int>{};
  for (final session in sessions) {
    final key = startOfDay(session.startTime);
    msByDay[key] = (msByDay[key] ?? 0) + session.durationMs;
  }
  return msByDay;
}

/// Consecutive days with any study time, ending today. Today hasn't ended
/// yet, so until you study today the streak still counts up to yesterday
/// (studied yesterday, not yet today → 1, not 0).
int streakFrom(Map<int, int> daily) {
  var streak = 0;
  var day = startOfDay(DateTime.now().millisecondsSinceEpoch);
  if (!daily.containsKey(day)) day = _prevDay(day);
  while (daily.containsKey(day)) {
    streak++;
    day = _prevDay(day);
  }
  return streak;
}

/// Previous calendar day's start (DST-safe, unlike subtracting 86400000).
int _prevDay(int dayStart) {
  final date = DateTime.fromMillisecondsSinceEpoch(dayStart);
  return DateTime(date.year, date.month, date.day - 1).millisecondsSinceEpoch;
}

int prevDay(int dayStart) => _prevDay(dayStart);

int addDays(int dayStart, int days) {
  final date = DateTime.fromMillisecondsSinceEpoch(dayStart);
  return DateTime(
    date.year,
    date.month,
    date.day + days,
  ).millisecondsSinceEpoch;
}
