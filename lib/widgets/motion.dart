// Shared motion building blocks so animation feels the same everywhere:
// quick (≤ 500 ms), ease-out, small distances. All of them respect the
// system "reduce motion" setting.
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'starry_background.dart';

const kMotionCurve = Curves.easeOutCubic;

bool reduceMotion(BuildContext context) =>
    MediaQuery.maybeDisableAnimationsOf(context) ?? false;

/// Fades and slides a child up into place when it first appears.
/// Give list items increasing [index] values for a staggered cascade.
class FadeSlideIn extends StatefulWidget {
  final Widget child;
  final int index;
  final Duration stagger;
  final Duration duration;
  final double offsetY;
  const FadeSlideIn({
    super.key,
    required this.child,
    this.index = 0,
    this.stagger = const Duration(milliseconds: 55),
    this.duration = const Duration(milliseconds: 420),
    this.offsetY = 18,
  });

  @override
  State<FadeSlideIn> createState() => _FadeSlideInState();
}

class _FadeSlideInState extends State<FadeSlideIn>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: widget.duration,
  );
  late final Animation<double> _t = CurvedAnimation(
    parent: _c,
    curve: kMotionCurve,
  );

  @override
  void initState() {
    super.initState();
    // Cap the cascade so long lists don't keep the user waiting.
    final delay = widget.stagger * widget.index.clamp(0, 8);
    Future.delayed(delay, () {
      if (mounted) _c.forward();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotion(context)) _c.value = 1;
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _t,
    child: widget.child,
    builder: (_, child) => Opacity(
      opacity: _t.value,
      child: Transform.translate(
        offset: Offset(0, widget.offsetY * (1 - _t.value)),
        child: child,
      ),
    ),
  );
}

/// Animates a number from its previous value (0 the first time) to [value].
class CountUp extends StatelessWidget {
  final num value;
  final String Function(num v) format;
  final TextStyle? style;
  final TextAlign? textAlign;
  final Duration duration;
  const CountUp({
    super.key,
    required this.value,
    required this.format,
    this.style,
    this.textAlign,
    this.duration = const Duration(milliseconds: 900),
  });

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: value.toDouble()),
    duration: reduceMotion(context) ? Duration.zero : duration,
    curve: Curves.easeOutQuart,
    builder: (_, v, __) => Text(format(v), style: style, textAlign: textAlign),
  );
}

/// Animates 0 → [value] on first build, then smoothly to any new value.
/// For progress rings, bars and fills.
class GrowIn extends StatelessWidget {
  final double value;
  final Widget Function(BuildContext context, double v) builder;
  final Duration duration;
  final Curve curve;
  const GrowIn({
    super.key,
    required this.value,
    required this.builder,
    this.duration = const Duration(milliseconds: 900),
    this.curve = Curves.easeOutCubic,
  });

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: value),
    duration: reduceMotion(context) ? Duration.zero : duration,
    curve: curve,
    builder: (context, v, _) => builder(context, v),
  );
}

/// Full-screen route transition: fade + slight rise, used for focus, quiz, etc.
CustomTransitionPage<void> fadeRisePage(GoRouterState state, Widget child) =>
    CustomTransitionPage<void>(
      key: state.pageKey,
      child: child,
      transitionDuration: const Duration(milliseconds: 360),
      reverseTransitionDuration: const Duration(milliseconds: 260),
      transitionsBuilder: (context, anim, secondary, child) {
        final t = CurvedAnimation(
          parent: anim,
          curve: kMotionCurve,
          reverseCurve: Curves.easeInCubic,
        );
        // The night sky (dark mode) stays put; only the content rises.
        return FadeTransition(
          opacity: t,
          child: NightSky(
            child: SlideTransition(
              position: Tween(
                begin: const Offset(0, 0.04),
                end: Offset.zero,
              ).animate(t),
              child: ScaleTransition(
                scale: Tween(begin: 0.985, end: 1.0).animate(t),
                child: child,
              ),
            ),
          ),
        );
      },
    );

/// Wraps each child (except plain spacers) in a [FadeSlideIn] with an
/// increasing index, for a top-to-bottom cascade on first appearance.
/// Items are kept alive in scrolling lists, so entrance animations and
/// count-ups play once when the screen opens, not again after scrolling
/// away and back.
List<Widget> staggered(List<Widget> children, {int start = 0}) {
  var i = start;
  return [
    for (final c in children)
      if (c is SizedBox && c.child == null)
        c
      else
        KeepAliveItem(
          child: FadeSlideIn(index: i++, child: c),
        ),
  ];
}

/// Keeps a scrolling-list item (and its finished animations) alive when it
/// scrolls out of view, instead of rebuilding it from scratch.
class KeepAliveItem extends StatefulWidget {
  final Widget child;
  const KeepAliveItem({super.key, required this.child});
  @override
  State<KeepAliveItem> createState() => _KeepAliveItemState();
}

class _KeepAliveItemState extends State<KeepAliveItem>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
