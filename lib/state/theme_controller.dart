// Time-of-day/light/dark/system mode preference (the colour theme itself is fixed),
// loaded from and saved to users/{uid} in Firestore.
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../theme/sky_phase.dart';
import '../theme/themes.dart';

class ThemeController extends ChangeNotifier with WidgetsBindingObserver {
  ThemeModePref _themeMode = defaultThemeMode;
  Brightness _system = WidgetsBinding.instance.platformDispatcher.platformBrightness;
  bool loading = true;
  StreamSubscription<User?>? _authSub;
  SkyPhase _clockPhase = skyPhaseAt(DateTime.now());
  Timer? _clock;

  ThemeController() {
    WidgetsBinding.instance.addObserver(this);
    _authSub = FirebaseAuth.instance.authStateChanges().listen(_onAuth);
    // Phases turn over on the hour; checking each minute is plenty.
    _clock = Timer.periodic(const Duration(minutes: 1), (_) => _checkClock());
  }

  void _checkClock() {
    final p = skyPhaseAt(DateTime.now());
    if (p == _clockPhase) return;
    _clockPhase = p;
    notifyListeners();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _checkClock();
  }

  /// The sky the background shows: the real time of day in [ThemeModePref.time],
  /// otherwise plain day (light) or night (dark).
  SkyPhase get skyPhase {
    if (_themeMode == ThemeModePref.time) return _clockPhase;
    return isDark ? SkyPhase.night : SkyPhase.day;
  }

  ThemeModePref get themeMode => _themeMode;
  ThemeMeta get theme => appTheme;

  Brightness get resolvedMode {
    if (_themeMode == ThemeModePref.system) return _system;
    if (_themeMode == ThemeModePref.time) {
      return _clockPhase.isDark ? Brightness.dark : Brightness.light;
    }
    return _themeMode == ThemeModePref.dark ? Brightness.dark : Brightness.light;
  }

  bool get isDark => resolvedMode == Brightness.dark;
  ThemePalette get colors => isDark ? theme.dark : theme.light;

  @override
  void didChangePlatformBrightness() {
    _system = WidgetsBinding.instance.platformDispatcher.platformBrightness;
    notifyListeners();
  }

  Future<void> _onAuth(User? user) async {
    if (user == null) {
      _themeMode = defaultThemeMode;
      loading = false;
      notifyListeners();
      return;
    }
    try {
      final snap = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
      final data = snap.data();
      final savedMode = data?['themeMode'] as String?;
      _themeMode = ThemeModePref.values.firstWhere((m) => m.name == savedMode, orElse: () => defaultThemeMode);
    } catch (e) {
      debugPrint('Failed to load theme from Firestore: $e');
      _themeMode = defaultThemeMode;
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> _persist() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    try {
      await FirebaseFirestore.instance.collection('users').doc(user.uid).set(
        {'themeMode': _themeMode.name},
        SetOptions(merge: true),
      );
    } catch (e) {
      debugPrint('Failed to save theme to Firestore: $e');
    }
  }

  Future<void> setThemeMode(ThemeModePref mode) async {
    _themeMode = mode;
    notifyListeners();
    await _persist();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _authSub?.cancel();
    _clock?.cancel();
    super.dispose();
  }
}
