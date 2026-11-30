// Home page hero: a window onto the sky as it is right now (morning, day,
// evening or night), Orbi sitting on a little planet, today's focus time on
// an orbit ring with a moon travelling round it, and today's goal.
//
// The skies reuse the app's own painters (DaySkyPainter / NightSkyPainter)
// with a different gradient and sun per phase, so it all moves on the same
// clock as the page background. Kept deliberately quiet: flat planet, thin
// lines, no big glows.
//
// For screenshots, force a phase with --dart-define=SKY_PHASE=evening, or in
// debug builds long-press the sky to step through the four phases.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../utils/format.dart';
import 'app_icon.dart';
import 'day_sky.dart';
import 'motion.dart';
import 'starry_background.dart';

enum SkyPhase { morning, day, evening, night }

const _forcedPhase = String.fromEnvironment('SKY_PHASE');

SkyPhase skyPhaseAt(DateTime t) {
  for (final p in SkyPhase.values) {
    if (p.name == _forcedPhase) return p;
  }
  final h = t.hour;
  if (h >= 5 && h < 10) return SkyPhase.morning;
  if (h >= 10 && h < 17) return SkyPhase.day;
  if (h >= 17 && h < 20) return SkyPhase.evening;
  return SkyPhase.night;
}

class _Look {
  final bool darkSky;
  final Color text, textMuted;
  final Color planetTop, planetBottom, rim;
  final Color ring, track;
  final Color pill, pillText;
  const _Look({
    required this.darkSky,
    required this.text,
    required this.textMuted,
    required this.planetTop,
    required this.planetBottom,
    required this.rim,
    required this.ring,
    required this.track,
    required this.pill,
    required this.pillText,
  });
}

const _lightText = Color(0xFF0F1B33);
const _lightMuted = Color(0xFF55657F);
const _darkText = Color(0xFFF1F4FB);
const _darkMuted = Color(0xFFB9C3D9);

_Look _lookFor(SkyPhase p) => switch (p) {
  SkyPhase.morning => const _Look(
    darkSky: false,
    text: _lightText,
    textMuted: _lightMuted,
    planetTop: Color(0xFFEEEAF0),
    planetBottom: Color(0xFFE0DDE8),
    rim: Color(0xFFFFFFFF),
    ring: Color(0xFF1E3F8F),
    track: Color(0x331E3F8F),
    pill: Color(0xB3FFFFFF),
    pillText: _lightText,
  ),
  SkyPhase.day => const _Look(
    darkSky: false,
    text: _lightText,
    textMuted: _lightMuted,
    planetTop: Color(0xFFE6EDF8),
    planetBottom: Color(0xFFD6E0F0),
    rim: Color(0xFFFFFFFF),
    ring: Color(0xFF1E3F8F),
    track: Color(0x331E3F8F),
    pill: Color(0xB3FFFFFF),
    pillText: _lightText,
  ),
  SkyPhase.evening => const _Look(
    darkSky: true,
    text: _darkText,
    textMuted: Color(0xFFE2D6DE),
    planetTop: Color(0xFF3A3D62),
    planetBottom: Color(0xFF2A2C4C),
    rim: Color(0x99F3C6A5),
    ring: Color(0xFFFFF1E4),
    track: Color(0x40FFFFFF),
    pill: Color(0x1FFFFFFF),
    pillText: _darkText,
  ),
  SkyPhase.night => const _Look(
    darkSky: true,
    text: _darkText,
    textMuted: _darkMuted,
    planetTop: Color(0xFF1D2744),
    planetBottom: Color(0xFF151C34),
    rim: Color(0x669FB4E6),
    ring: Color(0xFFD9E3F7),
    track: Color(0x33D9E3F7),
    pill: Color(0x1AFFFFFF),
    pillText: _darkText,
  ),
};

CustomPainter _skyFor(
  SkyPhase p,
  ValueNotifier<double> t,
  Size box,
) => switch (p) {
  // Sunrise: the sun just clearing the horizon behind Orbi.
  SkyPhase.morning => DaySkyPainter(
    t,
    box,
    gradient: const [
          Color(0xFFBFD2EE),
          Color(0xFFEBDDE4),
          Color(0xFFF6D2BC),
          Color(0xFFF6D2BC),
        ],
    sunAt: const Offset(0.92, 0.36),
    moon: false,
    sunStrength: 0.55,
  ),
  SkyPhase.day => DaySkyPainter(
    t,
    box,
    sunAt: const Offset(0.92, 0.04),
    moon: false,
    sunStrength: 0.7,
  ),
  // Dusk: the first stars up top, warm light low down.
  SkyPhase.evening => NightSkyPainter(
    t,
    box,
    gradient: const [Color(0xFF28325C), Color(0xFF615A84), Color(0xFFD49C88)],
    starsFadeLow: true,
    deepSky: false,
  ),
  SkyPhase.night => NightSkyPainter(t, box),
};

String _greeting(SkyPhase p) => switch (p) {
  SkyPhase.morning => '좋은 아침이에요',
  SkyPhase.day => '좋은 오후예요',
  SkyPhase.evening => '좋은 저녁이에요',
  SkyPhase.night => '좋은 밤이에요',
};

String _headline(SkyPhase p) => switch (p) {
  SkyPhase.morning => '오늘도 천천히\n시작해볼까요?',
  SkyPhase.day => '집중할 준비\n됐나요?',
  SkyPhase.evening => '조금만 더\n집중해볼까요?',
  SkyPhase.night => '조용한 밤,\n집중하기 좋아요',
};

String _hoursKo(int ms) {
  final mins = ms ~/ 60000;
  final h = mins ~/ 60, m = mins % 60;
  if (h == 0) return '$m분';
  return m == 0 ? '$h시간' : '$h시간 $m분';
}

class HomeHero extends StatefulWidget {
  final int todayMs;
  final int goalMs;
  final bool loading;
  const HomeHero({
    super.key,
    required this.todayMs,
    required this.goalMs,
    required this.loading,
  });

  @override
  State<HomeHero> createState() => _HomeHeroState();
}

class _HomeHeroState extends State<HomeHero> {
  SkyPhase _phase = skyPhaseAt(DateTime.now());
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    // The sky turns over on the hour; checking each minute is plenty.
    _timer = Timer.periodic(const Duration(minutes: 1), (_) {
      final p = skyPhaseAt(DateTime.now());
      if (p != _phase && mounted) setState(() => _phase = p);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    final look = _lookFor(_phase);
    final progress = widget.goalMs <= 0
        ? 0.0
        : (widget.todayMs / widget.goalMs).clamp(0.0, 1.0);
    final pct = (progress * 100).round();
    final done = !widget.loading && progress >= 1;

    return LayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth;
        final h = w * 1.22;
        // The planet fills the lower part of the window; its highest point
        // is a little right of centre, where Orbi sits.
        final planetR = w * 1.05;
        final planetC = Offset(w * 0.62, h * 0.37 + planetR);
        // Height of the planet's surface at x (it curves away at the sides).
        double surfaceY(double x) {
          final dx = x - planetC.dx;
          return planetC.dy - math.sqrt(planetR * planetR - dx * dx);
        }

        final ringD = w * 0.48;
        final ringC = Offset(w * 0.5, h * 0.37 + rs(24) + ringD / 2);

        // orbi_3d.png is 900×822; the seat of the figure is ~84% down and
        // the figure's middle ~46% across.
        final orbiW = w * 0.38;
        final orbiH = orbiW * 822 / 900;
        final orbiX = w * 0.76;
        final orbiTop = surfaceY(orbiX) - orbiH * 0.83;

        return GestureDetector(
          onLongPress: kDebugMode
              ? () => setState(
                  () => _phase = SkyPhase
                      .values[(_phase.index + 1) % SkyPhase.values.length],
                )
              : null,
          child: SizedBox(
            height: h,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(rs(28)),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 1200),
                      child: StarryBackground(
                        key: ValueKey(_phase),
                        painter: (t, box) => _skyFor(_phase, t, box),
                      ),
                    ),
                  ),
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _PlanetPainter(
                        center: planetC,
                        radius: planetR,
                        look: look,
                      ),
                    ),
                  ),
                  // Hairline edge so the window reads against the page sky.
                  Positioned.fill(
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(rs(28)),
                          border: Border.all(
                            color: Colors.white.withValues(
                              alpha: look.darkSky ? 0.08 : 0.7,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),

                  // Greeting + headline
                  Positioned(
                    left: rs(22),
                    right: w * 0.40,
                    top: rs(22),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _greeting(_phase),
                          style: TextStyle(
                            color: look.textMuted,
                            fontSize: rs(13),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        SizedBox(height: rs(4)),
                        Text(
                          done ? '오늘 목표를\n달성했어요' : _headline(_phase),
                          style: TextStyle(
                            color: look.text,
                            fontSize: rs(24).clamp(0, 32),
                            fontWeight: FontWeight.bold,
                            height: 1.25,
                          ),
                        ),
                      ],
                    ),
                  ),

                  // A tilted orbit round the ring with a small moon going
                  // round it.
                  Positioned(
                    left: ringC.dx - ringD * 0.8,
                    top: ringC.dy + ringD * 0.2 - ringD * 0.8,
                    width: ringD * 1.6,
                    height: ringD * 1.6,
                    child: IgnorePointer(
                      child: _TiltedOrbit(
                        color: look.track,
                        moon: look.ring,
                        moonR: rs(5),
                      ),
                    ),
                  ),

                  // Orbit ring with today's time
                  Positioned(
                    left: ringC.dx - ringD / 2,
                    top: ringC.dy - ringD / 2,
                    width: ringD,
                    height: ringD,
                    child: GrowIn(
                      value: widget.loading ? 0 : progress,
                      duration: const Duration(milliseconds: 1400),
                      builder: (context, v) => CustomPaint(
                        painter: _OrbitPainter(
                          progress: v,
                          ring: look.ring,
                          track: look.track,
                          stroke: rs(4),
                          moon: rs(3.5),
                        ),
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '오늘의 집중 시간',
                                style: TextStyle(
                                  color: look.textMuted,
                                  fontSize: rs(12),
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              SizedBox(height: rs(4)),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.baseline,
                                textBaseline: TextBaseline.alphabetic,
                                children: [
                                  if (widget.loading)
                                    Text(
                                      '...',
                                      style: TextStyle(
                                        color: look.text,
                                        fontSize: rs(24),
                                        fontWeight: FontWeight.bold,
                                      ),
                                    )
                                  else
                                    CountUp(
                                      value: widget.todayMs,
                                      format: (v) => formatMs(v.round()),
                                      style: TextStyle(
                                        color: look.text,
                                        fontSize: rs(24).clamp(0, 32),
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  Text(
                                    ' / ${widget.goalMs ~/ 3600000}h',
                                    style: TextStyle(
                                      color: look.textMuted,
                                      fontSize: rs(13),
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),

                  // Orbi sitting on the planet
                  Positioned(
                    left: orbiX - orbiW * 0.46,
                    top: orbiTop,
                    width: orbiW,
                    height: orbiH,
                    child: const _Bob(
                      child: Image(
                        image: AssetImage('assets/splash/orbi_3d.png'),
                        fit: BoxFit.contain,
                        filterQuality: FilterQuality.medium,
                      ),
                    ),
                  ),

                  // Today's goal
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: rs(18),
                    child: Center(
                      child: Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: rs(14),
                          vertical: rs(8),
                        ),
                        decoration: BoxDecoration(
                          color: look.pill,
                          borderRadius: BorderRadius.circular(rs(999)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AppIcon(
                              done ? 'checkmark' : 'flag',
                              size: rs(14),
                              color: look.pillText,
                            ),
                            SizedBox(width: rs(6)),
                            Text(
                              widget.loading
                                  ? '오늘의 목표 불러오는 중...'
                                  : '오늘의 목표 ${_hoursKo(widget.goalMs)}  ·  '
                                        '${widget.todayMs == 0 ? '아직 시작 전' : '$pct%'}',
                              style: TextStyle(
                                color: look.pillText,
                                fontSize: rs(13),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// A flat little planet: two close tones and a thin lit rim, a few craters.
class _PlanetPainter extends CustomPainter {
  final Offset center;
  final double radius;
  final _Look look;
  _PlanetPainter({
    required this.center,
    required this.radius,
    required this.look,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final top = center.dy - radius;
    final rect = Rect.fromCircle(center: center, radius: radius);
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader =
            LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [look.planetTop, look.planetBottom],
            ).createShader(
              Rect.fromLTWH(rect.left, top, rect.width, size.height - top),
            ),
    );
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = look.rim,
    );

    // A few shallow craters, flattened by perspective.
    final crater = Paint()
      ..color = (look.darkSky ? Colors.black : const Color(0xFF1E3F8F))
          .withValues(alpha: look.darkSky ? 0.18 : 0.05);
    final w = size.width;
    for (final (x, dy, r) in const [
      (0.62, 0.05, 0.05),
      (0.86, 0.09, 0.03),
      (0.10, 0.12, 0.035),
    ]) {
      final c = Offset(w * x, top + size.height * dy + 8);
      canvas.drawOval(
        Rect.fromCenter(center: c, width: w * r * 2, height: w * r * 0.7),
        crater,
      );
    }
  }

  @override
  bool shouldRepaint(_PlanetPainter old) =>
      old.center != center || old.radius != radius || old.look != look;
}

/// Thin orbit track, today's progress as an arc, and a small moon at its head.
class _OrbitPainter extends CustomPainter {
  final double progress;
  final Color ring, track;
  final double stroke, moon;
  _OrbitPainter({
    required this.progress,
    required this.ring,
    required this.track,
    required this.stroke,
    required this.moon,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2 - moon - 2;
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = track,
    );
    const start = -math.pi / 2;
    final sweep = 2 * math.pi * progress;
    if (progress > 0) {
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: r),
        start,
        sweep,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.round
          ..color = ring,
      );
    }
    final head =
        c + Offset(math.cos(start + sweep), math.sin(start + sweep)) * r;
    canvas.drawCircle(
      head,
      moon * 1.9,
      Paint()..color = ring.withValues(alpha: 0.14),
    );
    canvas.drawCircle(head, moon, Paint()..color = ring);
  }

  @override
  bool shouldRepaint(_OrbitPainter old) =>
      old.progress != progress || old.ring != ring || old.track != track;
}

/// A flattened, tilted ellipse round the ring with a moon travelling it once
/// every 24 s. On the far side the moon is smaller and fainter.
class _TiltedOrbit extends StatefulWidget {
  final Color color, moon;
  final double moonR;
  const _TiltedOrbit({
    required this.color,
    required this.moon,
    required this.moonR,
  });
  @override
  State<_TiltedOrbit> createState() => _TiltedOrbitState();
}

class _TiltedOrbitState extends State<_TiltedOrbit>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 24),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (still) {
      _c.stop();
      _c.value = 0.15;
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _TiltedOrbitPainter(_c, widget.color, widget.moon, widget.moonR),
  );
}

class _TiltedOrbitPainter extends CustomPainter {
  final Animation<double> t;
  final Color color, moon;
  final double moonR;
  _TiltedOrbitPainter(this.t, this.color, this.moon, this.moonR)
    : super(repaint: t);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final a = size.width / 2 - moonR - 1, b = a * 0.2;
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(-0.16);
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: a * 2, height: b * 2),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = color,
    );
    final ang = t.value * 2 * math.pi;
    final p = Offset(math.cos(ang) * a, math.sin(ang) * b);
    final front = math.sin(ang) >= 0;
    final r = moonR * (front ? 1 : 0.75);
    canvas.drawCircle(
      p,
      r * 1.9,
      Paint()..color = moon.withValues(alpha: front ? 0.14 : 0.06),
    );
    canvas.drawCircle(
      p,
      r,
      Paint()..color = moon.withValues(alpha: front ? 1 : 0.45),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_TiltedOrbitPainter old) =>
      old.color != color || old.moon != moon;
}

/// A slow, tiny float, as if Orbi were breathing.
class _Bob extends StatefulWidget {
  final Widget child;
  const _Bob({required this.child});
  @override
  State<_Bob> createState() => _BobState();
}

class _BobState extends State<_Bob> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3600),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (still) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    child: widget.child,
    builder: (_, child) {
      final s = math.sin(_c.value * 2 * math.pi);
      return Transform.translate(
        offset: Offset(0, -1.5 - 1.5 * s),
        child: child,
      );
    },
  );
}
