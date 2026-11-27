// Mirrors utils/userProfile.ts — keeps users/{uid} email/displayName in sync.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

Future<void> ensureUserProfile(User user) async {
  final ref = FirebaseFirestore.instance.collection('users').doc(user.uid);
  final snap = await ref.get();
  final email = user.email ?? '';
  final displayName = user.displayName ?? (email.isNotEmpty ? email.split('@').first : 'User');

  if (!snap.exists) {
    await ref.set({
      'email': email,
      'emailLower': email.toLowerCase(),
      'displayName': displayName,
      'createdAt': DateTime.now().millisecondsSinceEpoch,
    });
  } else {
    await ref.set(
      {'email': email, 'emailLower': email.toLowerCase(), 'displayName': displayName},
      SetOptions(merge: true),
    );
  }
}

/// Call once at startup. Returns the subscription so it can be cancelled.
Stream<User?> watchAuthAndSyncProfile() {
  return FirebaseAuth.instance.authStateChanges().map((user) {
    if (user != null) {
      ensureUserProfile(user).catchError((e) => debugPrint('ensureUserProfile failed: $e'));
    }
    return user;
  });
}
