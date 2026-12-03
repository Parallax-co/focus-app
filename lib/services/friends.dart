// Mirrors utils/friends.ts — users/{uid}/friends/{otherUid}, written on both sides.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class FriendDoc {
  final String uid;
  final String status; // "pending" | "accepted"
  final String direction; // "sent" | "received"
  final int since;
  final String? displayName;
  final String? email;
  const FriendDoc({
    required this.uid,
    required this.status,
    required this.direction,
    required this.since,
    this.displayName,
    this.email,
  });

  factory FriendDoc.fromMap(Map<String, dynamic> d) => FriendDoc(
    uid: d['uid'] as String? ?? '',
    status: d['status'] as String? ?? 'pending',
    direction: d['direction'] as String? ?? 'sent',
    since: (d['since'] as num?)?.toInt() ?? 0,
    displayName: d['displayName'] as String?,
    email: d['email'] as String?,
  );
}

class UserSearchResult {
  final String uid;
  final String email;
  final String displayName;
  const UserSearchResult({
    required this.uid,
    required this.email,
    required this.displayName,
  });
}

FirebaseFirestore get _db => FirebaseFirestore.instance;

/// Waits for Firebase Auth to resolve the persisted session.
Future<String> _requireUid() async {
  final current = FirebaseAuth.instance.currentUser;
  if (current != null) return current.uid;
  final user = await FirebaseAuth.instance.authStateChanges().first;
  if (user == null) throw Exception('Not logged in');
  return user.uid;
}

Future<UserSearchResult?> searchUserByEmail(String email) async {
  final clean = email.trim().toLowerCase();
  if (clean.isEmpty) return null;
  final myUid = await _requireUid();

  final snap = await _db
      .collection('users')
      .where('emailLower', isEqualTo: clean)
      .limit(1)
      .get();
  if (snap.docs.isEmpty) return null;
  final doc = snap.docs.first;
  if (doc.id == myUid) return null; // can't friend yourself
  final data = doc.data();
  return UserSearchResult(
    uid: doc.id,
    email: data['email'] as String? ?? '',
    displayName: data['displayName'] as String? ?? 'User',
  );
}

Future<void> sendFriendRequest(
  String targetUid,
  String targetDisplayName,
  String targetEmail,
) async {
  final myUid = await _requireUid();
  if (myUid == targetUid) return;

  final me = (await _db.collection('users').doc(myUid).get()).data();
  final myDisplayName = me?['displayName'] as String? ?? 'User';
  final myEmail = me?['email'] as String? ?? '';
  final now = DateTime.now().millisecondsSinceEpoch;

  await _db
      .collection('users')
      .doc(myUid)
      .collection('friends')
      .doc(targetUid)
      .set({
        'uid': targetUid,
        'status': 'pending',
        'direction': 'sent',
        'since': now,
        'displayName': targetDisplayName,
        'email': targetEmail,
      });
  await _db
      .collection('users')
      .doc(targetUid)
      .collection('friends')
      .doc(myUid)
      .set({
        'uid': myUid,
        'status': 'pending',
        'direction': 'received',
        'since': now,
        'displayName': myDisplayName,
        'email': myEmail,
      });
}

Future<void> acceptFriendRequest(String otherUid) async {
  final myUid = await _requireUid();
  await _db
      .collection('users')
      .doc(myUid)
      .collection('friends')
      .doc(otherUid)
      .set({'status': 'accepted'}, SetOptions(merge: true));
  await _db
      .collection('users')
      .doc(otherUid)
      .collection('friends')
      .doc(myUid)
      .set({'status': 'accepted'}, SetOptions(merge: true));
}

Future<void> removeFriend(String otherUid) async {
  final myUid = await _requireUid();
  await _db
      .collection('users')
      .doc(myUid)
      .collection('friends')
      .doc(otherUid)
      .delete();
  await _db
      .collection('users')
      .doc(otherUid)
      .collection('friends')
      .doc(myUid)
      .delete();
}

Future<List<FriendDoc>> getMyFriends() async {
  final myUid = await _requireUid();
  final snap = await _db
      .collection('users')
      .doc(myUid)
      .collection('friends')
      .get();
  return snap.docs.map((d) => FriendDoc.fromMap(d.data())).toList();
}
