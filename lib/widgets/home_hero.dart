// Home page: Orbi (2D, standing) on a little planet under the app's time-of-day
// sky, today's focus time on an orbit ring with a moon travelling round it,
// and today's goal. There is no card: the sky is the page background (see
// NightSky) and the planet's ground runs on under the rest of the page.
//
// Kept deliberately quiet: flat planet, thin lines, no big glows.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/theme_controller.dart';
import '../theme/sky_phase.dart';
import '../utils/format.dart';
import 'app_icon.dart';
import 'motion.dart';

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

class HomeHero extends StatelessWidget {
  final int todayMs;
  final int goalMs;
  final bool loading;

  /// The rest of the home page, laid out on the planet's ground.
  final List<Widget> below;

  const HomeHero({
    super.key,
    required this.todayMs,
    required this.goalMs,
    required this.loading,
    this.below = const [],
  });

  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    final phase = context.select<ThemeController, SkyPhase>((t) => t.skyPhase);
    final look = _lookFor(phase);
    final progress = goalMs <= 0 ? 0.0 : (todayMs / goalMs).clamp(0.0, 1.0);
    final pct = (progress * 100).round();
    final done = !loading && progress >= 1;
    final w = MediaQuery.sizeOf(context).width;
    final h = w * 1.12;

    // The planet's highest point is a little right of centre, where Orbi sits.
    final horizon = h * 0.36;
    final planetR = w * 1.05;
    final planetC = Offset(w * 0.62, horizon + planetR);
    // Height of the planet's surface at x (it curves away at the sides).
    double surfaceY(double x) {
      final dx = x - planetC.dx;
      return planetC.dy - math.sqrt(planetR * planetR - dx * dx);
    }

    final ringD = w * 0.46;
    final ringC = Offset(w * 0.5, horizon + rs(24) + ringD / 2);

    // orbi_front.png (Paul's 2D art) is square; the feet are ~93% down and
    // the body is centred.
    final orbiW = w * 0.30;
    final orbiH = orbiW;
    final orbiX = w * 0.77;
    final orbiTop = surfaceY(orbiX) - orbiH * 0.93;

    // No SafeArea: the page scrolls up under the status bar over the one
    // continuous sky and softly fades out there, instead of being cut off at
    // a hard edge.
    final top = MediaQuery.paddingOf(context).top;
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (r) => LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: const [Color(0x00000000), Color(0xFF000000)],
        stops: [top * 0.6 / r.height, (top + rs(16)) / r.height],
      ).createShader(r),
      child: SingleChildScrollView(
        padding: EdgeInsets.only(top: top),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: h,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _PlanetPainter(
                        center: planetC,
                        radius: planetR,
                        look: look,
                      ),
                    ),
                  ),

                  // Greeting + headline
                  Positioned(
                    left: rs(24),
                    right: w * 0.40,
                    top: rs(22),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _greeting(phase),
                          style: TextStyle(
                            color: look.textMuted,
                            fontSize: rs(13),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        SizedBox(height: rs(4)),
                        Text(
                          done ? '오늘 목표를\n달성했어요' : _headline(phase),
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
                      value: loading ? 0 : progress,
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
                                  if (loading)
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
                                      value: todayMs,
                                      format: (v) => formatMs(v.round()),
                                      style: TextStyle(
                                        color: look.text,
                                        fontSize: rs(24).clamp(0, 32),
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  Text(
                                    ' / ${goalMs ~/ 3600000}h',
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
                    left: orbiX - orbiW * 0.5,
                    top: orbiTop,
                    width: orbiW,
                    height: orbiH,
                    child: const _Bob(
                      child: Image(
                        image: AssetImage('assets/orbi/orbi_front.png'),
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
                              loading
                                  ? '오늘의 목표 불러오는 중...'
                                  : '오늘의 목표 ${_hoursKo(goalMs)}  ·  '
                                        '${todayMs == 0 ? '아직 시작 전' : '$pct%'}',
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
            // The planet's ground, under the rest of the page.
            Container(
              color: look.planetBottom,
              padding: EdgeInsets.fromLTRB(rs(24), rs(8), rs(24), rs(48)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: below,
              ),
            ),
          ],
        ),
      ),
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
