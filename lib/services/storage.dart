// Firestore persistence for study sessions and quiz attempts.
// Mirrors utils/storage.ts: users/{uid}/sessions and users/{uid}/quizAttempts.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

class Session {
  final String id;
  final int startTime; // epoch ms
  final int durationMs;
  final String? subject;
  final String? noteText;
  final String? aiSummary;
  final String? photoUri; // legacy single photo
  final List<String> photoUris;
  final bool isPublic;
  final int? createdAt;
  final int? updatedAt;
  final LearningContract? contract;

  const Session({
    required this.id,
    required this.startTime,
    required this.durationMs,
    this.subject,
    this.noteText,
    this.aiSummary,
    this.photoUri,
    this.photoUris = const [],
    this.isPublic = false,
    this.createdAt,
    this.updatedAt,
    this.contract,
  });

  int get endTime => startTime + durationMs;

  /// All photos, falling back to the legacy single-photo field.
  List<String> get allPhotos {
    if (photoUris.isNotEmpty) return photoUris;
    if (photoUri != null && photoUri!.isNotEmpty) return [photoUri!];
    return const [];
  }

  DateTime get start => DateTime.fromMillisecondsSinceEpoch(startTime);

  factory Session.fromMap(String id, Map<String, dynamic> d) => Session(
    id: id,
    startTime: _asInt(d['startTime']),
    durationMs: _asInt(d['durationMs']),
    subject: d['subject'] as String?,
    noteText: d['noteText'] as String?,
    aiSummary: d['aiSummary'] as String?,
    photoUri: d['photoUri'] as String?,
    photoUris:
        (d['photoUris'] as List?)?.whereType<String>().toList() ?? const [],
    isPublic: d['isPublic'] == true,
    createdAt: d['createdAt'] == null ? null : _asInt(d['createdAt']),
    updatedAt: d['updatedAt'] == null ? null : _asInt(d['updatedAt']),
    contract: d['contract'] is Map
        ? LearningContract.fromMap(
            Map<String, dynamic>.from(d['contract'] as Map),
          )
        : null,
  );
}

/// 학습 계약: what the student commits to before a session, and how it went.
class LearningContract {
  final String objective;
  final String? subject;
  final int? targetCount; // e.g. 20 (문제)
  final String? unit; // e.g. '문제', '페이지'
  final int? estimatedMs;
  // Filled in after the session.
  final int? completedCount;
  final int? fulfillment; // 0..100, self-reported
  final int? focusRating; // 1..5, self-reported

  const LearningContract({
    required this.objective,
    this.subject,
    this.targetCount,
    this.unit,
    this.estimatedMs,
    this.completedCount,
    this.fulfillment,
    this.focusRating,
  });

  bool get evaluated => fulfillment != null;
  bool get fulfilled => (fulfillment ?? 0) >= 100;

  LearningContract evaluate({
    int? completedCount,
    required int fulfillment,
    int? focusRating,
  }) => LearningContract(
    objective: objective,
    subject: subject,
    targetCount: targetCount,
    unit: unit,
    estimatedMs: estimatedMs,
    completedCount: completedCount,
    fulfillment: fulfillment.clamp(0, 100),
    focusRating: focusRating,
  );

  Map<String, dynamic> toMap() => {
    'objective': objective,
    if (subject != null && subject!.isNotEmpty) 'subject': subject,
    if (targetCount != null) 'targetCount': targetCount,
    if (unit != null) 'unit': unit,
    if (estimatedMs != null) 'estimatedMs': estimatedMs,
    if (completedCount != null) 'completedCount': completedCount,
    if (fulfillment != null) 'fulfillment': fulfillment,
    if (focusRating != null) 'focusRating': focusRating,
  };

  factory LearningContract.fromMap(Map<String, dynamic> d) {
    int? n(String k) => d[k] == null ? null : _asInt(d[k]);
    return LearningContract(
      objective: d['objective'] as String? ?? '',
      subject: d['subject'] as String?,
      targetCount: n('targetCount'),
      unit: d['unit'] as String?,
      estimatedMs: n('estimatedMs'),
      completedCount: n('completedCount'),
      fulfillment: n('fulfillment'),
      focusRating: n('focusRating'),
    );
  }
}

int _asInt(dynamic v) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  if (v is String) {
    return DateTime.tryParse(v)?.millisecondsSinceEpoch ?? int.tryParse(v) ?? 0;
  }
  if (v is Timestamp) return v.millisecondsSinceEpoch;
  return 0;
}

class QuizAttemptQuestion {
  final String question;
  final List<String> options; // empty for old O/X attempts
  final String answer; // option index ("0".."3"), or "O"/"X" for old attempts
  final String explanation;
  final String userAnswer; // same format as [answer]; "" = no answer
  const QuizAttemptQuestion({
    required this.question,
    this.options = const [],
    required this.answer,
    required this.explanation,
    required this.userAnswer,
  });

  Map<String, dynamic> toMap() => {
    'question': question,
    if (options.isNotEmpty) 'options': options,
    'answer': answer,
    'explanation': explanation,
    'userAnswer': userAnswer,
  };

  factory QuizAttemptQuestion.fromMap(Map<String, dynamic> d) =>
      QuizAttemptQuestion(
        question: d['question'] as String? ?? '',
        options:
            (d['options'] as List?)?.whereType<String>().toList() ?? const [],
        answer: d['answer'] as String? ?? '',
        explanation: d['explanation'] as String? ?? '',
        userAnswer: d['userAnswer'] as String? ?? '',
      );
}

class QuizAttempt {
  final String id;
  final String sessionId;
  final String subject;
  final int score;
  final int total;
  final int percentage;
  final int takenAt;
  final List<QuizAttemptQuestion> questions;
  final String difficulty;
  final int timerSeconds;

  const QuizAttempt({
    required this.id,
    required this.sessionId,
    required this.subject,
    required this.score,
    required this.total,
    required this.percentage,
    required this.takenAt,
    this.questions = const [],
    this.difficulty = 'medium',
    this.timerSeconds = 0,
  });

  factory QuizAttempt.fromMap(String id, Map<String, dynamic> d) => QuizAttempt(
    id: id,
    sessionId: d['sessionId'] as String? ?? '',
    subject: d['subject'] as String? ?? '기타',
    score: _asInt(d['score']),
    total: _asInt(d['total']),
    percentage: _asInt(d['percentage']),
    takenAt: _asInt(d['takenAt']),
    questions:
        (d['questions'] as List?)
            ?.whereType<Map>()
            .map(
              (m) => QuizAttemptQuestion.fromMap(Map<String, dynamic>.from(m)),
            )
            .toList() ??
        const [],
    difficulty: d['difficulty'] as String? ?? 'medium',
    timerSeconds: _asInt(d['timerSeconds']),
  );
}

FirebaseFirestore get _db => FirebaseFirestore.instance;
String? get _uid => FirebaseAuth.instance.currentUser?.uid;

// ─── Sessions ────────────────────────────────────────────────────────────

/// Upserts a session (merge). Fields left null keep their defaults, matching
/// the RN saveSession, which always writes every field.
Future<void> saveSession({
  required String id,
  required int startTime,
  required int durationMs,
  String? subject,
  String? noteText,
  String? aiSummary,
  String? photoUri,
  List<String>? photoUris,
  bool? isPublic,
  int? createdAt,
  LearningContract? contract,
}) async {
  final uid = _uid;
  if (uid == null) {
    debugPrint('save stopped: no logged-in user');
    return;
  }
  final now = DateTime.now().millisecondsSinceEpoch;
  final data = <String, dynamic>{
    'startTime': startTime,
    'durationMs': durationMs,
    'subject': subject ?? '기타',
    'noteText': noteText ?? '',
    'aiSummary': aiSummary ?? '',
    'photoUri': photoUri ?? '',
    'photoUris': photoUris ?? <String>[],
    'createdAt': createdAt ?? now,
    'updatedAt': now,
  };
  if (isPublic != null) data['isPublic'] = isPublic;
  if (contract != null) data['contract'] = contract.toMap();
  try {
    await _db
        .collection('users')
        .doc(uid)
        .collection('sessions')
        .doc(id)
        .set(data, SetOptions(merge: true));
  } catch (e) {
    debugPrint('saveSession error: $e');
  }
}

/// Writes only the session's learning contract (keeps every other field).
Future<void> saveContract(String sessionId, LearningContract contract) async {
  final uid = _uid;
  if (uid == null) return;
  try {
    await _db
        .collection('users')
        .doc(uid)
        .collection('sessions')
        .doc(sessionId)
        .set({
          'contract': contract.toMap(),
          'updatedAt': DateTime.now().millisecondsSinceEpoch,
        }, SetOptions(merge: true));
  } catch (e) {
    debugPrint('saveContract error: $e');
  }
}

Future<List<Session>> getSessions() async {
  final uid = _uid;
  if (uid == null) return [];
  try {
    final snap = await _db
        .collection('users')
        .doc(uid)
        .collection('sessions')
        .orderBy('startTime', descending: true)
        .get();
    return snap.docs.map((d) => Session.fromMap(d.id, d.data())).toList();
  } catch (e) {
    debugPrint('getSessions error: $e');
    return [];
  }
}

Future<void> deleteSession(String sessionId) async {
  final uid = _uid;
  if (uid == null) return;
  try {
    await _db
        .collection('users')
        .doc(uid)
        .collection('sessions')
        .doc(sessionId)
        .delete();
  } catch (e) {
    debugPrint('deleteSession error: $e');
  }
}

// ─── Quiz attempts ───────────────────────────────────────────────────────

Future<void> saveQuizAttempt(QuizAttempt a) async {
  final uid = _uid;
  if (uid == null) return;
  try {
    await _db
        .collection('users')
        .doc(uid)
        .collection('quizAttempts')
        .doc(a.id)
        .set({
          'sessionId': a.sessionId,
          'subject': a.subject,
          'score': a.score,
          'total': a.total,
          'percentage': a.percentage,
          'takenAt': a.takenAt,
          'questions': a.questions.map((q) => q.toMap()).toList(),
          'difficulty': a.difficulty,
          'timerSeconds': a.timerSeconds,
        });
  } catch (e) {
    debugPrint('saveQuizAttempt error: $e');
  }
}

Future<List<QuizAttempt>> getQuizAttempts() async {
  final uid = _uid;
  if (uid == null) return [];
  try {
    final snap = await _db
        .collection('users')
        .doc(uid)
        .collection('quizAttempts')
        .orderBy('takenAt', descending: true)
        .get();
    return snap.docs.map((d) => QuizAttempt.fromMap(d.id, d.data())).toList();
  } catch (e) {
    debugPrint('getQuizAttempts error: $e');
    return [];
  }
}
