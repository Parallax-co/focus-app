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
    final p = jsonDecode(raw);
    if (p is! Map || p['sessionId'] is! String || p['startTime'] is! num) return null;
    final mode = p['mode'] == 'timer' ? FocusMode.timer : FocusMode.stopwatch;
    final t = p['targetMs'];
    final targetMs = mode == FocusMode.timer && t is num && t > 0 ? t.toInt() : null;
    return ActiveFocusSession(
      sessionId: p['sessionId'] as String,
      startTime: (p['startTime'] as num).toInt(),
      mode: mode,
      targetMs: targetMs,
      contract: p['contract'] is Map
          ? LearningContract.fromMap(Map<String, dynamic>.from(p['contract'] as Map))
          : null,
      faceMask: p['faceMask'] is String ? p['faceMask'] as String : 'none',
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
