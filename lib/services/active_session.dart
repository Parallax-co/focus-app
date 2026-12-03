// Persists the running focus session so it can be restored after the app is
// closed (mirrors the "monotask_active_focus_session_v1" AsyncStorage key).
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'storage.dart';

const _key = 'monotask_active_focus_session_v1';
const maxRestoreMs = 24 * 60 * 60 * 1000;

enum FocusMode { stopwatch, timer }

class ActiveFocusSession {
  final String sessionId;
  final int startTime;
  final FocusMode mode;
  final int? targetMs;
  final LearningContract? contract;

  /// Face mask for the timelapse (FaceMask.name); the camera always records.
  final String faceMask;
  const ActiveFocusSession({
    required this.sessionId,
    required this.startTime,
    this.mode = FocusMode.stopwatch,
    this.targetMs,
    this.contract,
    this.faceMask = 'none',
  });

  bool get isValid {
    final now = DateTime.now().millisecondsSinceEpoch;
    return startTime > 0 && now >= startTime && now - startTime < maxRestoreMs;
  }

  Map<String, dynamic> toJson() => {
    'sessionId': sessionId,
    'startTime': startTime,
    'mode': mode.name,
    if (mode == FocusMode.timer && targetMs != null) 'targetMs': targetMs,
    if (contract != null) 'contract': contract!.toMap(),
    'faceMask': faceMask,
  };
}

Future<ActiveFocusSession?> readActiveSession() async {
  final prefs = await SharedPreferences.getInstance();
  final raw = prefs.getString(_key);
  if (raw == null) return null;
  try {
    final saved = jsonDecode(raw);
    if (saved is! Map ||
        saved['sessionId'] is! String ||
        saved['startTime'] is! num) {
      return null;
    }
    final mode = saved['mode'] == 'timer'
        ? FocusMode.timer
        : FocusMode.stopwatch;
    final savedTarget = saved['targetMs'];
    final targetMs =
        mode == FocusMode.timer && savedTarget is num && savedTarget > 0
        ? savedTarget.toInt()
        : null;
    return ActiveFocusSession(
      sessionId: saved['sessionId'] as String,
      startTime: (saved['startTime'] as num).toInt(),
      mode: mode,
      targetMs: targetMs,
      contract: saved['contract'] is Map
          ? LearningContract.fromMap(
              Map<String, dynamic>.from(saved['contract'] as Map),
            )
          : null,
      faceMask: saved['faceMask'] is String
          ? saved['faceMask'] as String
          : 'none',
    );
  } catch (_) {
    return null;
  }
}

Future<void> writeActiveSession(ActiveFocusSession s) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString(_key, jsonEncode(s.toJson()));
}

Future<void> clearActiveSession() async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.remove(_key);
}
