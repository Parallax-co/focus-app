import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/photo.dart';
import '../state/theme_controller.dart';
import '../theme/themes.dart';
import '../utils/format.dart';

extension ThemeX on BuildContext {
  ThemePalette get colors => watch<ThemeController>().colors;
  ThemeController get themeCtl => read<ThemeController>();
}

/// TouchableOpacity equivalent: dims while pressed.
class Tap extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final double activeOpacity;
  final bool disabled;
  const Tap({
    super.key,
    required this.child,
    this.onTap,
    this.activeOpacity = 0.2,
    this.disabled = false,
  });

  @override
  State<Tap> createState() => _TapState();
}

class _TapState extends State<Tap> {
  bool _down = false;
  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null && !widget.disabled;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: enabled ? (_) => setState(() => _down = true) : null,
      onTapUp: enabled ? (_) => setState(() => _down = false) : null,
      onTapCancel: enabled ? () => setState(() => _down = false) : null,
      onTap: enabled ? widget.onTap : null,
      // Pressed: shrink slightly and dim; release springs back.
      child: AnimatedScale(
        scale: _down ? 0.97 : 1,
        duration: Duration(milliseconds: _down ? 90 : 220),
        curve: _down ? Curves.easeOut : Curves.easeOutBack,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 120),
          opacity: _down
              ? (widget.activeOpacity < 0.6 ? 0.6 : widget.activeOpacity)
              : 1,
          child: widget.child,
        ),
      ),
    );
  }
}

/// Small uppercase section label used on most screens.
class SectionLabel extends StatelessWidget {
  final String text;
  final double size;
  final EdgeInsets padding;
  final double letterSpacing;
  const SectionLabel(
    this.text, {
    super.key,
    required this.size,
    this.padding = EdgeInsets.zero,
    this.letterSpacing = 0.5,
  });
  @override
  Widget build(BuildContext context) => Padding(
    padding: padding,
    child: Text(
      text,
      style: TextStyle(
        fontSize: size,
        color: context.colors.textFaint,
        fontWeight: FontWeight.w700,
        letterSpacing: letterSpacing,
      ),
    ),
  );
}

/// Circular progress ring (react-native-svg circles with dash offset).
class RingPainter extends CustomPainter {
  final double progress; // 0..1
  final Color track;
  final Color color;
  final double strokeWidth;
  final double radius;
  final double? glowWidth;
  final Color? glowColor;

  RingPainter({
    required this.progress,
    required this.track,
    required this.color,
    required this.strokeWidth,
    required this.radius,
    this.glowWidth,
    this.glowColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final rect = Rect.fromCircle(center: center, radius: radius);
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..color = track,
    );
    final sweep = 2 * math.pi * progress.clamp(0.0, 1.0);
    if (sweep <= 0) return;
    if (glowWidth != null && glowColor != null) {
      canvas.drawArc(
        rect,
        -math.pi / 2,
        sweep,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = glowWidth!
          ..strokeCap = StrokeCap.round
          ..color = glowColor!,
      );
    }
    canvas.drawArc(
      rect,
      -math.pi / 2,
      sweep,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(RingPainter old) =>
      old.progress != progress ||
      old.color != color ||
      old.track != track ||
      old.radius != radius;
}

/// Displays a photo stored as a data: URL or http(s) URL.
class PhotoImage extends StatelessWidget {
  final String uri;
  final BoxFit fit;
  const PhotoImage(this.uri, {super.key, this.fit = BoxFit.cover});

  @override
  Widget build(BuildContext context) {
    final bytes = dataUrlBytes(uri);
    Container error(BuildContext _, Object _, StackTrace? _) =>
        Container(color: context.colors.surfaceAlt);
    if (bytes != null) {
      return Image.memory(
        bytes,
        fit: fit,
        gaplessPlayback: true,
        errorBuilder: error,
      );
    }
    return Image.network(uri, fit: fit, errorBuilder: error);
  }
}

/// Fullscreen photo preview (tap anywhere or ✕ to close).
Future<void> showPhotoPreview(BuildContext context, String uri) {
  return showGeneralDialog(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'close',
    barrierColor: const Color.fromRGBO(0, 0, 0, 0.92),
    transitionDuration: const Duration(milliseconds: 200),
    pageBuilder: (ctx, _, _) => GestureDetector(
      onTap: () => Navigator.of(ctx).pop(),
      child: Material(
        color: Colors.transparent,
        child: Stack(
          children: [
            Center(
              child: FractionallySizedBox(
                widthFactor: 1,
                heightFactor: 0.8,
                child: PhotoImage(uri, fit: BoxFit.contain),
              ),
            ),
            Positioned(
              top: 54,
              right: 20,
              child: GestureDetector(
                onTap: () => Navigator.of(ctx).pop(),
                child: Container(
                  width: 44,
                  height: 44,
                  decoration: const BoxDecoration(
                    color: Color.fromRGBO(255, 255, 255, 0.15),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: const Icon(Icons.close, color: Colors.white, size: 22),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Slide-up sheet with the grab handle used by every RN modal sheet.
Future<T?> showAppSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  double maxHeightFactor = 0.88,
  EdgeInsets padding = const EdgeInsets.fromLTRB(24, 20, 24, 40),
  Color barrier = const Color.fromRGBO(0, 0, 0, 0.4),
  double handleWidth = 36,
  double handleGap = 20,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useRootNavigator: true,
    backgroundColor: Colors.transparent,
    barrierColor: barrier,
    sheetAnimationStyle: AnimationStyle(
      duration: const Duration(milliseconds: 360),
      reverseDuration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
    ),
    builder: (ctx) {
      final colors = ctx.colors;
      final screen = MediaQuery.of(ctx);
      return Padding(
        padding: EdgeInsets.only(bottom: screen.viewInsets.bottom),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: screen.size.height * maxHeightFactor,
          ),
          child: Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: colors.bg,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(28),
              ),
            ),
            padding: padding,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: handleWidth,
                    height: 4,
                    margin: EdgeInsets.only(bottom: handleGap),
                    decoration: BoxDecoration(
                      color: colors.border,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
                Flexible(child: builder(ctx)),
              ],
            ),
          ),
        ),
      );
    },
  );
}

/// Centered card dialog (confirmations, login-required, timer-done).
Future<T?> showCardDialog<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool dismissible = true,
  double maxWidth = 360,
  Color? background,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: dismissible,
    barrierLabel: 'dismiss',
    barrierColor: const Color.fromRGBO(0, 0, 0, 0.52),
    transitionDuration: const Duration(milliseconds: 240),
    transitionBuilder: (_, anim, _, child) {
      final curved = CurvedAnimation(
        parent: anim,
        curve: Curves.easeOutBack,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: CurvedAnimation(parent: anim, curve: Curves.easeOut),
        child: ScaleTransition(
          scale: Tween(begin: 0.92, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
    pageBuilder: (ctx, _, _) => PopScope(
      canPop: dismissible,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: Material(
              color: background ?? ctx.colors.bg,
              borderRadius: BorderRadius.circular(24),
              child: Padding(
                padding: const EdgeInsets.all(22),
                child: builder(ctx),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Two-button row used inside card dialogs.
class DialogButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  final Color background;
  final Color foreground;
  final FontWeight weight;
  const DialogButton({
    super.key,
    required this.label,
    required this.onTap,
    required this.background,
    required this.foreground,
    this.weight = FontWeight.w800,
  });
  @override
  Widget build(BuildContext context) => Tap(
    onTap: onTap,
    activeOpacity: 0.85,
    child: Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 14, fontWeight: weight, color: foreground),
      ),
    ),
  );
}

/// Soft drop shadow matching the RN shadowColor=primary buttons.
List<BoxShadow> primaryShadow(
  Color c, {
  double opacity = 0.2,
  double blur = 10,
  double dy = 4,
}) => const []; // Flat look: no soft glows under buttons (kept for call sites).

/// Alert.alert equivalent (title + message + 확인).
Future<void> showAlert(BuildContext context, String title, String message) {
  return showCardDialog(
    context,
    builder: (ctx) {
      final colors = ctx.colors;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: colors.text,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            message,
            style: TextStyle(
              fontSize: 14,
              height: 20 / 14,
              color: colors.textMuted,
            ),
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: DialogButton(
              label: '확인',
              onTap: () => Navigator.of(ctx).pop(),
              background: colors.primary,
              foreground: colors.onPrimary,
            ),
          ),
        ],
      );
    },
  );
}

/// A value that must stay on one line (stat numbers like "39h 33m").
/// On narrow screens, wider system fonts (iOS) or large text settings it
/// shrinks to fit instead of wrapping onto a second line.
class OneLineText extends StatelessWidget {
  final String text;
  final TextStyle? style;
  final AlignmentGeometry alignment;
  const OneLineText(
    this.text, {
    super.key,
    this.style,
    this.alignment = Alignment.center,
  });

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: alignment,
    child: Text(text, style: style, maxLines: 1, softWrap: false),
  );
}

/// Bold title + muted line, shown when a list has nothing in it yet.
class EmptyMessage extends StatelessWidget {
  final String title;
  final String? subtitle;
  const EmptyMessage({super.key, required this.title, this.subtitle});

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final colors = context.colors;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: scaled(17),
            fontWeight: FontWeight.w800,
            color: colors.text,
          ),
        ),
        if (subtitle != null) ...[
          SizedBox(height: scaled(6)),
          Text(
            subtitle!,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: scaled(13),
              color: colors.textFaint,
              height: 1.45,
            ),
          ),
        ],
      ],
    );
  }
}
