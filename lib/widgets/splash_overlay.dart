// Launch splash: the app icon's "O" sits alone on brand blue (the native
// launch screen shows the same O, so there's no jump), then "rbit" unrolls out
// of it while the word slides to centre, spelling "Orbit". A circle then opens
// from the middle and reveals the app underneath. Tap anywhere to skip.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_info.dart';

/// Same blue as the native launch background, so there's no flash.
const _splashBlue = Color(0xFF2350C8);

const _total = Duration(milliseconds: 1900);

/// Must match the native launch images (android splash_o.png, iOS
/// LaunchImage), which draw a lone "O" in this style at the screen centre.
const _wordStyle = TextStyle(
  fontFamily: 'Syne',
  fontVariations: [FontVariation('wght', 800)],
  fontSize: 60,
  fontWeight: FontWeight.w800,
  letterSpacing: -1.2,
  color: Colors.white,
  height: 1,
);

class SplashOverlay extends StatefulWidget {
  final VoidCallback onDone;
  const SplashOverlay({super.key, required this.onDone});

  @override
  State<SplashOverlay> createState() => _SplashOverlayState();
}

class _SplashOverlayState extends State<SplashOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: _total,
  );

  // Hold on the O, unroll "rbit", hold on the word, then open the circle.
  late final _expand = CurvedAnimation(
    parent: _c,
    curve: const Interval(0.14, 0.5, curve: Curves.easeInOutCubic),
  );
  late final _reveal = CurvedAnimation(
    parent: _c,
    curve: const Interval(0.66, 1.0, curve: Curves.easeInOutCubic),
  );

  bool _started = false;

  // Word metrics, measured once with the real font.
  late final double _wordW;
  late final double _oW;
  late final double _oCentre;

  @override
  void initState() {
    super.initState();
    final word = TextPainter(
      text: const TextSpan(text: appName, style: _wordStyle),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
    )..layout();
    _wordW = word.width;
    // Where the second letter starts = width the O occupies inside the word.
    _oW = word.getOffsetForCaret(const TextPosition(offset: 1), Rect.zero).dx;
    word.dispose();
    // Centre of the O's own glyph box; the native launch image is drawn
    // around this point.
    final o = TextPainter(
      text: TextSpan(text: 'O', style: _wordStyle.copyWith(letterSpacing: 0)),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
    )..layout();
    _oCentre = o.width / 2;
    o.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      if (MediaQuery.of(context).disableAnimations) _c.value = 0.66;
      _c.forward().whenComplete(_finish);
    }
  }

  void _finish() {
    if (mounted) widget.onDone();
  }

  void _skip() {
    if (_c.value < 0.66) _c.value = 0.66;
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final maxR =
        math.sqrt(size.width * size.width + size.height * size.height) / 2;
    return Positioned.fill(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _skip,
        child: AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle.light,
          child: AnimatedBuilder(
            animation: _c,
            builder: (context, _) {
              final e = _expand.value;
              final r = _reveal.value;
              // Start with the O centred, end with the whole word centred.
              final dx = (_wordW / 2 - _oCentre) * (1 - e);
              final visibleFrac = (_oW / _wordW) + (1 - _oW / _wordW) * e;
              return IgnorePointer(
                ignoring: r > 0.5,
                child: ClipPath(
                  clipper: _HoleClipper(r * maxR),
                  child: Material(
                    color: _splashBlue,
                    child: Center(
                      child: Opacity(
                        opacity: (1 - r).clamp(0.0, 1.0),
                        child: Transform.translate(
                          offset: Offset(dx, 0),
                          child: Transform.scale(
                            scale: 1 + 0.08 * r,
                            child: ClipRect(
                              clipper: _LeftClipper(visibleFrac),
                              child: const Text(
                                appName,
                                style: _wordStyle,
                                textScaler: TextScaler.noScaling,
                                maxLines: 1,
                                softWrap: false,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Shows only the left [fraction] of its child's width (all of it at 1).
class _LeftClipper extends CustomClipper<Rect> {
  final double fraction;
  _LeftClipper(this.fraction);

  @override
  Rect getClip(Size size) => Rect.fromLTRB(
    -8,
    -8,
    fraction >= 0.999 ? size.width + 8 : size.width * fraction,
    size.height + 8,
  );

  @override
  bool shouldReclip(_LeftClipper old) => old.fraction != fraction;
}

/// Covers the screen except for a circle of [radius] in the middle.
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
