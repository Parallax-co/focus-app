// Mirrors utils/leaderboard.ts — one doc per user in "leaderboard".
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'stats.dart';
import 'storage.dart';

class LeaderboardEntry {
  final String uid;
  final String displayName;
  final int weeklyMs;
  final int streak;
  final int updatedAt;
  const LeaderboardEntry({
    required this.uid,
    required this.displayName,
    required this.weeklyMs,
    required this.streak,
    required this.updatedAt,
  });

  factory LeaderboardEntry.fromMap(Map<String, dynamic> d) => LeaderboardEntry(
    uid: d['uid'] as String? ?? '',
    displayName: d['displayName'] as String? ?? 'User',
    weeklyMs: (d['weeklyMs'] as num?)?.toInt() ?? 0,
    streak: (d['streak'] as num?)?.toInt() ?? 0,
    updatedAt: (d['updatedAt'] as num?)?.toInt() ?? 0,
  );
}

/// Recomputes this user's stats from their sessions and pushes them.
Future<void> syncMyLeaderboardEntry() async {
  final user = FirebaseAuth.instance.currentUser;
  if (user == null) return;

  final sessions = await getSessions();
  final daily = dailyTotals(sessions);
  final monday = weekMonday(DateTime.now()).millisecondsSinceEpoch;
  var weeklyMs = 0;
  daily.forEach((day, ms) {
    if (day >= monday) weeklyMs += ms;
  });
  final streak = streakFrom(daily);
  final today = startOfDay(DateTime.now().millisecondsSinceEpoch);
  final totalMs = sessions.fold<int>(0, (a, s) => a + s.durationMs);
  final lastStudyDay = daily.keys.fold<int>(0, (a, d) => d > a ? d : a);
  final displayName =
      user.displayName ?? user.email?.split('@').first ?? 'User';

  await FirebaseFirestore.instance.collection('leaderboard').doc(user.uid).set({
    'uid': user.uid,
    'displayName': displayName,
    'weeklyMs': weeklyMs,
    'streak': streak,
    // Totals for a friend's profile, so friends never need to read the
    // sessions themselves (they only get the ones marked public).
    'totalMs': totalMs,
    'studyDays': daily.length,
    'todayMs': daily[today] ?? 0,
    'todayStart': today,
    'lastStudyDay': lastStudyDay,
    'updatedAt': DateTime.now().millisecondsSinceEpoch,
  });
}

Future<List<LeaderboardEntry>> getLeaderboard() async {
  final snap = await FirebaseFirestore.instance.collection('leaderboard').get();
  return snap.docs.map((d) => LeaderboardEntry.fromMap(d.data())).toList();
}

/// A friend's headline numbers, from their leaderboard doc. Today's time and
/// the streak are zeroed when the doc is older than today/yesterday.
class FriendStats {
  final int streak;
  final int todayMs;
  final int studyDays;
  final int totalMs;
  const FriendStats({
    this.streak = 0,
    this.todayMs = 0,
    this.studyDays = 0,
    this.totalMs = 0,
  });
}

Future<FriendStats?> getFriendStats(String uid) async {
  final doc = await FirebaseFirestore.instance
      .collection('leaderboard')
      .doc(uid)
      .get();
  final data = doc.data();
  if (data == null || data['totalMs'] == null) return null;

  /// Reads a number field, or 0 if it's missing.
  int numberField(String key) => (data[key] as num?)?.toInt() ?? 0;

  final today = startOfDay(DateTime.now().millisecondsSinceEpoch);
  // The saved streak only still counts if they studied yesterday or today.
  final streakStillGoing = numberField('lastStudyDay') >= prevDay(today);
  // The saved "today" total is only for today if it was saved today.
  final savedToday = numberField('todayStart') == today;
  return FriendStats(
    streak: streakStillGoing ? numberField('streak') : 0,
    todayMs: savedToday ? numberField('todayMs') : 0,
    studyDays: numberField('studyDays'),
    totalMs: numberField('totalMs'),
  );
}
