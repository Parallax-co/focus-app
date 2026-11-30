// The light-mode twin of the night sky: a soft blue daytime gradient, a warm
// sun with slowly turning rays, a pale daytime moon, wisps of haze drifting
// across, twinkling sparkles and the odd bright glint.
//
// Like the night sky, everything is laid out against the full screen and
// timed from the wall clock, so pages layered during a transition match.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

class _Sparkle {
  final double x, y; // 0..1 of the screen
  final double r, base, speed, phase;
  final bool gold;
  const _Sparkle(
    this.x,
    this.y,
    this.r,
    this.base,
    this.speed,
    this.phase,
    this.gold,
  );
}

final List<_Sparkle> _sparkles = () {
  final rnd = math.Random(7);
  return List.generate(46, (i) {
    final big = rnd.nextDouble() < 0.15;
    return _Sparkle(
      rnd.nextDouble(),
      // Mostly in the bluer upper sky.
      math.pow(rnd.nextDouble(), 1.6).toDouble() * 0.85,
      big ? 4.2 + rnd.nextDouble() * 1.8 : 1.6 + rnd.nextDouble() * 1.8,
      big ? 0.95 : 0.45 + rnd.nextDouble() * 0.45,
      0.12 + rnd.nextDouble() * 0.3, // twinkles per second
      rnd.nextDouble(),
      rnd.nextDouble() < 0.3,
    );
  });
}();

class _Wisp {
  final double y, w, h, speed, offset, alpha;
  const _Wisp(this.y, this.w, this.h, this.speed, this.offset, this.alpha);
}

// y and size are fractions of the screen; speed in screen widths per minute.
const _wisps = [
  _Wisp(0.10, 0.70, 0.055, 0.10, 0.15, 0.85),
  _Wisp(0.24, 0.55, 0.045, 0.16, 0.65, 0.80),
  _Wisp(0.38, 0.85, 0.065, 0.07, 0.40, 0.75),
  _Wisp(0.54, 0.60, 0.050, 0.12, 0.90, 0.70),
  _Wisp(0.70, 0.80, 0.060, 0.09, 0.30, 0.70),
  _Wisp(0.86, 0.65, 0.055, 0.14, 0.75, 0.65),
];

class DaySkyPainter extends CustomPainter {
  final ValueNotifier<double> time;
  final Size screen;

  /// Where each [gradient] colour sits (0 top, 1 bottom of the screen).
  final List<double>? stops;

  /// Sky gradient, top to bottom (the default is the light-mode day sky).
  final List<Color> gradient;

  /// Sun position as fractions of [screen].
  final Offset sunAt;

  /// Draw the pale daytime moon.
  final bool moon;

  /// Scales the sun's rays and glow (1 = the full-page look).
  final double sunStrength;

  DaySkyPainter(
    this.time,
    this.screen, {
    this.gradient = defaultGradient,
    this.stops,
    this.sunAt = const Offset(0.86, 0.05),
    this.moon = true,
    this.sunStrength = 1,
  }) : super(repaint: time);

  static const defaultGradient = [
    Color(0xFFB4CDF0),
    Color(0xFFCCDDF5),
    Color(0xFFDCE6F5), // a shade under the cards
  ];

  Offset get _sun => Offset(screen.width * sunAt.dx, screen.height * sunAt.dy);

  @override
  void paint(Canvas canvas, Size size) {
    final t = time.value;
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(0, screen.height),
          gradient,
          stops ??
              (gradient.length == 3
                  ? const [0.0, 0.45, 1.0]
                  : [
                      for (var i = 0; i < gradient.length; i++)
                        i / (gradient.length - 1),
                    ]),
        ),
    );

    canvas.save();
    canvas.clipRect(rect);
    _sunAndRays(canvas, t);
    if (moon) _moon(canvas, t);
    _haze(canvas, t);
    _sparkleField(canvas, t, rect);
    _glint(canvas, t);
    canvas.restore();
  }

  void _sunAndRays(Canvas canvas, double t) {
    final c = _sun;
    final w = screen.width;

    // Rays: a slow full turn every 4 minutes, each one breathing on its own.
    const n = 14;
    final reach = w * 1.15;
    final turn = t * 2 * math.pi / 240;
    for (var i = 0; i < n; i++) {
      final a = turn + i * 2 * math.pi / n;
      final half = (i.isEven ? 0.045 : 0.028);
      final pulse = 0.6 + 0.4 * math.sin(2 * math.pi * (t / 9 + i * 0.37));
      final path = Path()
        ..moveTo(c.dx, c.dy)
        ..lineTo(
          c.dx + math.cos(a - half) * reach,
          c.dy + math.sin(a - half) * reach,
        )
        ..lineTo(
          c.dx + math.cos(a + half) * reach,
          c.dy + math.sin(a + half) * reach,
        )
        ..close();
      canvas.drawPath(
        path,
        Paint()
          ..shader = ui.Gradient.radial(c, reach, [
            Colors.white.withValues(alpha: 0.42 * pulse * sunStrength),
            Colors.white.withValues(alpha: 0),
          ]),
      );
    }

    // Warm glow, gently breathing.
    final breathe = 1 + 0.05 * math.sin(2 * math.pi * t / 7);
    final glowR = w * 0.62 * breathe * (0.5 + 0.5 * sunStrength);
    canvas.drawCircle(
      c,
      glowR,
      Paint()
        ..shader = ui.Gradient.radial(
          c,
          glowR,
          [
            const Color(0xFFFFF8E8).withValues(alpha: 0.9 * sunStrength),
            const Color(0xFFFFF1D2).withValues(alpha: 0.4 * sunStrength),
            const Color(0x00FFF1D2),
          ],
          const [0.0, 0.28, 1.0],
        ),
    );
    canvas.drawCircle(
      c,
      w * 0.075,
      Paint()
        ..color = const Color(0xFFFFFCF2)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
  }

  // A pale crescent, the moon you can still see by day.
  void _moon(Canvas canvas, double t) {
    final r = screen.width * 0.036;
    final c = Offset(
      screen.width * 0.6,
      screen.height * 0.085 + 3 * math.sin(2 * math.pi * t / 11),
    );
    final disc = Path()..addOval(Rect.fromCircle(center: c, radius: r));
    final bite = Path()
      ..addOval(
        Rect.fromCircle(
          center: c + Offset(r * 0.45, -r * 0.25),
          radius: r * 0.92,
        ),
      );
    final crescent = Path.combine(PathOperation.difference, disc, bite);
    canvas.drawCircle(
      c,
      r * 2.2,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.35)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14),
    );
    canvas.drawPath(
      crescent,
      Paint()..color = Colors.white.withValues(alpha: 0.85),
    );
  }

  // Thin wisps of haze drifting left to right, wrapping round.
  void _haze(Canvas canvas, double t) {
    final paint = Paint()
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10);
    for (final h in _wisps) {
      final w = h.w * screen.width;
      final ht = h.h * screen.height;
      final span = screen.width + w;
      final x = ((h.offset + h.speed * t / 60) * screen.width) % span - w;
      final y = h.y * screen.height;
      paint.color = Colors.white.withValues(alpha: h.alpha);
      canvas.drawOval(Rect.fromLTWH(x, y, w, ht), paint);
      // Two soft bumps on top give it a gentle cloud-like edge.
      canvas.drawOval(
        Rect.fromLTWH(x + w * 0.18, y - ht * 0.45, w * 0.35, ht * 1.1),
        paint,
      );
      canvas.drawOval(
        Rect.fromLTWH(x + w * 0.48, y - ht * 0.25, w * 0.28, ht * 0.9),
        paint,
      );
      canvas.drawOval(
        Rect.fromLTWH(x + w * 0.05, y - ht * 0.1, w * 0.22, ht * 0.8),
        paint,
      );
    }
  }

  static Path _fourPoint(Offset c, double r) {
    final k = r * 0.22;
    return Path()
      ..moveTo(c.dx, c.dy - r)
      ..quadraticBezierTo(c.dx + k, c.dy - k, c.dx + r, c.dy)
      ..quadraticBezierTo(c.dx + k, c.dy + k, c.dx, c.dy + r)
      ..quadraticBezierTo(c.dx - k, c.dy + k, c.dx - r, c.dy)
      ..quadraticBezierTo(c.dx - k, c.dy - k, c.dx, c.dy - r)
      ..close();
  }

  void _sparkleField(Canvas canvas, double t, Rect rect) {
    final fill = Paint();
    final glow = Paint()
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
    for (final s in _sparkles) {
      final p = Offset(s.x * screen.width, s.y * screen.height);
      if (!rect.inflate(8).contains(p)) continue;
      final tw = 0.5 + 0.5 * math.sin(2 * math.pi * (s.speed * t + s.phase));
      final a = s.base * (0.25 + 0.75 * tw);
      // White sparkles read on the blue upper sky; lower down, where the sky
      // turns near-white, they shade to a soft periwinkle.
      final low = (s.y / 0.85).clamp(0.0, 1.0);
      final base = s.gold
          ? const Color(0xFFFFD98A)
          : Color.lerp(Colors.white, const Color(0xFF9DB3DE), low)!;
      final r = s.r * (0.75 + 0.25 * tw);
      glow.color = base.withValues(alpha: a * 0.5);
      canvas.drawCircle(p, r * 1.1, glow);
      fill.color = base.withValues(alpha: a);
      canvas.drawPath(_fourPoint(p, r), fill);
    }
  }

  // Every 11 s a sparkle somewhere in the upper sky blooms into a bright,
  // turning glint and fades: the daytime answer to the shooting star.
  void _glint(Canvas canvas, double t) {
    const period = 11.0, dur = 1.8;
    final cycle = (t / period).floor();
    final local = (t - cycle * period) / dur;
    if (local <= 0 || local >= 1) return;
    final rnd = math.Random(cycle * 31 + 5);
    final p = Offset(
      (0.08 + rnd.nextDouble() * 0.6) * screen.width,
      (0.06 + rnd.nextDouble() * 0.4) * screen.height,
    );
    final grow = math.sin(local * math.pi);
    final r = 13 * grow;
    canvas.save();
    canvas.translate(p.dx, p.dy);
    canvas.rotate(local * math.pi / 2);
    canvas.drawCircle(
      Offset.zero,
      r * 1.4,
      Paint()
        ..color = const Color(0xFFFFF4D6).withValues(alpha: 0.7 * grow)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );
    canvas.drawPath(
      _fourPoint(Offset.zero, r),
      Paint()..color = Colors.white.withValues(alpha: grow),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(DaySkyPainter old) =>
      old.screen != screen || old.gradient != gradient || old.sunAt != sunAt;
}
