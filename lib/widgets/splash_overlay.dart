// Animated launch splash, drawn over the first route.
//
// Timeline (~3s): the mark pops in, a focus ring sweeps around it while the
// centre icon steps through timer → notes → AI → done, ripples fire when the
// ring closes, the name rises in letter by letter, and finally the splash
// opens as a growing circular hole that reveals the app underneath.
// Tap anywhere to skip straight to the reveal.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_info.dart';
import '../theme/themes.dart';

// Fixed navy palette: the splash looks the same in light and dark mode and
// matches the native launch background (#0A1228), so there's no flash.
const _bgTop = Color(0xFF12224F);
const _bgMid = Color(0xFF0A1228);
const _bgEdge = Color(0xFF050915);
const _accent = Color(0xFF6E92DC);
const _accentBright = Color(0xFFA9C2F2);

const _total = Duration(milliseconds: 3000);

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
    duration: const Duration(seconds: 6),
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
  // Name and tagline.
  late final _word = _iv(0.22, 0.52);
  late final _tag = _iv(0.42, 0.60, Curves.easeOutCubic);
  // Exit: circular reveal + content lifts away.
  late final _exit = _iv(0.80, 1.0, Curves.easeInOutCubic);

  static const _icons = [
    Icons.timer_rounded,
    Icons.menu_book_rounded,
    Icons.auto_awesome_rounded,
    Icons.check_rounded,
  ];

  @override
  void initState() {
    super.initState();
    _c.forward().whenComplete(_finish);
  }

  void _finish() {
    if (mounted) widget.onDone();
  }

  void _skip() {
    if (_c.value < 0.80) {
      _c.value = 0.80;
      _c.forward();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Respect "remove animations": a short fade instead of the full show.
    if (MediaQuery.of(context).disableAnimations &&
        _c.isAnimating &&
        _c.value < 0.8) {
      _c.value = 0.8;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    _drift.dispose();
    super.dispose();
  }

  int get _iconIndex {
    final r = _ring.value;
    if (r >= 0.999) return 3;
    if (r > 0.62) return 2;
    if (r > 0.30) return 1;
    return 0;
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
    final t = _drift.value * 2 * math.pi;
    final glow = _markFade.value;
    return Stack(
      fit: StackFit.expand,
      children: [
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: Alignment(0, -0.2),
              radius: 1.1,
              colors: [_bgTop, _bgMid, _bgEdge],
              stops: [0.0, 0.55, 1.0],
            ),
          ),
        ),
        _orb(
          Alignment(-0.7 + 0.15 * math.sin(t), -0.55 + 0.1 * math.cos(t)),
          320,
          0.18 * glow,
        ),
        _orb(
          Alignment(0.75 + 0.12 * math.cos(t), 0.6 + 0.12 * math.sin(t)),
          360,
          0.14 * glow,
        ),
      ],
    );
  }

  Widget _orb(Alignment a, double d, double alpha) => Align(
    alignment: a,
    child: Container(
      width: d,
      height: d,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [
            _accent.withValues(alpha: alpha),
            _accent.withValues(alpha: 0),
          ],
        ),
      ),
    ),
  );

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
                      child: Center(child: _iconBadge()),
                    ),
                  ),
                ),
              ),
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

  Widget _iconBadge() {
    final done = _iconIndex == 3;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
      width: 84,
      height: 84,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: done
              ? const [Color(0xFF7FA0E6), Color(0xFF3A5DB0)]
              : const [Color(0xFF2A4A9E), Color(0xFF16306F)],
        ),
        boxShadow: [
          BoxShadow(
            color: _accent.withValues(alpha: done ? 0.55 : 0.25),
            blurRadius: done ? 36 : 20,
          ),
        ],
      ),
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 280),
        switchInCurve: Curves.easeOutBack,
        switchOutCurve: Curves.easeIn,
        transitionBuilder: (child, anim) => FadeTransition(
          opacity: anim,
          child: ScaleTransition(
            scale: Tween(begin: 0.4, end: 1.0).animate(anim),
            child: RotationTransition(
              turns: Tween(begin: -0.12, end: 0.0).animate(anim),
              child: child,
            ),
          ),
        ),
        child: Icon(
          _icons[_iconIndex],
          key: ValueKey(_iconIndex),
          size: 40,
          color: wordmarkColor,
        ),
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
