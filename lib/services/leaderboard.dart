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
  final displayName = user.displayName ?? user.email?.split('@').first ?? 'User';

  await FirebaseFirestore.instance.collection('leaderboard').doc(user.uid).set({
    'uid': user.uid,
    'displayName': displayName,
    'weeklyMs': weeklyMs,
    'streak': streak,
    'updatedAt': DateTime.now().millisecondsSinceEpoch,
  });
}

Future<List<LeaderboardEntry>> getLeaderboard() async {
  final snap = await FirebaseFirestore.instance.collection('leaderboard').get();
  return snap.docs.map((d) => LeaderboardEntry.fromMap(d.data())).toList();
}
