// Orbi, the study companion: a round white astronaut with a navy visor,
// a blue cape and a little planet circling on an orbit ring. Drawn entirely
// in code so it stays crisp at any size and can animate:
//   • idle float, cape sway, antenna wobble, blinking and the orbiting planet
//   • a springy pop-in when it first appears
//   • a smooth morph (with a small squash-and-bounce) when mood or activity
//     changes, so Orbi reacts live to what the user does
// Respects the system "reduce motion" setting (holds a still pose).
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../utils/format.dart';
import 'common.dart';
import 'motion.dart';

enum OrbiMood { normal, happy, focused, surprised, tired, proud }

enum OrbiActivity { none, studying, planning, reviewing, achieving, resting, waving }

class Orbi extends StatefulWidget {
  final double size;
  final OrbiMood mood;
  final OrbiActivity activity;

  /// True when Orbi sits on a navy/dark surface, so its little extras
  /// (z's, sparkle outlines) are drawn light instead of navy.
  final bool onDark;

  /// Delay before the pop-in, for staggering with surrounding content.
  final Duration delay;

  const Orbi({
    super.key,
    this.size = 120,
    this.mood = OrbiMood.normal,
    this.activity = OrbiActivity.none,
    this.onDark = false,
    this.delay = Duration.zero,
  });

  @override
  State<Orbi> createState() => _OrbiState();
}

class _OrbiState extends State<Orbi> with TickerProviderStateMixin {
  late final AnimationController _loop = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 6),
  );
  late final AnimationController _enter = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 750),
  );
  late final AnimationController _morph = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
    value: 1,
  );

  late OrbiMood _fromMood = widget.mood;
  late OrbiMood _toMood = widget.mood;
  late OrbiActivity _fromAct = widget.activity;
  late OrbiActivity _toAct = widget.activity;
  bool _still = false;

  @override
  void initState() {
    super.initState();
    Future.delayed(widget.delay, () {
      if (!mounted) return;
      if (_still) {
        _enter.value = 1;
      } else {
        _enter.forward();
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = reduceMotion(context);
    if (_still) {
      _loop.stop();
      _loop.value = 0.1;
      _enter.value = 1;
    } else if (!_loop.isAnimating) {
      _loop.repeat();
    }
  }

  @override
  void didUpdateWidget(Orbi old) {
    super.didUpdateWidget(old);
    if (widget.mood != _toMood || widget.activity != _toAct) {
      _fromMood = _toMood;
      _fromAct = _toAct;
      _toMood = widget.mood;
      _toAct = widget.activity;
      if (_still) {
        _morph.value = 1;
      } else {
        _morph.forward(from: 0);
      }
    }
  }

  @override
  void dispose() {
    _loop.dispose();
    _enter.dispose();
    _morph.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final extra = widget.onDark ? const Color(0xFFD6E4FF) : context.colors.primary;
    return Semantics(
      label: 'Orbi',
      child: RepaintBoundary(
        child: SizedBox.square(
          dimension: widget.size,
          child: CustomPaint(
            painter: _OrbiPainter(
              loop: _loop,
              enter: _enter,
              morph: _morph,
              fromMood: _fromMood,
              toMood: _toMood,
              fromAct: _fromAct,
              toAct: _toAct,
              extra: extra,
            ),
          ),
        ),
      ),
    );
  }
}

/// Orbi above a title and a line of text — for empty states.
class OrbiEmpty extends StatelessWidget {
  final OrbiMood mood;
  final OrbiActivity activity;
  final String title;
  final String? subtitle;
  final double size;
  const OrbiEmpty({
    super.key,
    required this.title,
    this.subtitle,
    this.mood = OrbiMood.normal,
    this.activity = OrbiActivity.none,
    this.size = 120,
  });

  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    final colors = context.colors;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Orbi(size: rs(size), mood: mood, activity: activity),
      SizedBox(height: rs(6)),
      FadeSlideIn(
        index: 2,
        child: Text(title,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: rs(15), fontWeight: FontWeight.w700, color: colors.text)),
      ),
      if (subtitle != null) ...[
        SizedBox(height: rs(4)),
        FadeSlideIn(
          index: 3,
          child: Text(subtitle!,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: rs(13), color: colors.textFaint, height: 1.45)),
        ),
      ],
    ]);
  }
}

/// A small speech bubble with a tail pointing down at Orbi. Cross-fades
/// when the text changes.
class OrbiBubble extends StatelessWidget {
  final String text;
  final bool onDark;
  const OrbiBubble(this.text, {super.key, this.onDark = false});

  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    final colors = context.colors;
    final bg = onDark ? const Color(0x24FFFFFF) : colors.surface;
    final fg = onDark ? colors.onPrimary : colors.text;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 320),
      switchInCurve: Curves.easeOutBack,
      transitionBuilder: (child, a) => FadeTransition(
        opacity: a,
        child: ScaleTransition(scale: Tween(begin: 0.85, end: 1.0).animate(a), child: child),
      ),
      child: Column(
        key: ValueKey(text),
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: EdgeInsets.symmetric(horizontal: rs(14), vertical: rs(9)),
            decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(rs(16))),
            child: Text(text,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: rs(13), fontWeight: FontWeight.w700, color: fg)),
          ),
          CustomPaint(size: Size(rs(14), rs(7)), painter: _TailPainter(bg)),
        ],
      ),
    );
  }
}

class _TailPainter extends CustomPainter {
  final Color color;
  _TailPainter(this.color);
  @override
  void paint(Canvas canvas, Size s) {
    canvas.drawPath(
      Path()
        ..moveTo(0, 0)
        ..lineTo(s.width, 0)
        ..lineTo(s.width / 2, s.height)
        ..close(),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_TailPainter old) => old.color != color;
}

// ─── Painter ──────────────────────────────────────────────────────────────

const _tau = math.pi * 2;
const _white = Color(0xFFFFFFFF);
const _shade = Color(0xFFC9D5EA);
const _outline = Color(0xFF1E3F8F);
const _visorTop = Color(0xFF101E42);
const _visorBottom = Color(0xFF22479C);
const _glow = Color(0xFFCFE6FF);
const _gold = Color(0xFFFFCF5C);
const _capeTop = Color(0xFF4F82F2);
const _capeBottom = Color(0xFF2A55BE);
const _ringColor = Color(0xFF8FB0F0);
const _blush = Color(0xFFFF8FB8);

double _lerp(double a, double b, double t) => a + (b - a) * t;
Offset _lerpO(Offset a, Offset b, double t) => Offset.lerp(a, b, t)!;
Color _a(Color c, double o) => c.withValues(alpha: c.a * o.clamp(0.0, 1.0));

class _Arms {
  final Offset left, right;
  final double lAngle, rAngle;
  const _Arms(this.left, this.right, this.lAngle, this.rAngle);
}

_Arms _armsFor(OrbiActivity a) => switch (a) {
      OrbiActivity.studying => const _Arms(Offset(68, 150), Offset(132, 150), 0.9, -0.9),
      OrbiActivity.planning => const _Arms(Offset(62, 148), Offset(152, 134), 0.7, -0.2),
      OrbiActivity.reviewing => const _Arms(Offset(48, 134), Offset(150, 126), 0.25, -0.9),
      OrbiActivity.achieving => const _Arms(Offset(48, 134), Offset(156, 86), 0.25, -2.4),
      OrbiActivity.resting => const _Arms(Offset(54, 142), Offset(146, 142), 0.5, -0.5),
      OrbiActivity.waving => const _Arms(Offset(48, 134), Offset(158, 84), 0.25, -2.6),
      OrbiActivity.none => const _Arms(Offset(48, 134), Offset(152, 134), 0.25, -0.25),
    };

double _tiltFor(OrbiMood m, OrbiActivity a) {
  if (a == OrbiActivity.resting) return 0.08;
  return switch (m) {
    OrbiMood.proud => -0.07,
    OrbiMood.tired => 0.06,
    OrbiMood.surprised => -0.02,
    OrbiMood.happy => -0.03,
    _ => 0,
  };
}

class _OrbiPainter extends CustomPainter {
  final Animation<double> loop, enter, morph;
  final OrbiMood fromMood, toMood;
  final OrbiActivity fromAct, toAct;
  final Color extra;

  _OrbiPainter({
    required this.loop,
    required this.enter,
    required this.morph,
    required this.fromMood,
    required this.toMood,
    required this.fromAct,
    required this.toAct,
    required this.extra,
  }) : super(repaint: Listenable.merge([loop, enter, morph]));

  double _moodW(OrbiMood m, double k) => (toMood == m ? k : 0) + (fromMood == m ? 1 - k : 0);
  double _actW(OrbiActivity a, double k) => (toAct == a ? k : 0) + (fromAct == a ? 1 - k : 0);

  @override
  void paint(Canvas canvas, Size size) {
    final e = enter.value;
    if (e <= 0) return;
    final t = loop.value;
    final k = Curves.easeInOutCubic.transform(morph.value);
    final u = size.width / 200;
    canvas.save();
    canvas.scale(u);

    final restW = _actW(OrbiActivity.resting, k);
    final bob = math.sin(_tau * t * 2) * _lerp(4, 1.6, restW);
    final pop = Curves.easeOutBack.transform(e);
    final squash = math.sin(math.pi * morph.value) * 0.07;
    final tilt = _lerp(_tiltFor(fromMood, fromAct), _tiltFor(toMood, toAct), k) +
        math.sin(_tau * t) * 0.015;

    // Ground shadow (shrinks as Orbi floats up).
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(100, 190), width: 66 - bob * 2, height: 9),
      Paint()
        ..color = _a(_outline, 0.16 * e)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );

    canvas.save();
    canvas.translate(100, 118 + bob);
    canvas.rotate(tilt);
    canvas.scale(pop * (1 + squash), pop * (1 - squash));
    canvas.translate(-100, -118);

    // Orbiting planet angle; it's "behind" while on the upper half.
    final theta = _tau * t;
    final planetBehind = math.sin(theta) < 0;

    _ring(canvas, back: true);
    if (planetBehind) _planet(canvas, theta);
    _cape(canvas, t);
    _feet(canvas);

    final arms = _Arms(
      _lerpO(_armsFor(fromAct).left, _armsFor(toAct).left, k),
      _lerpO(_armsFor(fromAct).right, _armsFor(toAct).right, k),
      _lerp(_armsFor(fromAct).lAngle, _armsFor(toAct).lAngle, k),
      _lerp(_armsFor(fromAct).rAngle, _armsFor(toAct).rAngle, k),
    );
    // Raised-arm wave when achieving or saying hi.
    final wave = math.sin(_tau * t * 3) * 0.12 * _actW(OrbiActivity.achieving, k) +
        math.sin(_tau * t * 9) * 0.38 * _actW(OrbiActivity.waving, k);
    _arm(canvas, arms.left, arms.lAngle);
    _body(canvas);
    _visor(canvas);

    // Face: cross-fade from the old expression to the new one.
    final blink = _blink(t);
    if (k < 1) _face(canvas, fromMood, fromAct, 1 - k, blink, t);
    _face(canvas, toMood, toAct, k, blink, t);

    _antenna(canvas, t, _moodW(OrbiMood.proud, k) + _actW(OrbiActivity.achieving, k));

    _ring(canvas, back: false);
    if (!planetBehind) _planet(canvas, theta);

    // Props in front.
    for (final a in OrbiActivity.values) {
      final w = _actW(a, k);
      if (w <= 0.01) continue;
      _prop(canvas, a, w, t, arms);
    }
    _arm(canvas, arms.right, arms.rAngle + wave);

    canvas.restore();

    // Extras drawn upright, outside the tilt.
    final sparkleW = math.max(_moodW(OrbiMood.proud, k), _actW(OrbiActivity.achieving, k) * 0.8) * e;
    if (sparkleW > 0.01) _sparkles(canvas, t, sparkleW);
    final zW = math.max(restW, _moodW(OrbiMood.tired, k) * 0.7) * e;
    if (zW > 0.01) _zzz(canvas, t, zW, many: restW > 0.5);
    final surpriseW = _moodW(OrbiMood.surprised, k) * e;
    if (surpriseW > 0.01) _surpriseMarks(canvas, t, surpriseW);

    canvas.restore();
  }

  double _blink(double t) {
    // Two blinks per 6 s loop, the second a quick double.
    double one(double at) {
      final d = (t - at).abs();
      return d < 0.012 ? math.cos(d / 0.012 * math.pi / 2) : 0;
    }

    final b = math.max(one(0.31), math.max(one(0.78), one(0.815)));
    return 1 - b * 0.92;
  }

  // ── Parts ──

  void _ring(Canvas canvas, {required bool back}) {
    canvas.save();
    canvas.translate(100, 126);
    canvas.rotate(-0.2);
    final rect = Rect.fromCenter(center: Offset.zero, width: 184, height: 42);
    canvas.drawArc(
      rect,
      back ? math.pi : 0,
      math.pi,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.4
        ..strokeCap = StrokeCap.round
        ..color = _a(_ringColor, back ? 0.5 : 0.95),
    );
    canvas.restore();
  }

  void _planet(Canvas canvas, double theta) {
    final behind = math.sin(theta) < 0;
    const rot = -0.2;
    final x = 92 * math.cos(theta), y = 21 * math.sin(theta);
    final p = Offset(
      100 + x * math.cos(rot) - y * math.sin(rot),
      126 + x * math.sin(rot) + y * math.cos(rot),
    );
    final r = behind ? 4.2 : 5.6;
    canvas.drawCircle(
      p,
      r * 1.9,
      Paint()
        ..color = _a(_gold, behind ? 0.18 : 0.35)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    canvas.drawCircle(p, r, Paint()..color = behind ? _a(_gold, 0.7) : _gold);
    canvas.drawCircle(p + Offset(-r * 0.35, -r * 0.35), r * 0.32, Paint()..color = _a(_white, 0.8));
  }

  void _cape(Canvas canvas, double t) {
    final s1 = math.sin(_tau * t * 3) * 4;
    final s2 = math.sin(_tau * t * 3 + 1.4) * 4;
    final path = Path()
      ..moveTo(64, 118)
      ..quadraticBezierTo(48 + s1 * 0.4, 150, 42 + s1, 178)
      ..quadraticBezierTo(60, 186 + s2 * 0.6, 78, 180 + s1 * 0.3)
      ..quadraticBezierTo(100, 190 + s1 * 0.6, 122, 181 + s2 * 0.3)
      ..quadraticBezierTo(141, 187 + s1 * 0.5, 158 + s2, 177)
      ..quadraticBezierTo(152 + s2 * 0.4, 150, 136, 118)
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [_capeTop, _capeBottom],
        ).createShader(const Rect.fromLTWH(40, 118, 120, 72)),
    );
    // Light edge so the cape reads on navy backgrounds too.
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeJoin = StrokeJoin.round
        ..color = const Color(0x5596B8FF),
    );
    // Soft fold lines.
    final fold = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..color = const Color(0x33FFFFFF);
    canvas.drawPath(
        Path()
          ..moveTo(58, 150)
          ..quadraticBezierTo(54 + s1 * 0.5, 165, 56 + s1 * 0.8, 178),
        fold);
    canvas.drawPath(
        Path()
          ..moveTo(142, 150)
          ..quadraticBezierTo(146 + s2 * 0.5, 165, 144 + s2 * 0.8, 178),
        fold);
  }

  Paint _whitePaint(Rect r) => Paint()
    ..shader = const RadialGradient(
      center: Alignment(-0.4, -0.5),
      radius: 1.05,
      colors: [_white, Color(0xFFF0F4FB), _shade],
      stops: [0, 0.55, 1],
    ).createShader(r);

  Paint get _line => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.6
    ..color = _a(_outline, 0.22);

  void _feet(Canvas canvas) {
    for (final c in const [Offset(82, 168), Offset(118, 168)]) {
      final r = Rect.fromCenter(center: c, width: 24, height: 14);
      canvas.drawOval(r, _whitePaint(r));
      canvas.drawOval(r, _line);
    }
  }

  void _arm(Canvas canvas, Offset c, double angle) {
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(angle);
    final r = Rect.fromCenter(center: Offset.zero, width: 17, height: 24);
    canvas.drawOval(r, _whitePaint(r));
    canvas.drawOval(r, _line);
    canvas.restore();
  }

  void _body(Canvas canvas) {
    const c = Offset(100, 110);
    final r = Rect.fromCircle(center: c, radius: 55);
    canvas.drawCircle(c, 55, _whitePaint(r));
    canvas.drawCircle(c, 55, _line);
    // Rim light on the lower right.
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: 51),
      0.2,
      1.1,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..color = const Color(0x55FFFFFF),
    );
    // Side bolts of the helmet.
    for (final b in const [Offset(46, 102), Offset(154, 102)]) {
      canvas.drawCircle(b, 8, Paint()..color = const Color(0xFFB4C6EA));
      canvas.drawCircle(b, 8, _line);
      canvas.drawCircle(b, 3.4, Paint()..color = const Color(0xFF7F9AD3));
    }
    // Chest badge: a tiny orbit.
    canvas.drawCircle(const Offset(100, 147), 5.5, Paint()..color = _outline);
    canvas.save();
    canvas.translate(100, 147);
    canvas.rotate(-0.3);
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: 17, height: 6),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = _gold,
    );
    canvas.restore();
  }

  void _visor(Canvas canvas) {
    final rect = Rect.fromCenter(center: const Offset(100, 101), width: 82, height: 58);
    final rr = RRect.fromRectAndRadius(rect, const Radius.circular(27));
    canvas.drawRRect(
      rr,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [_visorTop, _visorBottom],
        ).createShader(rect),
    );
    canvas.drawRRect(
      rr,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = const Color(0xFF0B1530),
    );
    // Glossy reflection.
    canvas.drawArc(
      rect.deflate(6),
      math.pi * 1.08,
      math.pi * 0.32,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round
        ..color = const Color(0x40FFFFFF),
    );
    canvas.drawCircle(const Offset(128, 82), 2.4, Paint()..color = const Color(0x55FFFFFF));
  }

  void _face(Canvas canvas, OrbiMood mood, OrbiActivity act, double o, double blink, double t) {
    if (o <= 0.01) return;
    final glow = Paint()
      ..color = _a(_glow, 0.55 * o)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.6);
    final fill = Paint()..color = _a(_glow, o);
    Paint stroke(double w) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = _a(_glow, o);
    Paint strokeGlow(double w) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w + 2
      ..strokeCap = StrokeCap.round
      ..color = _a(_glow, 0.4 * o)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.4);

    // Where Orbi is looking.
    final look = switch (act) {
      OrbiActivity.studying => const Offset(0, 4),
      OrbiActivity.planning => const Offset(-4, 3),
      OrbiActivity.reviewing => const Offset(4, 1),
      OrbiActivity.achieving => const Offset(3, -3),
      OrbiActivity.waving => const Offset(2, -1),
      _ => Offset(math.sin(_tau * t) * 1.5, 0),
    };
    final l = const Offset(86, 99) + look, r = const Offset(114, 99) + look;

    void glowLine(Path p, double w) {
      canvas.drawPath(p, strokeGlow(w));
      canvas.drawPath(p, stroke(w));
    }

    void oval(Offset c, double w, double h) {
      final rect = Rect.fromCenter(center: c, width: w, height: h);
      canvas.drawOval(rect.inflate(1.5), glow);
      canvas.drawOval(rect, fill);
    }

    Path arcUp(Offset c, double w, double h) => Path()
      ..moveTo(c.dx - w / 2, c.dy + h / 2)
      ..quadraticBezierTo(c.dx, c.dy - h, c.dx + w / 2, c.dy + h / 2);
    Path arcDown(Offset c, double w, double h) => Path()
      ..moveTo(c.dx - w / 2, c.dy - h / 2)
      ..quadraticBezierTo(c.dx, c.dy + h, c.dx + w / 2, c.dy - h / 2);

    void cheeks() {
      final p = Paint()
        ..color = _a(_blush, 0.5 * o)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5);
      canvas.drawOval(Rect.fromCenter(center: const Offset(75, 113), width: 10, height: 6), p);
      canvas.drawOval(Rect.fromCenter(center: const Offset(125, 113), width: 10, height: 6), p);
    }

    final mouthC = Offset(100, 116) + look * 0.5;

    if (act == OrbiActivity.resting) {
      glowLine(arcDown(l, 13, 5), 3);
      glowLine(arcDown(r, 13, 5), 3);
      canvas.drawOval(Rect.fromCenter(center: mouthC + const Offset(0, 1), width: 5, height: 4), fill);
      cheeks();
      return;
    }

    switch (mood) {
      case OrbiMood.normal:
        oval(l, 10, 14 * blink);
        oval(r, 10, 14 * blink);
        glowLine(arcDown(mouthC, 12, 4), 2.6);
      case OrbiMood.happy:
        glowLine(arcUp(l, 13, 7), 3.6);
        glowLine(arcUp(r, 13, 7), 3.6);
        final m = Path()
          ..moveTo(mouthC.dx - 8, mouthC.dy - 2)
          ..quadraticBezierTo(mouthC.dx, mouthC.dy + 11, mouthC.dx + 8, mouthC.dy - 2)
          ..close();
        canvas.drawPath(m, glow);
        canvas.drawPath(m, fill);
        cheeks();
      case OrbiMood.focused:
        oval(l + const Offset(0, 1), 11, 9 * blink);
        oval(r + const Offset(0, 1), 11, 9 * blink);
        glowLine(
            Path()
              ..moveTo(l.dx - 7, l.dy - 10)
              ..lineTo(l.dx + 6, l.dy - 7),
            2.6);
        glowLine(
            Path()
              ..moveTo(r.dx + 7, r.dy - 10)
              ..lineTo(r.dx - 6, r.dy - 7),
            2.6);
        glowLine(
            Path()
              ..moveTo(mouthC.dx - 5, mouthC.dy + 1)
              ..lineTo(mouthC.dx + 5, mouthC.dy + 1),
            2.6);
      case OrbiMood.surprised:
        final s = 1 + math.sin(_tau * t * 4) * 0.04;
        oval(l, 14 * s, 15 * s * blink);
        oval(r, 14 * s, 15 * s * blink);
        if (blink > 0.6) {
          final pupil = Paint()..color = _a(_visorTop, o);
          canvas.drawCircle(l + const Offset(1, 1), 2.6, pupil);
          canvas.drawCircle(r + const Offset(1, 1), 2.6, pupil);
        }
        canvas.drawCircle(mouthC + const Offset(0, 2), 4, strokeGlow(2.4));
        canvas.drawCircle(mouthC + const Offset(0, 2), 4, stroke(2.4));
      case OrbiMood.tired:
        // Heavy lids: lower half of each eye, with a lid line on top.
        for (final c in [l + const Offset(0, 2), r + const Offset(0, 2)]) {
          final rect = Rect.fromCenter(center: c, width: 12, height: 11);
          final half = Path()..addArc(rect, 0, math.pi);
          canvas.drawPath(half, glow);
          canvas.drawPath(half, fill);
          glowLine(
              Path()
                ..moveTo(c.dx - 7, c.dy - 0.5)
                ..lineTo(c.dx + 7, c.dy + 0.5),
              2.4);
        }
        glowLine(
            Path()
              ..moveTo(mouthC.dx - 6, mouthC.dy + 1)
              ..quadraticBezierTo(mouthC.dx - 3, mouthC.dy - 2, mouthC.dx, mouthC.dy + 1)
              ..quadraticBezierTo(mouthC.dx + 3, mouthC.dy + 4, mouthC.dx + 6, mouthC.dy + 1),
            2.2);
      case OrbiMood.proud:
        glowLine(arcUp(l + const Offset(0, -1), 13, 5), 3.4);
        glowLine(arcUp(r + const Offset(0, -1), 13, 5), 3.4);
        glowLine(
            Path()
              ..moveTo(mouthC.dx - 9, mouthC.dy - 1)
              ..quadraticBezierTo(mouthC.dx + 1, mouthC.dy + 8, mouthC.dx + 10, mouthC.dy - 3),
            3);
        cheeks();
    }
  }

  void _antenna(Canvas canvas, double t, double shine) {
    final sway = math.sin(_tau * t * 3 + 0.6) * 2;
    final tip = Offset(100 + sway, 40);
    canvas.drawPath(
      Path()
        ..moveTo(100, 56)
        ..quadraticBezierTo(100, 48, tip.dx, tip.dy + 5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFFB4C6EA),
    );
    final pulse = 0.5 + 0.5 * math.sin(_tau * t * 4);
    canvas.drawCircle(
      tip,
      9 + 4 * shine.clamp(0, 1) * pulse,
      Paint()
        ..color = _a(_gold, 0.25 + 0.3 * shine.clamp(0, 1))
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );
    _star(canvas, tip, 6.5, Paint()..color = _gold, rot: sway * 0.05);
  }

  void _star(Canvas canvas, Offset c, double r, Paint p, {double rot = 0, int points = 5, double inner = 0.48}) {
    final path = Path();
    for (var i = 0; i < points * 2; i++) {
      final rad = i.isEven ? r : r * inner;
      final a = -math.pi / 2 + rot + i * math.pi / points;
      final pt = c + Offset(math.cos(a) * rad, math.sin(a) * rad);
      i == 0 ? path.moveTo(pt.dx, pt.dy) : path.lineTo(pt.dx, pt.dy);
    }
    path.close();
    canvas.drawPath(path, p);
  }

  void _prop(Canvas canvas, OrbiActivity a, double w, double t, _Arms arms) {
    if (a == OrbiActivity.none || a == OrbiActivity.resting || a == OrbiActivity.waving) return;
    final layer = w < 0.99;
    if (layer) {
      canvas.saveLayer(const Rect.fromLTWH(0, 0, 200, 200), Paint()..color = _a(_white, w));
    }
    switch (a) {
      case OrbiActivity.studying:
        _book(canvas, t);
      case OrbiActivity.planning:
        _clipboard(canvas, t);
      case OrbiActivity.reviewing:
        _magnifier(canvas, t);
      case OrbiActivity.achieving:
        _trophyStar(canvas, t, arms.right);
      default:
        break;
    }
    if (layer) canvas.restore();
  }

  void _book(Canvas canvas, double t) {
    final flap = math.sin(_tau * t * 2) * 1.2;
    // Cover.
    final cover = Path()
      ..moveTo(68, 140)
      ..quadraticBezierTo(84, 140, 100, 147)
      ..quadraticBezierTo(116, 140, 132, 140)
      ..lineTo(134, 166)
      ..quadraticBezierTo(116, 164, 100, 171)
      ..quadraticBezierTo(84, 164, 66, 166)
      ..close();
    canvas.drawPath(cover, Paint()..color = _outline);
    // Pages.
    final left = Path()
      ..moveTo(71, 138 - flap)
      ..quadraticBezierTo(86, 136 - flap, 100, 144)
      ..lineTo(100, 166)
      ..quadraticBezierTo(86, 160, 70, 162)
      ..close();
    final right = Path()
      ..moveTo(129, 138 + flap)
      ..quadraticBezierTo(114, 136 + flap, 100, 144)
      ..lineTo(100, 166)
      ..quadraticBezierTo(114, 160, 130, 162)
      ..close();
    final paper = Paint()..color = const Color(0xFFFDFDFF);
    canvas.drawPath(left, paper);
    canvas.drawPath(right, paper);
    final lines = Paint()
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFFB4C6EA);
    for (var i = 0; i < 3; i++) {
      final y = 146.0 + i * 5;
      canvas.drawLine(Offset(76, y - 1), Offset(94, y + 1), lines);
      canvas.drawLine(Offset(106, y + 1), Offset(124, y - 1), lines);
    }
    canvas.drawLine(const Offset(100, 144), const Offset(100, 166), Paint()
      ..strokeWidth = 1.2
      ..color = _a(_outline, 0.4));
  }

  void _clipboard(Canvas canvas, double t) {
    canvas.save();
    canvas.translate(70, 150);
    canvas.rotate(-0.18 + math.sin(_tau * t * 2) * 0.03);
    final board = RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset.zero, width: 30, height: 36), const Radius.circular(5));
    canvas.drawRRect(board, Paint()..color = _outline);
    canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromCenter(center: const Offset(0, 2), width: 24, height: 28),
            const Radius.circular(3)),
        Paint()..color = const Color(0xFFFDFDFF));
    canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromCenter(center: const Offset(0, -17), width: 12, height: 6),
            const Radius.circular(2)),
        Paint()..color = _gold);
    final check = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = const Color(0xFF3C6FE0);
    final line = Paint()
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFFB4C6EA);
    // Ticks fill in one by one through the loop.
    final shown = (t * 3 * 4).floor() % 4;
    for (var i = 0; i < 3; i++) {
      final y = -6.0 + i * 8;
      if (i < shown) {
        canvas.drawPath(
            Path()
              ..moveTo(-9, y)
              ..lineTo(-6.5, y + 2.5)
              ..lineTo(-2.5, y - 2.5),
            check);
      } else {
        canvas.drawCircle(Offset(-6, y), 2.4, line..style = PaintingStyle.stroke);
        line.style = PaintingStyle.fill;
      }
      canvas.drawLine(Offset(1, y), Offset(9, y), line);
    }
    canvas.restore();
  }

  void _magnifier(Canvas canvas, double t) {
    final sweep = Offset(math.sin(_tau * t * 2) * 3, math.cos(_tau * t * 2) * 1.5);
    final c = const Offset(152, 112) + sweep;
    final handle = Paint()
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round
      ..color = _outline;
    canvas.drawLine(c + const Offset(9, 10), c + const Offset(19, 22), handle);
    canvas.drawCircle(c, 13, Paint()..color = const Color(0x664FA3FF));
    canvas.drawCircle(
        c,
        13,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4
          ..color = _outline);
    canvas.drawArc(
        Rect.fromCircle(center: c, radius: 8),
        math.pi * 1.1,
        math.pi * 0.45,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4
          ..strokeCap = StrokeCap.round
          ..color = const Color(0xCCFFFFFF));
  }

  void _trophyStar(Canvas canvas, double t, Offset hand) {
    final c = hand + const Offset(4, -20);
    final pulse = 1 + math.sin(_tau * t * 3) * 0.06;
    canvas.drawCircle(
        c,
        22 * pulse,
        Paint()
          ..color = _a(_gold, 0.35)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8));
    _star(canvas, c, 16 * pulse, Paint()..color = _gold, rot: math.sin(_tau * t) * 0.15);
    _star(canvas, c, 8 * pulse, Paint()..color = const Color(0xFFFFE6A3), rot: math.sin(_tau * t) * 0.15);
  }

  void _sparkles(Canvas canvas, double t, double w) {
    const spots = [
      (Offset(28, 52), 0.0, 7.0),
      (Offset(176, 40), 0.33, 6.0),
      (Offset(184, 120), 0.6, 5.0),
      (Offset(18, 128), 0.8, 5.5),
      (Offset(150, 18), 0.15, 4.0),
    ];
    for (final (p, phase, r) in spots) {
      final s = math.pow(math.sin(math.pi * ((t * 2 + phase) % 1)), 2).toDouble();
      if (s < 0.02) continue;
      final paint = Paint()..color = _a(r > 5.5 ? _gold : extra, w * s);
      _star(canvas, p, r * (0.4 + 0.6 * s), paint, points: 4, inner: 0.28, rot: s * 0.4);
    }
  }

  void _zzz(Canvas canvas, double t, double w, {required bool many}) {
    final count = many ? 3 : 1;
    for (var i = 0; i < count; i++) {
      final ph = (t * 1.5 + i / count) % 1;
      final size = 7.0 + i * 2.5 + ph * 2;
      final p = Offset(150 + ph * 22 + i * 4, 62 - ph * 40);
      final a = math.sin(math.pi * ph);
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = _a(extra, w * a);
      canvas.drawPath(
          Path()
            ..moveTo(p.dx, p.dy)
            ..lineTo(p.dx + size, p.dy)
            ..lineTo(p.dx, p.dy + size)
            ..lineTo(p.dx + size, p.dy + size),
          paint);
    }
  }

  void _surpriseMarks(Canvas canvas, double t, double w) {
    final pop = 0.6 + 0.4 * math.sin(_tau * t * 4).abs();
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..color = _a(extra, w);
    for (final (a, len) in const [(-2.2, 9.0), (-1.75, 11.0), (-1.3, 9.0)]) {
      final from = const Offset(156, 58) + Offset(math.cos(a) * 6, math.sin(a) * 6) * 1;
      final to = from + Offset(math.cos(a) * len * pop, math.sin(a) * len * pop);
      canvas.drawLine(from + const Offset(10, 0), to + const Offset(10, 0), paint);
    }
  }

  @override
  bool shouldRepaint(_OrbiPainter old) =>
      old.fromMood != fromMood ||
      old.toMood != toMood ||
      old.fromAct != fromAct ||
      old.toAct != toAct ||
      old.extra != extra;
}
