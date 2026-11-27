// Mirrors contexts/ThemeContext.tsx: theme key + light/dark/system mode,
// loaded from and saved to users/{uid} in Firestore.
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../theme/themes.dart';

class ThemeController extends ChangeNotifier with WidgetsBindingObserver {
  ThemeKey _themeKey = defaultThemeKey;
  ThemeModePref _themeMode = defaultThemeMode;
  Brightness _system = WidgetsBinding.instance.platformDispatcher.platformBrightness;
  bool loading = true;
  StreamSubscription<User?>? _authSub;

  ThemeController() {
    WidgetsBinding.instance.addObserver(this);
    _authSub = FirebaseAuth.instance.authStateChanges().listen(_onAuth);
  }

  ThemeKey get themeKey => _themeKey;
  ThemeModePref get themeMode => _themeMode;
  ThemeMeta get theme => themes[_themeKey]!;

  Brightness get resolvedMode {
    if (_themeMode == ThemeModePref.system) return _system;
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
      _themeKey = defaultThemeKey;
      _themeMode = defaultThemeMode;
      loading = false;
      notifyListeners();
      return;
    }
    try {
      final snap = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
      final data = snap.data();
      final savedKey = data?['themeKey'] as String?;
      final savedMode = data?['themeMode'] as String?;
      _themeKey = ThemeKey.values.firstWhere((k) => k.name == savedKey, orElse: () => defaultThemeKey);
      _themeMode = ThemeModePref.values.firstWhere((m) => m.name == savedMode, orElse: () => defaultThemeMode);
    } catch (e) {
      debugPrint('Failed to load theme from Firestore: $e');
      _themeKey = defaultThemeKey;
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
        {'themeKey': _themeKey.name, 'themeMode': _themeMode.name},
        SetOptions(merge: true),
      );
    } catch (e) {
      debugPrint('Failed to save theme to Firestore: $e');
    }
  }

  Future<void> setThemeKey(ThemeKey key) async {
    _themeKey = key;
    notifyListeners();
    await _persist();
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
    super.dispose();
  }
}
