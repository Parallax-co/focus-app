// Light/dark/system mode preference (the colour theme itself is fixed),
// loaded from and saved to users/{uid} in Firestore.
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../theme/themes.dart';

class ThemeController extends ChangeNotifier with WidgetsBindingObserver {
  ThemeModePref _themeMode = defaultThemeMode;
  Brightness _system = WidgetsBinding.instance.platformDispatcher.platformBrightness;
  bool loading = true;
  StreamSubscription<User?>? _authSub;

  ThemeController() {
    WidgetsBinding.instance.addObserver(this);
    _authSub = FirebaseAuth.instance.authStateChanges().listen(_onAuth);
  }

  ThemeModePref get themeMode => _themeMode;
  ThemeMeta get theme => appTheme;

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
    super.dispose();
  }
}
