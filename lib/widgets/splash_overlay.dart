// GlobalSplashOverlay from app/_layout.tsx: wordmark fades/scales in,
// tagline + dot follow, then the whole overlay fades out (~2.5s total).
import 'package:flutter/material.dart';

import '../theme/themes.dart';
import 'common.dart';

class SplashOverlay extends StatefulWidget {
  final VoidCallback onDone;
  const SplashOverlay({super.key, required this.onDone});

  @override
  State<SplashOverlay> createState() => _SplashOverlayState();
}

class _SplashOverlayState extends State<SplashOverlay> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2500));

  // Timeline (ms): word 0–600, gap 100, tag/dot 700–1100, hold 900, fade 2000–2500.
  late final _wordOpacity = CurvedAnimation(parent: _c, curve: const Interval(0, 0.24, curve: Curves.easeOutCubic));
  late final _wordScale = Tween(begin: 0.88, end: 1.0)
      .animate(CurvedAnimation(parent: _c, curve: const Interval(0, 0.3, curve: Curves.elasticOut)));
  late final _tagOpacity = CurvedAnimation(parent: _c, curve: const Interval(0.28, 0.44, curve: Curves.easeOutQuad));
  late final _dotScale = CurvedAnimation(parent: _c, curve: const Interval(0.28, 0.5, curve: Curves.elasticOut));
  late final _overlay = Tween(begin: 1.0, end: 0.0)
      .animate(CurvedAnimation(parent: _c, curve: const Interval(0.8, 1, curve: Curves.easeInQuad)));

  @override
  void initState() {
    super.initState();
    _c.forward().whenComplete(widget.onDone);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Positioned.fill(
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, __) => Opacity(
          opacity: _overlay.value,
          child: Material(
            color: colors.surfaceDark,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Transform.scale(
                  scaleX: 1.6,
                  child: Container(
                    width: 280,
                    height: 280,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: colors.primary.withValues(alpha: 0.12),
                    ),
                  ),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Transform.scale(
                      scale: _dotScale.value,
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(color: colors.primary, shape: BoxShape.circle),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Opacity(
                      opacity: _wordOpacity.value.clamp(0, 1),
                      child: Transform.scale(
                        scale: _wordScale.value,
                        child: const Text(
                          'Monotask',
                          style: TextStyle(
                            fontSize: 42,
                            fontWeight: FontWeight.w800,
                            color: wordmarkColor,
                            letterSpacing: -1.5,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Opacity(
                      opacity: _tagOpacity.value.clamp(0, 1),
                      child: Text(
                        '깊은 집중, 간편하게',
                        style: TextStyle(
                          fontSize: 13,
                          color: wordmarkColor.withValues(alpha: 0.6),
                          fontWeight: FontWeight.w500,
                          letterSpacing: 1.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
