// Orbi, the study companion, from Paul's character sheet
// (assets/orbi/, cut out of "Orbit Mascot Brand Character Sheet.png").
//
// Activities show the full-body pose (studying, planning, reviewing,
// achieving, resting); otherwise the head with the matching expression.
// Animation on top of the artwork:
//   • gentle float with a breathing squash and a soft ground shadow
//   • a springy pop-in when Orbi first appears
//   • a cross-fade with a squash-and-bounce whenever mood or activity changes
// Respects the system "reduce motion" setting (holds still).
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../utils/format.dart';
import 'common.dart';
import 'motion.dart';

enum OrbiMood { normal, happy, focused, surprised, tired, proud }

/// [waving] uses the flag-waving pose (same art as [achieving]).
enum OrbiActivity { none, studying, planning, reviewing, achieving, resting, waving }

/// Asset for a mood/activity pair. Activities win over moods.
String orbiAsset(OrbiMood mood, OrbiActivity activity) {
  final name = switch (activity) {
    OrbiActivity.studying => 'studying',
    OrbiActivity.planning => 'planning',
    OrbiActivity.reviewing => 'reviewing',
    OrbiActivity.achieving || OrbiActivity.waving => 'achieving',
    OrbiActivity.resting => 'resting',
    OrbiActivity.none => switch (mood) {
        OrbiMood.normal => 'default',
        OrbiMood.happy => 'happy',
        OrbiMood.focused => 'focused',
        OrbiMood.surprised => 'surprised',
        OrbiMood.tired => 'tired',
        OrbiMood.proud => 'proud',
      },
  };
  return 'assets/orbi/orbi_$name.png';
}

/// Full-body standing pose (character-sheet front view).
const orbiFrontAsset = 'assets/orbi/orbi_front.png';

class Orbi extends StatefulWidget {
  final double size;
  final OrbiMood mood;
  final OrbiActivity activity;

  /// Overrides the pose picked from mood/activity (e.g. [orbiFrontAsset]).
  final String? asset;

  /// True on navy/dark surfaces: the ground shadow becomes a soft glow.
  final bool onDark;

  /// Delay before the pop-in, for staggering with surrounding content.
  final Duration delay;

  const Orbi({
    super.key,
    this.size = 120,
    this.mood = OrbiMood.normal,
    this.activity = OrbiActivity.none,
    this.asset,
    this.onDark = false,
    this.delay = Duration.zero,
  });

  @override
  State<Orbi> createState() => _OrbiState();
}

class _OrbiState extends State<Orbi> with TickerProviderStateMixin {
  late final AnimationController _loop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3200),
  );
  late final AnimationController _enter = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  );
  late final AnimationController _bounce = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
    value: 1,
  );
  bool _still = false;

  String get _asset => widget.asset ?? orbiAsset(widget.mood, widget.activity);

  @override
  void initState() {
    super.initState();
    Future.delayed(widget.delay, () {
      if (!mounted) return;
      _still ? _enter.value = 1 : _enter.forward();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = reduceMotion(context);
    if (_still) {
      _loop.stop();
      _loop.value = 0.25;
      _enter.value = 1;
    } else if (!_loop.isAnimating) {
      _loop.repeat();
    }
    // Decode every pose up front so mood changes never flash.
    for (final m in OrbiMood.values) {
      precacheImage(AssetImage(orbiAsset(m, OrbiActivity.none)), context);
    }
    for (final a in OrbiActivity.values) {
      precacheImage(AssetImage(orbiAsset(OrbiMood.normal, a)), context);
    }
  }

  @override
  void didUpdateWidget(Orbi old) {
    super.didUpdateWidget(old);
    final before = old.asset ?? orbiAsset(old.mood, old.activity);
    if (before != _asset && !_still) _bounce.forward(from: 0);
  }

  @override
  void dispose() {
    _loop.dispose();
    _enter.dispose();
    _bounce.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    final waving = widget.activity == OrbiActivity.waving;
    return Semantics(
      label: 'Orbi',
      child: SizedBox.square(
        dimension: size,
        child: AnimatedBuilder(
          animation: Listenable.merge([_loop, _enter, _bounce]),
          builder: (context, _) {
            final t = _loop.value * 2 * math.pi;
            final e = _enter.value;
            final pop = Curves.easeOutBack.transform(e);
            final bob = math.sin(t) * size * 0.03;
            // Breathing: a touch wider as Orbi sinks, taller as it rises.
            final breathe = math.sin(t) * 0.012;
            final b = math.sin(_bounce.value * math.pi) * (1 - _bounce.value);
            final squash = b * 0.16;
            final tilt = (waving ? math.sin(t * 3) * 0.06 : math.sin(t * 0.5) * 0.018);
            final shadowW = size * (0.55 - bob / size * 1.2);
            return Opacity(
              opacity: e.clamp(0.0, 1.0),
              child: Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.bottomCenter,
                children: [
                  Positioned(
                    bottom: size * 0.01,
                    child: Container(
                      width: shadowW,
                      height: size * 0.07,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.all(Radius.elliptical(shadowW, size * 0.07)),
                        boxShadow: [
                          BoxShadow(
                            color: widget.onDark ? const Color(0x335F82FF) : const Color(0x261E3F8F),
                            blurRadius: size * 0.06,
                            spreadRadius: size * 0.005,
                          ),
                        ],
                      ),
                    ),
                  ),
                  Transform.translate(
                    offset: Offset(0, bob - size * 0.035),
                    child: Transform(
                      alignment: Alignment.bottomCenter,
                      transform: Matrix4.identity()
                        ..rotateZ(tilt)
                        ..scaleByDouble(pop * (1 + squash + breathe), pop * (1 - squash - breathe), 1, 1),
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 280),
                        switchInCurve: Curves.easeOut,
                        switchOutCurve: Curves.easeIn,
                        child: Image.asset(
                          _asset,
                          key: ValueKey(_asset),
                          width: size,
                          height: size,
                          fit: BoxFit.contain,
                          filterQuality: FilterQuality.medium,
                          gaplessPlayback: true,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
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

