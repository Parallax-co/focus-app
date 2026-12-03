// Mirrors utils/userProfile.ts — keeps users/{uid} email/displayName in sync.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

Future<void> ensureUserProfile(User user) async {
  final ref = FirebaseFirestore.instance.collection('users').doc(user.uid);
  final snap = await ref.get();
  final email = user.email ?? '';
  final displayName =
      user.displayName ?? (email.isNotEmpty ? email.split('@').first : 'User');

  if (!snap.exists) {
    await ref.set({
      'email': email,
      'emailLower': email.toLowerCase(),
      'displayName': displayName,
      'createdAt': DateTime.now().millisecondsSinceEpoch,
    });
  } else {
    await ref.set({
      'email': email,
      'emailLower': email.toLowerCase(),
      'displayName': displayName,
    }, SetOptions(merge: true));
  }
}

/// Call once at startup. Returns the subscription so it can be cancelled.
Stream<User?> watchAuthAndSyncProfile() {
  return FirebaseAuth.instance.authStateChanges().map((user) {
    if (user != null) {
      ensureUserProfile(
        user,
      ).catchError((e) => debugPrint('ensureUserProfile failed: $e'));
    }
    return user;
  });
}

// ─── Daily goal (하루 목표) ──────────────────────────────────────────────────
// Stored on users/{uid}.dailyGoalMs; 3 hours until the person picks another.
// The streak only counts days that reach it.

const int defaultDailyGoalMs = 3 * 60 * 60 * 1000;

/// Current goal; screens listen to this so a change shows up everywhere.
final dailyGoalMs = ValueNotifier<int>(defaultDailyGoalMs);

Future<int> loadDailyGoal() async {
  final user = FirebaseAuth.instance.currentUser;
  if (user == null) return dailyGoalMs.value;
  try {
    final snap = await FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .get();
    final savedGoal = snap.data()?['dailyGoalMs'];
    if (savedGoal is int && savedGoal > 0) dailyGoalMs.value = savedGoal;
  } catch (e) {
    debugPrint('loadDailyGoal failed: $e');
  }
  return dailyGoalMs.value;
}

Future<void> saveDailyGoal(int ms) async {
  dailyGoalMs.value = ms;
  final user = FirebaseAuth.instance.currentUser;
  if (user == null) return;
  await FirebaseFirestore.instance.collection('users').doc(user.uid).set({
    'dailyGoalMs': ms,
  }, SetOptions(merge: true));
}

/// "3시간", "2시간 30분", "45분"
String goalLabel(int ms) {
  final totalMinutes = ms ~/ 60000;
  final hours = totalMinutes ~/ 60;
  final minutes = totalMinutes % 60;
  if (hours > 0 && minutes > 0) return '$hours시간 $minutes분';
  if (hours > 0) return '$hours시간';
  return '$minutes분';
}
