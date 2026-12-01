// Launch splash: the word "Orbit" on solid brand blue, then a circle opens
// from the middle and reveals the app underneath. Tap anywhere to skip.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_info.dart';

/// Same blue as the native launch background, so there's no flash.
const _splashBlue = Color(0xFF2350C8);

const _total = Duration(milliseconds: 1400);

/// The native launch screen shows the wordmark at this fraction of its full
/// size (android/.../splash_wordmark.png is 184dp wide; full size is ~233dp),
/// so the Flutter splash starts there and grows, with no visible jump.
const _startScale = 0.79;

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

  // Word grows from the launch-screen size while the circles slide in,
  // holds, then the circle opens.
  late final _wordIn = CurvedAnimation(
    parent: _c,
    curve: const Interval(0.0, 0.3, curve: Curves.easeOutCubic),
  );
  late final _reveal = CurvedAnimation(
    parent: _c,
    curve: const Interval(0.55, 1.0, curve: Curves.easeInOutCubic),
  );

  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      if (MediaQuery.of(context).disableAnimations) _c.value = 0.55;
      _c.forward().whenComplete(_finish);
    }
  }

  void _finish() {
    if (mounted) widget.onDone();
  }

  void _skip() {
    if (_c.value < 0.55) _c.value = 0.55;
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
              final w = _wordIn.value;
              final r = _reveal.value;
              return IgnorePointer(
                ignoring: r > 0.5,
                child: ClipPath(
                  clipper: _HoleClipper(r * maxR),
                  child: Material(
                    color: _splashBlue,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        ..._moons(size, w),
                        Center(
                          child: Opacity(
                            opacity: (1 - r).clamp(0.0, 1.0),
                            child: Transform.scale(
                              scale: _startScale + (1 - _startScale) * w + 0.08 * r,
                              child: const Text(
                                appName,
                                style: TextStyle(
                                  fontFamily: 'Syne',
                                  fontVariations: [FontVariation('wght', 800)],
                                  fontSize: 60,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -1.2,
                                  color: Colors.white,
                                  height: 1,
                                ),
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
          ),
        ),
      ),
    );
  }
}

/// Moon-yellow circles cut off by the screen edges. They slide in from
/// off-screen as the splash starts.
List<Widget> _moons(Size size, double t) {
  final w = size.width;
  Widget moon(double d, double left, double top, double dx, double dy) =>
      Positioned(
        left: left + dx * (1 - t),
        top: top + dy * (1 - t),
        width: d,
        height: d,
        child: const DecoratedBox(
          decoration: BoxDecoration(
            color: Color(0xFFFFD95C),
            shape: BoxShape.circle,
          ),
        ),
      );
  return [
    moon(w * 1.3, w * 0.45, -w * 0.65, w, -w), // top right
    moon(w * 1.1, -w * 0.5, size.height - w * 0.55, -w, w), // bottom left
    moon(w * 0.5, w * 0.78, size.height * 0.55, w * 0.6, 0), // right edge
  ];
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
