// The app's colour palette: Orbit blue with a moon-yellow accent, light and dark.
// Shape rule: containers (cards, tiles, calendar) are gently rounded (kSharp);
// things you tap or that stand for a person (buttons, avatars) are round.
import 'package:flutter/material.dart';

class ThemePalette {
  final Color bg; // main screen background
  final Color pageBg; // Scaffold background: clear, so the day/night sky shows through
  final Color surface; // cards, sections, input backgrounds
  final Color surfaceAlt; // nested surfaces
  final Color surfaceDark; // focus screen background (always dark, themed)
  final Color primary;
  final Color primaryDark; // darker shade for borders/shadows
  final Color primarySoft; // very light tint
  final Color onPrimary; // text/icon on top of primary
  final Color text;
  final Color textMuted;
  final Color textFaint;
  final Color border;
  final Color borderSoft;
  final Color danger;
  final Color warning;
  final List<Color> heat; // heatmap scale (6, low → high)
  final Color secondary; // moon yellow: highlights only (goal ring, today, records)
  final Color onSecondary;
  final Color tint; // pale blue card fill
  final Color tintStrong; // stronger blue tint
  final Color ink; // near-black panel (featured card, dark buttons)

  const ThemePalette({
    required this.bg,
    required this.pageBg,
    required this.surface,
    required this.surfaceAlt,
    required this.surfaceDark,
    required this.primary,
    required this.primaryDark,
    required this.primarySoft,
    required this.onPrimary,
    required this.text,
    required this.textMuted,
    required this.textFaint,
    required this.border,
    required this.borderSoft,
    required this.danger,
    required this.warning,
    required this.heat,
    this.secondary = const Color(0xFFFFD95C),
    this.onSecondary = const Color(0xFF111526),
    required this.tint,
    required this.tintStrong,
    required this.ink,
  });
}

/// [time] follows the clock: light in the morning and day, dark from evening.
enum ThemeModePref { time, light, dark, system }

class ThemeMeta {
  final String label;
  final ThemePalette light;
  final ThemePalette dark;
  const ThemeMeta({
    required this.label,
    required this.light,
    required this.dark,
  });
}

Color _c(int hex) => Color(0xFF000000 | hex);
Color _rgba(int r, int g, int b, double a) =>
    Color.fromRGBO(r, g, b, a);

const _dangerL = Color(0xFFC25450);
const _warningL = Color(0xFFC8A04A);
const _dangerD = Color(0xFFE07672);
const _warningD = Color(0xFFE0B765);
const _softBorderL = Color.fromRGBO(0, 0, 0, 0.06);
const _softBorderD = Color.fromRGBO(255, 255, 255, 0.06);

final blue = ThemeMeta(
  label: '블루',
  light: ThemePalette(
    bg: _c(0xFFFFFF),
    pageBg: _c(0xFFFFFF),
    surface: _c(0xF1F3F7),
    surfaceAlt: _c(0xE3E6EE),
    surfaceDark: _c(0x0A1228),
    primary: _c(0x2350C8),
    primaryDark: _c(0x1A3E9E),
    primarySoft: _rgba(35, 80, 200, 0.10),
    onPrimary: _c(0xFFFFFF),
    text: _c(0x111526),
    textMuted: _c(0x6B7182),
    textFaint: _c(0x8B90A0),
    border: _c(0xE3E6EE),
    borderSoft: _softBorderL,
    danger: _dangerL,
    warning: _warningL,
    heat: [_c(0xF1F3F7), _c(0xDCE6FF), _c(0xB3CAFF), _c(0x2350C8), _c(0x1A3E9E), _c(0x141A33)],
    tint: _c(0xDCE6FF),
    tintStrong: _c(0xB3CAFF),
    ink: _c(0x141A33),
  ),
  dark: ThemePalette(
    bg: _c(0x121A36),
    pageBg: _c(0x121A36),
    surface: _c(0x1E2748),
    surfaceAlt: _c(0x2C3760),
    surfaceDark: _c(0x070B16),
    primary: _c(0x3A66E0),
    primaryDark: _c(0x2C55C8),
    primarySoft: _rgba(58, 102, 224, 0.20),
    onPrimary: _c(0xFFFFFF),
    text: _c(0xFFFFFF),
    textMuted: _c(0xA3ABC6),
    textFaint: _c(0x8E97B8),
    border: _c(0x2C3760),
    borderSoft: _softBorderD,
    danger: _dangerD,
    warning: _warningD,
    heat: [_c(0x1E2748), _c(0x2C3760), _c(0xB3CAFF), _c(0x3A66E0), _c(0x2C55C8), _c(0xFFFFFF)],
    tint: _c(0xDCE6FF),
    tintStrong: _c(0xB3CAFF),
    ink: _c(0x0B1028),
  ),
);

/// The app's one colour theme (navy blue), in light and dark.
final ThemeMeta appTheme = blue;

const ThemeModePref defaultThemeMode = ThemeModePref.time;

/// Wordmark/light-on-dark text colour used on the focus + splash screens.
const Color wordmarkColor = Color(0xFFE6EDFA);

/// Text colour on primary buttons at reduced opacity.
Color onPrimaryAlpha(double a) => Color.fromRGBO(255, 255, 255, a);

/// Corner radius for containers (cards, tiles, panels): softly rounded, less
/// than buttons (which are full pills).
const double kSharp = 12;
