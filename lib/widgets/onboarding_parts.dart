// Building blocks for the first-launch onboarding (screens/onboarding_screen.dart):
// the 01·02·03 step strip, the big buttons, and the phone frame that shows a
// real screenshot of each feature.
import 'package:flutter/material.dart';

import '../theme/themes.dart';
import '../utils/format.dart';
import 'common.dart';

/// The three steps of the core loop, in order.
const onboardingSteps = ['집중', '정리', '확인'];

/// Bold number text like "01" for the step blocks.
TextStyle stepNumberStyle(double size, Color color) => TextStyle(
  fontWeight: FontWeight.w900,
  fontSize: size,
  color: color,
  height: 1,
);

/// A row of three blocks (01 집중 · 02 정리 · 03 확인), like the date strip.
/// Steps before [current] are blue, [current] is moon yellow, later ones are
/// plain. It animates as [current] changes.
class StepStrip extends StatelessWidget {
  final int current;
  const StepStrip({super.key, required this.current});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final scaled = ScreenScale.of(context);
    return Row(
      children: [
        for (var index = 0; index < onboardingSteps.length; index++) ...[
          if (index > 0) SizedBox(width: scaled(6)),
          _StepBlock(
            number: index + 1,
            label: onboardingSteps[index],
            background: index < current
                ? colors.primary
                : index == current
                ? colors.secondary
                : colors.surface,
            foreground: index < current
                ? colors.onPrimary
                : index == current
                ? colors.onSecondary
                : colors.textFaint,
          ),
        ],
      ],
    );
  }
}

class _StepBlock extends StatelessWidget {
  final int number;
  final String label;
  final Color background;
  final Color foreground;
  const _StepBlock({
    required this.number,
    required this.label,
    required this.background,
    required this.foreground,
  });

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
      padding: EdgeInsets.symmetric(
        horizontal: scaled(12),
        vertical: scaled(9),
      ),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(kSharp),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('0$number', style: stepNumberStyle(scaled(13), foreground)),
          SizedBox(width: scaled(6)),
          Text(
            label,
            style: TextStyle(
              fontSize: scaled(14),
              fontWeight: FontWeight.w800,
              color: foreground,
            ),
          ),
        ],
      ),
    );
  }
}

/// Full-width pill button at the bottom of each onboarding page.
class OnboardingButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  final Color background;
  final Color foreground;
  const OnboardingButton({
    super.key,
    required this.label,
    required this.onTap,
    required this.background,
    required this.foreground,
  });

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    return Tap(
      activeOpacity: 0.85,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 320),
        height: scaled(58),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(999),
        ),
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 200),
          child: Text(
            label,
            key: ValueKey(label),
            style: TextStyle(
              fontSize: scaled(18),
              fontWeight: FontWeight.w800,
              color: foreground,
            ),
          ),
        ),
      ),
    );
  }
}

/// Big headline + one short paragraph, used under every step's panel.
class StepText extends StatelessWidget {
  final String title;
  final String body;
  const StepText({super.key, required this.title, required this.body});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final scaled = ScreenScale.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: scaled(28),
            fontWeight: FontWeight.w800,
            letterSpacing: -0.6,
            height: 1.32,
            color: colors.text,
          ),
        ),
        SizedBox(height: scaled(10)),
        Text(
          body,
          style: TextStyle(
            fontSize: scaled(16),
            fontWeight: FontWeight.w600,
            height: 1.55,
            color: colors.textMuted,
          ),
        ),
      ],
    );
  }
}

// ── Real app screenshot in a phone frame ─────────────────────────────────────

/// A colour block with a phone rising out of its bottom edge. The phone shows
/// a real screenshot of the app ([screenshot] is an asset path); its lower
/// part is cut off by the block, so only the top of the screen shows.
class ScreenshotPanel extends StatelessWidget {
  final Color color;
  final String screenshot;
  const ScreenshotPanel({
    super.key,
    required this.color,
    required this.screenshot,
  });

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    const frameColor = Color(0xFF0B1028);
    final phoneWidth = scaled(240);
    final frameThickness = scaled(7);
    return ClipRRect(
      borderRadius: BorderRadius.circular(scaled(16)),
      child: Container(
        height: scaled(400),
        color: color,
        alignment: Alignment.topCenter,
        padding: EdgeInsets.only(top: scaled(32)),
        child: _RiseIn(
          child: Container(
            width: phoneWidth,
            padding: EdgeInsets.fromLTRB(
              frameThickness,
              frameThickness,
              frameThickness,
              0,
            ),
            decoration: BoxDecoration(
              color: frameColor,
              borderRadius: BorderRadius.vertical(
                top: Radius.circular(scaled(34)),
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.vertical(
                top: Radius.circular(scaled(27)),
              ),
              child: Image.asset(
                screenshot,
                width: phoneWidth - frameThickness * 2,
                fit: BoxFit.fitWidth,
                alignment: Alignment.topCenter,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Slides its child up from below and fades it in, once, when it appears.
class _RiseIn extends StatelessWidget {
  final Widget child;
  const _RiseIn({required this.child});

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 650),
      curve: Curves.easeOutCubic,
      builder: (context, progress, child) => Opacity(
        opacity: progress,
        child: Transform.translate(
          offset: Offset(0, scaled(60) * (1 - progress)),
          child: child,
        ),
      ),
      child: child,
    );
  }
}
