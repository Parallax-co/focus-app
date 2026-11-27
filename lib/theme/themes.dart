// 8 themes × 2 modes (light/dark) = 16 palettes.
// Ported 1:1 from constants/themes.ts in the React Native app.
import 'package:flutter/material.dart';

class ThemePalette {
  final Color bg; // main screen background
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

enum ThemeKey { blue, olive, sage, slate, clay, plum, amber, forest, charcoal }

enum ThemeModePref { light, dark, system }

class ThemeMeta {
  final ThemeKey key;
  final String label;
  final ThemePalette light;
  final ThemePalette dark;
  const ThemeMeta({
    required this.key,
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
  key: ThemeKey.blue,
  label: '블루',
  light: ThemePalette(
    bg: _c(0xF3F7FD),
    surface: _c(0xE8F0FB),
    surfaceAlt: _c(0xDCE7F7),
    surfaceDark: _c(0x0A1430),
    primary: _c(0x2F6FEB),
    primaryDark: _c(0x1E54C4),
    primarySoft: _rgba(47, 111, 235, 0.12),
    onPrimary: _c(0xFFFFFF),
    text: _c(0x0F1B33),
    textMuted: _c(0x55657F),
    textFaint: _c(0x93A1B8),
    border: _c(0xD9E3F2),
    borderSoft: _softBorderL,
    danger: _dangerL,
    warning: _warningL,
    heat: [_c(0xE8F0FB), _c(0xC2D6FA), _c(0x8FB3F5), _c(0x2F6FEB), _c(0x1E54C4), _c(0x123A8C)],
  ),
  dark: ThemePalette(
    bg: _c(0x0E1422),
    surface: _c(0x182033),
    surfaceAlt: _c(0x222C42),
    surfaceDark: _c(0x070B16),
    primary: _c(0x5B8EF5),
    primaryDark: _c(0x4A7BE0),
    primarySoft: _rgba(91, 142, 245, 0.18),
    onPrimary: _c(0xF2F6FF),
    text: _c(0xE6ECF7),
    textMuted: _c(0x98A6BE),
    textFaint: _c(0x59667D),
    border: _c(0x2A3449),
    borderSoft: _softBorderD,
    danger: _dangerD,
    warning: _warningD,
    heat: [_c(0x182033), _c(0x1F3157), _c(0x2C4A85), _c(0x4A7BE0), _c(0x7FA6F7), _c(0xB3CBFB)],
  ),
);

final olive = ThemeMeta(
  key: ThemeKey.olive,
  label: '올리브 그린',
  light: ThemePalette(
    bg: _c(0xF4F1EA),
    surface: _c(0xEFEAE0),
    surfaceAlt: _c(0xE8E3D6),
    surfaceDark: _c(0x16180E),
    primary: _c(0x87986A),
    primaryDark: _c(0x6A7A52),
    primarySoft: _rgba(135, 152, 106, 0.14),
    onPrimary: _c(0xF4F1EA),
    text: _c(0x26221A),
    textMuted: _c(0x6B6358),
    textFaint: _c(0xA39888),
    border: _c(0xE4DDD0),
    borderSoft: _softBorderL,
    danger: _dangerL,
    warning: _warningL,
    heat: [_c(0xEFEAE0), _c(0xC8DBA8), _c(0xA8C878), _c(0x87986A), _c(0x6A7D52), _c(0x4A5C38)],
  ),
  dark: ThemePalette(
    bg: _c(0x1A1C16),
    surface: _c(0x252720),
    surfaceAlt: _c(0x30332B),
    surfaceDark: _c(0x0A0B07),
    primary: _c(0x8FA870),
    primaryDark: _c(0x87986A),
    primarySoft: _rgba(168, 187, 130, 0.18),
    onPrimary: _c(0xF0EDE4),
    text: _c(0xE8E4D8),
    textMuted: _c(0xA09A8A),
    textFaint: _c(0x605A4F),
    border: _c(0x3A362D),
    borderSoft: _softBorderD,
    danger: _dangerD,
    warning: _warningD,
    heat: [_c(0x252720), _c(0x3C4434), _c(0x56664A), _c(0x87986A), _c(0xA8BB82), _c(0xC8DA98)],
  ),
);

final sage = ThemeMeta(
  key: ThemeKey.sage,
  label: '세이지',
  light: ThemePalette(
    bg: _c(0xF0EDE5),
    surface: _c(0xE8E4D8),
    surfaceAlt: _c(0xDCD7C9),
    surfaceDark: _c(0x141612),
    primary: _c(0x7A8B6F),
    primaryDark: _c(0x5F7057),
    primarySoft: _rgba(122, 139, 111, 0.14),
    onPrimary: _c(0xF0EDE5),
    text: _c(0x22231C),
    textMuted: _c(0x65665D),
    textFaint: _c(0x9A9C91),
    border: _c(0xDAD5C7),
    borderSoft: _softBorderL,
    danger: _dangerL,
    warning: _warningL,
    heat: [_c(0xE8E4D8), _c(0xC8D4B9), _c(0xA8B89A), _c(0x7A8B6F), _c(0x5F7057), _c(0x445040)],
  ),
  dark: ThemePalette(
    bg: _c(0x181A15),
    surface: _c(0x22251F),
    surfaceAlt: _c(0x2D302A),
    surfaceDark: _c(0x0A0B08),
    primary: _c(0x879A7C),
    primaryDark: _c(0x7A8B6F),
    primarySoft: _rgba(157, 174, 146, 0.18),
    onPrimary: _c(0xEEEBE2),
    text: _c(0xE6E2D6),
    textMuted: _c(0x999A90),
    textFaint: _c(0x5A5B54),
    border: _c(0x363830),
    borderSoft: _softBorderD,
    danger: _dangerD,
    warning: _warningD,
    heat: [_c(0x22251F), _c(0x383D32), _c(0x525948), _c(0x7A8B6F), _c(0x9DAE92), _c(0xBDCFB0)],
  ),
);

final slate = ThemeMeta(
  key: ThemeKey.slate,
  label: '슬레이트 블루',
  light: ThemePalette(
    bg: _c(0xECEEF1),
    surface: _c(0xE1E5EA),
    surfaceAlt: _c(0xD4DAE0),
    surfaceDark: _c(0x0E1114),
    primary: _c(0x5C7585),
    primaryDark: _c(0x465B69),
    primarySoft: _rgba(92, 117, 133, 0.14),
    onPrimary: _c(0xECEEF1),
    text: _c(0x1C2128),
    textMuted: _c(0x5F6873),
    textFaint: _c(0x9AA1AD),
    border: _c(0xD1D6DD),
    borderSoft: _softBorderL,
    danger: _dangerL,
    warning: _warningL,
    heat: [_c(0xE1E5EA), _c(0xBCC9D2), _c(0x94A8B6), _c(0x5C7585), _c(0x465B69), _c(0x2F3F4A)],
  ),
  dark: ThemePalette(
    bg: _c(0x14171A),
    surface: _c(0x1E2226),
    surfaceAlt: _c(0x2A2F34),
    surfaceDark: _c(0x08090B),
    primary: _c(0x7491A3),
    primaryDark: _c(0x6C8696),
    primarySoft: _rgba(138, 163, 179, 0.18),
    onPrimary: _c(0xEDF0F4),
    text: _c(0xE4E8ED),
    textMuted: _c(0x929AA3),
    textFaint: _c(0x535860),
    border: _c(0x33383D),
    borderSoft: _softBorderD,
    danger: _dangerD,
    warning: _warningD,
    heat: [_c(0x1E2226), _c(0x323A40), _c(0x4A5660), _c(0x6C8696), _c(0x8AA3B3), _c(0xABC2CF)],
  ),
);

final clay = ThemeMeta(
  key: ThemeKey.clay,
  label: '클레이',
  light: ThemePalette(
    bg: _c(0xF4EEE8),
    surface: _c(0xEBE2DA),
    surfaceAlt: _c(0xDFD3C9),
    surfaceDark: _c(0x181410),
    primary: _c(0xA87262),
    primaryDark: _c(0x86574B),
    primarySoft: _rgba(168, 114, 98, 0.14),
    onPrimary: _c(0xF4EEE8),
    text: _c(0x2A1F18),
    textMuted: _c(0x75665C),
    textFaint: _c(0xAD9E92),
    border: _c(0xE2D5C9),
    borderSoft: _softBorderL,
    danger: _dangerL,
    warning: _warningL,
    heat: [_c(0xEBE2DA), _c(0xDEC4B3), _c(0xCBA38C), _c(0xA87262), _c(0x86574B), _c(0x603C33)],
  ),
  dark: ThemePalette(
    bg: _c(0x1A1614),
    surface: _c(0x26201D),
    surfaceAlt: _c(0x322B27),
    surfaceDark: _c(0x0B0908),
    primary: _c(0xB08472),
    primaryDark: _c(0xA87262),
    primarySoft: _rgba(201, 154, 138, 0.18),
    onPrimary: _c(0xF2ECE6),
    text: _c(0xE9E1D9),
    textMuted: _c(0xA09287),
    textFaint: _c(0x605650),
    border: _c(0x3A322E),
    borderSoft: _softBorderD,
    danger: _dangerD,
    warning: _warningD,
    heat: [_c(0x26201D), _c(0x3D322C), _c(0x5A4A42), _c(0xA87262), _c(0xC99A8A), _c(0xE0B8A9)],
  ),
);

final plum = ThemeMeta(
  key: ThemeKey.plum,
  label: '플럼',
  light: ThemePalette(
    bg: _c(0xEFEDE9),
    surface: _c(0xE5E1DA),
    surfaceAlt: _c(0xD9D3CA),
    surfaceDark: _c(0x141114),
    primary: _c(0x7568A0),
    primaryDark: _c(0x5B4F85),
    primarySoft: _rgba(117, 104, 160, 0.14),
    onPrimary: _c(0xEFEDE9),
    text: _c(0x251F2A),
    textMuted: _c(0x6A6470),
    textFaint: _c(0xA39EA9),
    border: _c(0xDBD5CC),
    borderSoft: _softBorderL,
    danger: _dangerL,
    warning: _warningL,
    heat: [_c(0xE5E1DA), _c(0xCABFD5), _c(0xA99BC0), _c(0x7568A0), _c(0x5B4F85), _c(0x3E346B)],
  ),
  dark: ThemePalette(
    bg: _c(0x17151A),
    surface: _c(0x211E25),
    surfaceAlt: _c(0x2C2830),
    surfaceDark: _c(0x0A0809),
    primary: _c(0x8678B5),
    primaryDark: _c(0x7568A0),
    primarySoft: _rgba(157, 143, 203, 0.18),
    onPrimary: _c(0xEDEAF0),
    text: _c(0xE6E1EC),
    textMuted: _c(0x988FA8),
    textFaint: _c(0x5A5466),
    border: _c(0x363242),
    borderSoft: _softBorderD,
    danger: _dangerD,
    warning: _warningD,
    heat: [_c(0x211E25), _c(0x3A3346), _c(0x544B6B), _c(0x7568A0), _c(0x9D8FCB), _c(0xBEB2E0)],
  ),
);

final amber = ThemeMeta(
  key: ThemeKey.amber,
  label: '앰버',
  light: ThemePalette(
    bg: _c(0xF4EFE5),
    surface: _c(0xEBE3D2),
    surfaceAlt: _c(0xDFD4BD),
    surfaceDark: _c(0x181410),
    primary: _c(0xB0825A),
    primaryDark: _c(0x8C6644),
    primarySoft: _rgba(176, 130, 90, 0.14),
    onPrimary: _c(0xF4EFE5),
    text: _c(0x2A2014),
    textMuted: _c(0x76665A),
    textFaint: _c(0xADA092),
    border: _c(0xE0D5BD),
    borderSoft: _softBorderL,
    danger: _dangerL,
    warning: _warningL,
    heat: [_c(0xEBE3D2), _c(0xE1C799), _c(0xD1A96B), _c(0xB0825A), _c(0x8C6644), _c(0x65462A)],
  ),
  dark: ThemePalette(
    bg: _c(0x1A1612),
    surface: _c(0x26201A),
    surfaceAlt: _c(0x322B23),
    surfaceDark: _c(0x0B0907),
    primary: _c(0xB8906A),
    primaryDark: _c(0xB0825A),
    primarySoft: _rgba(212, 168, 126, 0.18),
    onPrimary: _c(0xF2EDE4),
    text: _c(0xE8E0D2),
    textMuted: _c(0xA0907C),
    textFaint: _c(0x5E544A),
    border: _c(0x3A322A),
    borderSoft: _softBorderD,
    danger: _dangerD,
    warning: _warningD,
    heat: [_c(0x26201A), _c(0x3D3326), _c(0x594631), _c(0xB0825A), _c(0xD4A87E), _c(0xE8C9A3)],
  ),
);

final forest = ThemeMeta(
  key: ThemeKey.forest,
  label: '포레스트',
  light: ThemePalette(
    bg: _c(0xEEEFE9),
    surface: _c(0xE3E5DC),
    surfaceAlt: _c(0xD5D8CB),
    surfaceDark: _c(0x10130E),
    primary: _c(0x4A6F4F),
    primaryDark: _c(0x36533A),
    primarySoft: _rgba(74, 111, 79, 0.14),
    onPrimary: _c(0xEEEFE9),
    text: _c(0x1C2419),
    textMuted: _c(0x5E6A5A),
    textFaint: _c(0x969F92),
    border: _c(0xD2D7C8),
    borderSoft: _softBorderL,
    danger: _dangerL,
    warning: _warningL,
    heat: [_c(0xE3E5DC), _c(0xB8C9B3), _c(0x85A384), _c(0x4A6F4F), _c(0x36533A), _c(0x1F3622)],
  ),
  dark: ThemePalette(
    bg: _c(0x131713),
    surface: _c(0x1D231C),
    surfaceAlt: _c(0x272E26),
    surfaceDark: _c(0x070908),
    primary: _c(0x6D9272),
    primaryDark: _c(0x62856A),
    primarySoft: _rgba(130, 165, 134, 0.18),
    onPrimary: _c(0xEEEDEB),
    text: _c(0xE0E5DD),
    textMuted: _c(0x8E9890),
    textFaint: _c(0x525A55),
    border: _c(0x2F3530),
    borderSoft: _softBorderD,
    danger: _dangerD,
    warning: _warningD,
    heat: [_c(0x1D231C), _c(0x2C3A2D), _c(0x445544), _c(0x62856A), _c(0x82A586), _c(0xA8C2AC)],
  ),
);

final charcoal = ThemeMeta(
  key: ThemeKey.charcoal,
  label: '차콜',
  light: ThemePalette(
    bg: _c(0xEDECEA),
    surface: _c(0xE2E1DE),
    surfaceAlt: _c(0xD4D3D0),
    surfaceDark: _c(0x0F0F0E),
    primary: _c(0x5A5957),
    primaryDark: _c(0x404040),
    primarySoft: _rgba(90, 89, 87, 0.14),
    onPrimary: _c(0xEDECEA),
    text: _c(0x1C1C1B),
    textMuted: _c(0x666664),
    textFaint: _c(0x9E9E9C),
    border: _c(0xD2D1CE),
    borderSoft: _softBorderL,
    danger: _dangerL,
    warning: _warningL,
    heat: [_c(0xE2E1DE), _c(0xC5C4C1), _c(0xA3A29F), _c(0x5A5957), _c(0x404040), _c(0x26261F)],
  ),
  dark: ThemePalette(
    bg: _c(0x161614),
    surface: _c(0x1F1F1D),
    surfaceAlt: _c(0x2A2A28),
    surfaceDark: _c(0x080806),
    primary: _c(0x8E8D8A),
    primaryDark: _c(0x7D7D7A),
    primarySoft: _rgba(168, 167, 164, 0.18),
    onPrimary: _c(0xEEEDEB),
    text: _c(0xE8E6E2),
    textMuted: _c(0x9D9C98),
    textFaint: _c(0x58575B),
    border: _c(0x34332F),
    borderSoft: _softBorderD,
    danger: _dangerD,
    warning: _warningD,
    heat: [_c(0x1F1F1D), _c(0x34332F), _c(0x4D4D49), _c(0x7D7D7A), _c(0xA8A7A4), _c(0xCCCBC7)],
  ),
);

final Map<ThemeKey, ThemeMeta> themes = {
  ThemeKey.blue: blue,
  ThemeKey.olive: olive,
  ThemeKey.sage: sage,
  ThemeKey.slate: slate,
  ThemeKey.clay: clay,
  ThemeKey.plum: plum,
  ThemeKey.amber: amber,
  ThemeKey.forest: forest,
  ThemeKey.charcoal: charcoal,
};

// Ordered list for the picker.
const List<ThemeKey> themeOrder = [
  ThemeKey.blue,
  ThemeKey.olive,
  ThemeKey.sage,
  ThemeKey.forest,
  ThemeKey.slate,
  ThemeKey.clay,
  ThemeKey.amber,
  ThemeKey.plum,
  ThemeKey.charcoal,
];

const ThemeKey defaultThemeKey = ThemeKey.blue;
const ThemeModePref defaultThemeMode = ThemeModePref.light;

/// Wordmark/light-on-dark text colour used on the focus + splash screens.
const Color wordmarkColor = Color(0xFFE6EDFA);

/// Text colour on primary buttons at reduced opacity.
Color onPrimaryAlpha(double a) => Color.fromRGBO(255, 255, 255, a);
