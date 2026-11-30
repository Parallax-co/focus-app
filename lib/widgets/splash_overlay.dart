// Animated launch splash, drawn over the first route, built from Paul's
// "A Better Learning Journey" artwork: Orbi sitting on the moon inside a
// glowing orbit, Earth's horizon below.
//
// Layers: the sky art (assets/splash/sky.jpg, ring and moon baked in), then
// a light comet that travels round the ring (behind Orbi on the far side,
// in front on the near side), twinkling star glints, a fresh shooting star,
// Orbi (assets/splash/orbi_3d.png) dropping onto the moon and bobbing, the
// name rising letter by letter, the tagline, and a loading bar that fills.
// Everything is placed in the art's own pixel space so it lines up on any
// screen. The splash finally opens as a growing circular hole that reveals
// the app. Tap anywhere to skip to the reveal.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_info.dart';
import '../theme/themes.dart';

const _skyAsset = 'assets/splash/sky.jpg';
const _orbiAsset = 'assets/splash/orbi_3d.png';

// Size of the sky art; all positions below are in these pixels.
const _artW = 840.0;
const _artH = 1873.0;

// The glowing orbit baked into the art, as a rotated ellipse.
const _ringCenter = Offset(418.3, 793.5);
const _ringA = 316.3; // semi-major
const _ringB = 97.5; // semi-minor
const _ringTilt = -20.35 * math.pi / 180;

// Orbi's box in art pixels (the PNG has empty margins round the figure).
const _orbiRect = Rect.fromLTWH(160, 470, 496, 453);

// Native launch background, so there's no flash before the art loads.
const _launchBg = Color(0xFF0A1228);

const _total = Duration(milliseconds: 3600);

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
  // Free-running clock for the comet, twinkles and Orbi's bob.
  late final AnimationController _loop = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 12),
  )..repeat();

  bool _started = false;

  Animation<double> _iv(double a, double b, [Curve curve = Curves.linear]) =>
      CurvedAnimation(parent: _c, curve: Interval(a, b, curve: curve));

  late final _skyIn = _iv(0.0, 0.14, Curves.easeOut);
  late final _zoom = _iv(0.0, 0.86, Curves.easeOutCubic);
  late final _orbiIn = _iv(0.10, 0.34, Curves.easeOutBack);
  late final _orbiFade = _iv(0.10, 0.20, Curves.easeOut);
  late final _comet = _iv(0.12, 0.24, Curves.easeOut);
  late final _shoot = _iv(0.30, 0.52);
  late final _word = _iv(0.32, 0.56);
  late final _tag = _iv(0.48, 0.62, Curves.easeOutCubic);
  late final _barIn = _iv(0.50, 0.58, Curves.easeOut);
  late final _bar = _iv(0.50, 0.86, Curves.easeInOutCubic);
  late final _exit = _iv(0.86, 1.0, Curves.easeInOutCubic);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      // Start once both images are decoded (or after a short wait anyway).
      Future.wait([
        precacheImage(const AssetImage(_skyAsset), context),
        precacheImage(const AssetImage(_orbiAsset), context),
      ]).timeout(const Duration(seconds: 2), onTimeout: () => []).whenComplete(
        () {
          if (mounted) _c.forward().whenComplete(_finish);
        },
      );
    }
    // Respect "remove animations": a short fade instead of the full show.
    if (MediaQuery.of(context).disableAnimations && _c.value < 0.86) {
      _c.value = 0.86;
    }
  }

  void _finish() {
    if (mounted) widget.onDone();
  }

  void _skip() {
    if (_c.value < 0.86) {
      _c.value = 0.86;
      _c.forward().whenComplete(_finish);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    _loop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _skip,
        child: AnimatedBuilder(
          animation: Listenable.merge([_c, _loop]),
          builder: (context, _) {
            final size = MediaQuery.sizeOf(context);
            final exit = _exit.value;
            final maxR =
                math.sqrt(size.width * size.width + size.height * size.height) /
                        2 +
                    40;
            return AnnotatedRegion<SystemUiOverlayStyle>(
              value: SystemUiOverlayStyle.light,
              child: IgnorePointer(
                ignoring: exit > 0.5,
                child: ClipPath(
                  clipper: _HoleClipper(exit * maxR),
                  child: Material(
                    color: _launchBg,
                    child: Opacity(
                      opacity: (1 - exit * 1.4).clamp(0.0, 1.0),
                      child: Transform.scale(
                        scale: 1 + exit * 0.12,
                        child: _scene(size),
                      ),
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

  Widget _scene(Size size) {
    // Cover-fit the art and map its pixels onto the screen.
    final s = math.max(size.width / _artW, size.height / _artH);
    final dx = (size.width - _artW * s) / 2;
    final dy = (size.height - _artH * s) / 2;
    Rect place(Rect r) => Rect.fromLTWH(
          dx + r.left * s,
          dy + r.top * s,
          r.width * s,
          r.height * s,
        );
    Offset at(double x, double y) => Offset(dx + x * s, dy + y * s);

    final t = _loop.value * 12; // seconds, loops every 12 s
    final zoom = 1.06 - 0.06 * _zoom.value;

    // Orbi drops onto the moon, then bobs gently.
    final drop = (1 - _orbiIn.value) * -90 * s;
    final bob = math.sin(t * 2 * math.pi / 3) * 5 * s * _orbiFade.value;
    final orbiBox = place(_orbiRect).shift(Offset(0, drop + bob));

    final cometPainter = _CometPainter(
      t: t,
      fade: _comet.value,
      s: s,
      origin: Offset(dx, dy),
    );

    return Transform.scale(
      scale: zoom,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Opacity(
            opacity: _skyIn.value,
            child: Image.asset(
              _skyAsset,
              fit: BoxFit.cover,
              alignment: Alignment.center,
              gaplessPlayback: true,
            ),
          ),
          CustomPaint(
            painter: _SparklePainter(
              t: t,
              fade: _skyIn.value,
              shoot: _shoot.value,
              s: s,
              origin: Offset(dx, dy),
            ),
          ),
          CustomPaint(painter: cometPainter.copyWith(front: false)),
          Positioned.fromRect(
            rect: orbiBox,
            child: Opacity(
              opacity: _orbiFade.value,
              child: Image.asset(_orbiAsset, fit: BoxFit.contain),
            ),
          ),
          CustomPaint(painter: cometPainter.copyWith(front: true)),
          Positioned(
            left: 0,
            right: 0,
            top: at(0, 1040).dy,
            child: _wordmark(s),
          ),
          Positioned(
            left: 0,
            right: 0,
            top: at(0, 1170).dy,
            child: _tagline(s),
          ),
          Positioned.fromRect(
            rect: place(const Rect.fromLTWH(322, 1388, 196, 10)),
            child: _loadingBar(),
          ),
        ],
      ),
    );
  }

  // Each letter rises and fades in, staggered.
  Widget _wordmark(double s) {
    final chars = appName.characters.toList();
    final n = chars.length;
    final w = _word.value;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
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
                  offset: Offset(0, 22 * (1 - e)),
                  child: Text(
                    chars[i],
                    style: TextStyle(
                      fontSize: 112 * s,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                      letterSpacing: -1.5 * s,
                      height: 1.0,
                      shadows: [
                        Shadow(
                          color: const Color(0xFF7FA6FF)
                              .withValues(alpha: 0.45 * e),
                          blurRadius: 24,
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
      ],
    );
  }

  Widget _tagline(double s) {
    final v = _tag.value;
    return Opacity(
      opacity: v,
      child: Transform.translate(
        offset: Offset(0, 10 * (1 - v)),
        child: Text(
          appTagline,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 30 * s,
            height: 1.45,
            color: wordmarkColor.withValues(alpha: 0.72),
            fontWeight: FontWeight.w500,
            letterSpacing: 0.5 + 1.0 * v,
          ),
        ),
      ),
    );
  }

  Widget _loadingBar() {
    final p = _bar.value;
    return Opacity(
      opacity: _barIn.value,
      child: LayoutBuilder(
        builder: (context, box) {
          final h = box.maxHeight;
          return Stack(
            children: [
              Container(
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(h),
                ),
              ),
              Container(
                width: math.max(h, box.maxWidth * p),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(h),
                  gradient: const LinearGradient(
                    colors: [Colors.white, Color(0xFF8FB0FF)],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF8FB0FF).withValues(alpha: 0.7),
                      blurRadius: 10,
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// A bright comet travelling round the baked-in orbit, once every 3 s, with
/// a fading tail. Paints either the far half of the ring (drawn behind Orbi)
/// or the near half (in front).
class _CometPainter extends CustomPainter {
  final double t, fade, s;
  final Offset origin;
  final bool front;
  _CometPainter({
    required this.t,
    required this.fade,
    required this.s,
    required this.origin,
    this.front = false,
  });

  _CometPainter copyWith({required bool front}) => _CometPainter(
        t: t,
        fade: fade,
        s: s,
        origin: origin,
        front: front,
      );

  // Point on the ring at parametric angle [a]; sin(a) > 0 is the near side.
  Offset _ring(double a) {
    final x = _ringA * math.cos(a), y = _ringB * math.sin(a);
    final c = math.cos(_ringTilt), sn = math.sin(_ringTilt);
    final p = _ringCenter + Offset(x * c - y * sn, x * sn + y * c);
    return origin + p * s;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (fade <= 0) return;
    // Clockwise on screen, setting off from the baked-in dot.
    final head = 0.68 + t * 2 * math.pi / 3;
    const tail = 14;
    final glow = Paint()
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
    final dot = Paint();
    for (var i = tail; i >= 0; i--) {
      final a = head - i * 0.045;
      if ((math.sin(a) > 0) != front) continue;
      final p = _ring(a);
      final k = 1 - i / (tail + 1);
      final r = (2.0 + 9.0 * k * k) * s;
      glow.color = const Color(0xFF9FC0FF).withValues(alpha: 0.55 * k * fade);
      canvas.drawCircle(p, r * 2.2, glow);
      dot.color = Colors.white.withValues(alpha: 0.9 * k * fade);
      canvas.drawCircle(p, r, dot);
    }
  }

  @override
  bool shouldRepaint(_CometPainter old) =>
      old.t != t || old.fade != fade || old.s != s || old.front != front;
}

/// Glints on the big stars in the art, and a fresh shooting star.
class _SparklePainter extends CustomPainter {
  final double t, fade, shoot, s;
  final Offset origin;
  _SparklePainter({
    required this.t,
    required this.fade,
    required this.shoot,
    required this.s,
    required this.origin,
  });

  // The four-point stars painted into the art.
  static const _glints = [
    Offset(177, 125),
    Offset(717, 152),
    Offset(185, 413),
    Offset(117, 1298),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final glow = Paint()
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);
    final line = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 1.4;
    for (var i = 0; i < _glints.length; i++) {
      final p = origin + _glints[i] * s;
      final tw = 0.5 + 0.5 * math.sin(t * 2 * math.pi / 2.6 + i * 1.7);
      final a = fade * tw;
      glow.color = const Color(0xFFBFD3FF).withValues(alpha: 0.55 * a);
      canvas.drawCircle(p, 7 * s + 4, glow);
      final r = (14 + 14 * tw) * s;
      line.color = Colors.white.withValues(alpha: 0.85 * a);
      canvas.drawLine(p - Offset(r, 0), p + Offset(r, 0), line);
      canvas.drawLine(p - Offset(0, r), p + Offset(0, r), line);
    }

    // One shooting star streaking down-left across the upper sky.
    if (shoot > 0 && shoot < 1) {
      final from = origin + const Offset(760, 470) * s;
      final to = origin + const Offset(330, 700) * s;
      final e = Curves.easeOutCubic.transform(shoot);
      final head = Offset.lerp(from, to, e)!;
      final tail = Offset.lerp(from, to, math.max(0, e - 0.35))!;
      final f = math.sin(shoot * math.pi);
      canvas.drawLine(
        tail,
        head,
        Paint()
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round
          ..shader = ui.Gradient.linear(tail, head, [
            Colors.white.withValues(alpha: 0),
            Colors.white.withValues(alpha: 0.9 * f),
          ]),
      );
      canvas.drawCircle(
        head,
        3,
        Paint()
          ..color = Colors.white.withValues(alpha: f)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
      );
    }
  }

  @override
  bool shouldRepaint(_SparklePainter old) =>
      old.t != t || old.fade != fade || old.shoot != shoot || old.s != s;
}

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
