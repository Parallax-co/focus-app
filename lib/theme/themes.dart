// The app's colour palette: one navy-blue theme in light and dark modes.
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
    bg: _c(0xF4F6FA),
    pageBg: const Color(0x00000000),
    surface: _c(0xE9EEF6),
    surfaceAlt: _c(0xDCE3EF),
    surfaceDark: _c(0x0A1228),
    primary: _c(0x1E3F8F),
    primaryDark: _c(0x152E6B),
    primarySoft: _rgba(30, 63, 143, 0.10),
    onPrimary: _c(0xFFFFFF),
    text: _c(0x0F1B33),
    textMuted: _c(0x55657F),
    textFaint: _c(0x93A1B8),
    border: _c(0xD8E0EC),
    borderSoft: _softBorderL,
    danger: _dangerL,
    warning: _warningL,
    heat: [_c(0xE9EEF6), _c(0xC3CFE6), _c(0x8A9FCB), _c(0x1E3F8F), _c(0x152E6B), _c(0x0C1C45)],
  ),
  dark: ThemePalette(
    bg: _c(0x0E1422),
    pageBg: const Color(0x00000000),
    surface: _c(0x182033),
    surfaceAlt: _c(0x222C42),
    surfaceDark: _c(0x070B16),
    primary: _c(0x5F82C9),
    primaryDark: _c(0x4A6CB0),
    primarySoft: _rgba(95, 130, 201, 0.18),
    onPrimary: _c(0xF2F6FF),
    text: _c(0xE6ECF7),
    textMuted: _c(0x98A6BE),
    textFaint: _c(0x59667D),
    border: _c(0x2A3449),
    borderSoft: _softBorderD,
    danger: _dangerD,
    warning: _warningD,
    heat: [_c(0x182033), _c(0x1F2E50), _c(0x2B4277), _c(0x4A6CB0), _c(0x7D9AD6), _c(0xADC1E8)],
  ),
);

/// The app's one colour theme (navy blue), in light and dark.
final ThemeMeta appTheme = blue;

const ThemeModePref defaultThemeMode = ThemeModePref.time;

/// Wordmark/light-on-dark text colour used on the focus + splash screens.
const Color wordmarkColor = Color(0xFFE6EDFA);

/// Text colour on primary buttons at reduced opacity.
Color onPrimaryAlpha(double a) => Color.fromRGBO(255, 255, 255, a);
