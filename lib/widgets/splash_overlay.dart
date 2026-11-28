// Animated launch splash, drawn over the first route.
//
// Timeline (~3.4s): the mark pops in and Orbi rides the tip of the focus
// ring as it sweeps round while the moon in the middle waxes to full.
// Ripples fire when the ring closes, Orbi hops up onto the top of the ring
// and waves as the name rises in letter by letter, and finally the splash
// opens as a growing circular hole that reveals the app underneath.
// Tap anywhere to skip straight to the reveal.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_info.dart';
import '../theme/themes.dart';
import 'orbi.dart';

// Fixed navy palette: the splash looks the same in light and dark mode and
// matches the native launch background (#0A1228), so there's no flash.
const _skyTop = Color(0xFF03060F);
const _skyMid = Color(0xFF0A1228);
const _skyHorizon = Color(0xFF1A2F66);
const _accent = Color(0xFF6E92DC);
const _accentBright = Color(0xFFA9C2F2);

const _total = Duration(milliseconds: 3400);

class SplashOverlay extends StatefulWidget {
  final VoidCallback onDone;
  const SplashOverlay({super.key, required this.onDone});

  @override
  State<SplashOverlay> createState() => _SplashOverlayState();
}

class _SplashOverlayState extends State<SplashOverlay>
    with TickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: _total,
  );
  // Free-running drift for the background glows.
  late final AnimationController _drift = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 8),
  )..repeat();

  Animation<double> _iv(double a, double b, [Curve curve = Curves.linear]) =>
      CurvedAnimation(
        parent: _c,
        curve: Interval(a, b, curve: curve),
      );

  // Mark entrance.
  late final _markIn = _iv(0.0, 0.18, Curves.easeOutBack);
  late final _markFade = _iv(0.0, 0.10, Curves.easeOut);
  // Ring sweep.
  late final _ring = _iv(0.07, 0.50, Curves.easeInOutCubic);
  // Ripples once the ring closes.
  late final _ripple1 = _iv(0.50, 0.78, Curves.easeOutCubic);
  late final _ripple2 = _iv(0.56, 0.86, Curves.easeOutCubic);
  // "Done" bounce of the mark when the ring closes.
  late final _bump = _iv(0.48, 0.62);
  // Orbi hops from the ring's tip up onto its top once it closes.
  late final _hop = _iv(0.50, 0.62, Curves.easeOutCubic);
  // Name and tagline (while Orbi waves).
  late final _word = _iv(0.50, 0.72);
  late final _tag = _iv(0.64, 0.78, Curves.easeOutCubic);
  // Exit: circular reveal + content lifts away.
  late final _exit = _iv(0.84, 1.0, Curves.easeInOutCubic);

  @override
  void initState() {
    super.initState();
    _c.forward().whenComplete(_finish);
  }

  void _finish() {
    if (mounted) widget.onDone();
  }

  void _skip() {
    if (_c.value < 0.84) {
      _c.value = 0.84;
      _c.forward();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Respect "remove animations": a short fade instead of the full show.
    if (MediaQuery.of(context).disableAnimations &&
        _c.isAnimating &&
        _c.value < 0.84) {
      _c.value = 0.84;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    _drift.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _skip,
        child: AnimatedBuilder(
          animation: Listenable.merge([_c, _drift]),
          builder: (context, _) {
            final size = MediaQuery.sizeOf(context);
            final exit = _exit.value;
            // Hole radius grows past the screen diagonal.
            final maxR =
                math.sqrt(size.width * size.width + size.height * size.height) /
                    2 +
                40;
            final holeR = exit * maxR;
            return AnnotatedRegion<SystemUiOverlayStyle>(
              value: SystemUiOverlayStyle.light,
              child: IgnorePointer(
                ignoring: exit > 0.5,
                child: ClipPath(
                  clipper: _HoleClipper(holeR),
                  child: Material(
                    type: MaterialType.transparency,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        _background(size),
                        Opacity(
                          opacity: (1 - exit * 1.6).clamp(0.0, 1.0),
                          child: Transform.scale(
                            scale: 1 + exit * 0.25,
                            child: Center(child: _content()),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _background(Size size) {
    return CustomPaint(
      size: size,
      painter: _NightSkyPainter(
        drift: _drift.value,
        progress: _c.value,
        reveal: _markFade.value,
      ),
    );
  }

  Widget _content() {
    const markSize = 132.0;
    // Little overshoot "pop" when the ring completes.
    final bump = math.sin(_bump.value * math.pi) * 0.08;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 260,
          height: 260,
          child: Stack(
            alignment: Alignment.center,
            clipBehavior: Clip.none,
            children: [
              _rippleRing(_ripple1.value, markSize),
              _rippleRing(_ripple2.value, markSize),
              Opacity(
                opacity: _markFade.value,
                child: Transform.scale(
                  scale: _markIn.value * (1 + bump),
                  child: SizedBox(
                    width: markSize,
                    height: markSize,
                    child: CustomPaint(
                      painter: _RingPainter(_ring.value),
                      child: Center(child: _moon()),
                    ),
                  ),
                ),
              ),
              _orbi(markSize, _markIn.value * (1 + bump)),
            ],
          ),
        ),
        const SizedBox(height: 8),
        _wordmark(),
        const SizedBox(height: 12),
        Opacity(
          opacity: _tag.value,
          child: Transform.translate(
            offset: Offset(0, 8 * (1 - _tag.value)),
            child: Text(
              appTagline,
              style: TextStyle(
                fontSize: 13,
                color: wordmarkColor.withValues(alpha: 0.6),
                fontWeight: FontWeight.w500,
                letterSpacing: 1.0 + 1.5 * _tag.value,
              ),
            ),
          ),
        ),
      ],
    );
  }

  // Orbi rides the ring's glowing tip, then hops up and perches on top of
  // the closed ring, growing a little and waving at the name.
  Widget _orbi(double markSize, double scale) {
    const ringR = 132.0 / 2 - 6;
    final h = _hop.value;
    final a = -math.pi / 2 + _ring.value * 2 * math.pi;
    final ride = Offset(math.cos(a), math.sin(a)) * ringR * scale;
    final perch = Offset(0, -(ringR + 42) * scale);
    final arcLift = math.sin(h * math.pi) * 28;
    final size = 56 + 54 * h;
    // Orbi's body sits a little below the middle of its box; lift it so the
    // body (not the box) follows the ring.
    final pos = Offset.lerp(ride, perch, h)! - Offset(0, arcLift + size * 0.09);
    final waving = _c.value >= 0.52;
    return Opacity(
      opacity: _markFade.value,
      child: Transform.translate(
        offset: pos,
        child: Orbi(
          size: size,
          onDark: true,
          mood: waving ? OrbiMood.happy : OrbiMood.focused,
          activity: waving ? OrbiActivity.waving : OrbiActivity.none,
          asset: waving ? null : orbiFrontAsset,
          delay: const Duration(milliseconds: 180),
        ),
      ),
    );
  }

  Widget _rippleRing(double v, double base) {
    if (v <= 0 || v >= 1) return const SizedBox.shrink();
    final d = base + v * 130;
    return Container(
      width: d,
      height: d,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: _accentBright.withValues(alpha: 0.55 * (1 - v)),
          width: 2,
        ),
      ),
    );
  }

  // Hand-drawn moon that waxes from a thin crescent to full as the ring
  // closes: the session "filling up".
  Widget _moon() {
    return SizedBox(
      width: 84,
      height: 84,
      child: CustomPaint(
        painter: _MoonPainter(phase: 0.06 + 0.94 * _ring.value),
      ),
    );
  }

  // Each letter rises and fades in, staggered, so any app name animates.
  Widget _wordmark() {
    final chars = appName.characters.toList();
    final n = chars.length;
    final w = _word.value;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < n; i++)
          Builder(
            builder: (_) {
              final start = n <= 1 ? 0.0 : i / n * 0.6;
              final local = ((w - start) / 0.4).clamp(0.0, 1.0);
              final e = Curves.easeOutCubic.transform(local);
              return Opacity(
                opacity: e,
                child: Transform.translate(
                  offset: Offset(0, 18 * (1 - e)),
                  child: Text(
                    chars[i],
                    style: const TextStyle(
                      fontSize: 40,
                      fontWeight: FontWeight.w800,
                      color: wordmarkColor,
                      letterSpacing: -1.2,
                      height: 1.1,
                    ),
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}

class _Star {
  final double x, y; // 0..1 of the screen
  final double r; // radius in px
  final double base; // base brightness
  final int freq; // twinkles per drift loop (integer keeps the loop seamless)
  final double phase;
  final double appear; // when it fades in, as splash progress
  final bool warm;
  const _Star(
    this.x,
    this.y,
    this.r,
    this.base,
    this.freq,
    this.phase,
    this.appear,
    this.warm,
  );
}

final List<_Star> _stars = () {
  final rnd = math.Random(7);
  final out = <_Star>[];
  // Scattered field.
  for (var i = 0; i < 170; i++) {
    final big = rnd.nextDouble() < 0.08;
    out.add(
      _Star(
        rnd.nextDouble(),
        math.pow(rnd.nextDouble(), 1.25).toDouble(), // denser near the top
        big ? 1.5 + rnd.nextDouble() : 0.5 + rnd.nextDouble() * 0.8,
        big ? 0.9 : 0.35 + rnd.nextDouble() * 0.5,
        1 + rnd.nextInt(3),
        rnd.nextDouble(),
        rnd.nextDouble() * 0.22,
        rnd.nextDouble() < 0.12,
      ),
    );
  }
  // Milky Way: a dense, faint diagonal band.
  for (var i = 0; i < 220; i++) {
    final along = rnd.nextDouble();
    final g =
        (rnd.nextDouble() + rnd.nextDouble() + rnd.nextDouble() - 1.5) * 0.12;
    out.add(
      _Star(
        along + g * 0.6,
        0.05 + along * 0.55 - g,
        0.35 + rnd.nextDouble() * 0.5,
        0.2 + rnd.nextDouble() * 0.4,
        1 + rnd.nextInt(3),
        rnd.nextDouble(),
        0.05 + rnd.nextDouble() * 0.2,
        false,
      ),
    );
  }
  return out;
}();

/// Night sky: deep gradient with a horizon glow, a hazy Milky Way band,
/// twinkling stars that slowly wheel, and two shooting stars.
class _NightSkyPainter extends CustomPainter {
  final double drift; // 0..1 looping
  final double progress; // splash timeline 0..1
  final double reveal; // 0..1 entrance
  _NightSkyPainter({
    required this.drift,
    required this.progress,
    required this.reveal,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [_skyTop, _skyMid, _skyHorizon],
          stops: [0.0, 0.6, 1.0],
        ).createShader(rect),
    );

    // Horizon glow.
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0, 1.25),
          radius: 0.9,
          colors: [
            _accent.withValues(alpha: 0.28 * reveal),
            _accent.withValues(alpha: 0),
          ],
        ).createShader(rect),
    );

    // Milky Way haze along the band.
    canvas.save();
    canvas.translate(size.width * 0.5, size.height * 0.33);
    canvas.rotate(math.atan2(size.height * 0.55, size.width));
    final haze = Rect.fromCenter(
      center: Offset.zero,
      width: size.width * 1.9,
      height: size.height * 0.16,
    );
    canvas.drawOval(
      haze,
      Paint()
        ..color = const Color(0xFF8FA8E0).withValues(alpha: 0.10 * reveal)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 40),
    );
    canvas.drawOval(
      haze.deflate(haze.height * 0.3),
      Paint()
        ..color = const Color(0xFFB9A8E8).withValues(alpha: 0.06 * reveal)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 24),
    );
    canvas.restore();

    // Stars, wheeling very slowly around a point above the screen.
    final pivot = Offset(size.width * 0.5, -size.height * 0.4);
    final rot = (drift - 0.5) * 0.02 + progress * 0.03;
    final cosR = math.cos(rot), sinR = math.sin(rot);
    final dot = Paint();
    final glow = Paint()
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
    for (final s in _stars) {
      final fade = ((progress - s.appear) / 0.12).clamp(0.0, 1.0);
      if (fade <= 0) continue;
      final tw = 0.5 + 0.5 * math.sin(2 * math.pi * (s.freq * drift + s.phase));
      final a = (s.base * (0.45 + 0.55 * tw) * fade).clamp(0.0, 1.0);
      final p0 = Offset(s.x * size.width, s.y * size.height) - pivot;
      final p =
          Offset(p0.dx * cosR - p0.dy * sinR, p0.dx * sinR + p0.dy * cosR) +
          pivot;
      final col = s.warm ? const Color(0xFFFFE6C4) : const Color(0xFFE8EFFF);
      if (s.r > 1.4) {
        glow.color = col.withValues(alpha: a * 0.5);
        canvas.drawCircle(p, s.r * 3, glow);
        // Little cross sparkle on the brightest stars.
        final spark = Paint()
          ..color = col.withValues(alpha: a * 0.6 * tw)
          ..strokeWidth = 0.8
          ..strokeCap = StrokeCap.round;
        final l = s.r * 4 * tw;
        canvas.drawLine(p - Offset(l, 0), p + Offset(l, 0), spark);
        canvas.drawLine(p - Offset(0, l), p + Offset(0, l), spark);
      }
      dot.color = col.withValues(alpha: a);
      canvas.drawCircle(p, s.r, dot);
    }

    _shootingStar(
      canvas,
      size,
      (progress - 0.14) / 0.16,
      const Offset(0.92, 0.06),
      const Offset(0.38, 0.30),
    );
    _shootingStar(
      canvas,
      size,
      (progress - 0.50) / 0.13,
      const Offset(0.15, 0.10),
      const Offset(0.55, 0.26),
    );
  }

  void _shootingStar(
    Canvas canvas,
    Size size,
    double t,
    Offset from,
    Offset to,
  ) {
    if (t <= 0 || t >= 1) return;
    final e = Curves.easeOutCubic.transform(t);
    final a = Offset(from.dx * size.width, from.dy * size.height);
    final b = Offset(to.dx * size.width, to.dy * size.height);
    final head = Offset.lerp(a, b, e)!;
    final tail = Offset.lerp(a, b, math.max(0, e - 0.35))!;
    final fade = math.sin(t * math.pi);
    canvas.drawLine(
      tail,
      head,
      Paint()
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..shader = ui.Gradient.linear(tail, head, [
          Colors.white.withValues(alpha: 0),
          Colors.white.withValues(alpha: 0.9 * fade),
        ]),
    );
    canvas.drawCircle(
      head,
      3,
      Paint()
        ..color = Colors.white.withValues(alpha: fade)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
  }

  @override
  bool shouldRepaint(_NightSkyPainter old) =>
      old.drift != drift || old.progress != progress || old.reveal != reveal;
}

/// A moon at [phase] 0 (new) .. 1 (full), lit from the right, with a faint
/// earthshine on the dark side, soft craters and a halo that grows as it fills.
class _MoonPainter extends CustomPainter {
  final double phase;
  _MoonPainter({required this.phase});

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2 - 6;
    final disc = Rect.fromCircle(center: c, radius: r);

    // Halo.
    canvas.drawCircle(
      c,
      r + 4,
      Paint()
        ..color = const Color(
          0xFFCFDCFF,
        ).withValues(alpha: 0.10 + 0.40 * phase * phase)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 6 + 18 * phase),
    );

    // Earthshine: the unlit disc, just visible against the sky.
    canvas.drawCircle(c, r, Paint()..color = const Color(0xFF1B2B55));

    // Lit region: right limb, then back up along the terminator.
    final k = 1 - 2 * phase; // 1 = new, -1 = full
    final lit = Path()..moveTo(c.dx, c.dy - r);
    lit.arcTo(disc, -math.pi / 2, math.pi, false);
    const steps = 48;
    for (var i = 0; i <= steps; i++) {
      final a = math.pi / 2 - math.pi * i / steps; // bottom -> top
      lit.lineTo(c.dx + k * r * math.cos(a), c.dy + r * math.sin(a));
    }
    lit.close();

    canvas.save();
    canvas.clipPath(lit);
    canvas.drawRect(
      disc,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(0.35, -0.35),
          radius: 1.0,
          colors: [Color(0xFFF7F9FF), Color(0xFFD5DFF5), Color(0xFFAEBEE2)],
          stops: [0.0, 0.6, 1.0],
        ).createShader(disc),
    );
    // Craters / maria: soft, irregular patches.
    final mare = Paint()
      ..color = const Color(0xFF8EA0C8).withValues(alpha: 0.30)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5);
    for (final m in const [
      [0.28, -0.30, 0.20],
      [-0.25, -0.05, 0.26],
      [0.12, 0.32, 0.16],
      [0.45, 0.10, 0.10],
      [-0.05, -0.55, 0.09],
    ]) {
      canvas.drawCircle(c + Offset(m[0] * r, m[1] * r), m[2] * r, mare);
    }
    final pit = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = const Color(0xFF7F92BE).withValues(alpha: 0.45);
    canvas.drawCircle(c + Offset(0.55 * r, -0.45 * r), 0.06 * r, pit);
    canvas.drawCircle(c + Offset(-0.45 * r, 0.45 * r), 0.08 * r, pit);
    canvas.restore();

    // Fine rim so the edge reads crisply.
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8
        ..color = Colors.white.withValues(alpha: 0.12),
    );
  }

  @override
  bool shouldRepaint(_MoonPainter old) => old.phase != phase;
}

/// Focus ring: faint full track plus a bright gradient arc with a glowing tip.
class _RingPainter extends CustomPainter {
  final double progress;
  _RingPainter(this.progress);

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 6.0;
    final center = size.center(Offset.zero);
    final r = size.width / 2 - stroke;
    final rect = Rect.fromCircle(center: center, radius: r);

    canvas.drawCircle(
      center,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = _accent.withValues(alpha: 0.16),
    );

    if (progress <= 0) return;
    final sweep = progress * 2 * math.pi;
    const start = -math.pi / 2;
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..shader = SweepGradient(
        startAngle: 0,
        endAngle: 2 * math.pi,
        colors: const [_accent, _accentBright, _accent],
        transform: const GradientRotation(start),
      ).createShader(rect);
    canvas.drawArc(rect, start, sweep, false, arc);

    // Glowing tip that rides the end of the arc, fading once it closes.
    if (progress < 1) {
      final a = start + sweep;
      final tip = center + Offset(math.cos(a), math.sin(a)) * r;
      canvas.drawCircle(
        tip,
        10,
        Paint()
          ..color = _accentBright.withValues(alpha: 0.35)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
      );
      canvas.drawCircle(tip, 4.5, Paint()..color = Colors.white);
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.progress != progress;
}

/// Clips the splash to everything *outside* a centred circle of [radius].
class _HoleClipper extends CustomClipper<Path> {
  final double radius;
  _HoleClipper(this.radius);

  @override
  Path getClip(Size size) {
    final p = Path()..fillType = PathFillType.evenOdd;
    p.addRect(Offset.zero & size);
    if (radius > 0) {
      p.addOval(
        Rect.fromCircle(center: size.center(Offset.zero), radius: radius),
      );
    }
    return p;
  }

  @override
  bool shouldReclip(_HoleClipper old) => old.radius != radius;
}
