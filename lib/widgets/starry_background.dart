// Subtle sky drawn behind pages. Dark mode: a quiet gradient, a faint Milky
// Way band, slowly twinkling stars and the odd shooting star. Light mode: the
// same sky by day, with a soft sun, a pale daytime moon, drifting haze and
// twinkling sparkles.
//
// Every instance takes its star positions from the screen size and its
// twinkle from the wall clock, so two pages layered during a transition show
// exactly the same sky.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:provider/provider.dart';

import '../state/theme_controller.dart';
import 'day_sky.dart';

/// Paints the sky behind [child]: night sky in dark mode, day sky in light.
/// Pages inside use `colors.pageBg`, which is transparent so the sky shows.
class NightSky extends StatelessWidget {
  final Widget child;
  const NightSky({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final dark = context.select<ThemeController, bool>((t) => t.isDark);
    return Stack(
      fit: StackFit.expand,
      children: [StarryBackground(day: !dark), child],
    );
  }
}

class StarryBackground extends StatefulWidget {
  /// Paint the daytime sky instead of the night one.
  final bool day;
  const StarryBackground({super.key, this.day = false});

  @override
  State<StarryBackground> createState() => _StarryBackgroundState();
}

class _StarryBackgroundState extends State<StarryBackground>
    with SingleTickerProviderStateMixin {
  // Wall-clock seconds, shared by every instance.
  final _time = ValueNotifier<double>(_now());
  late final Ticker _ticker = createTicker(_tick);
  Duration _last = Duration.zero;

  static double _now() =>
      DateTime.now().millisecondsSinceEpoch % 3600000 / 1000.0;

  void _tick(Duration elapsed) {
    // ~30 fps is plenty for slow twinkling and saves battery.
    if (elapsed - _last < const Duration(milliseconds: 33)) return;
    _last = elapsed;
    _time.value = _now();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (still && _ticker.isActive) _ticker.stop();
    if (!still && !_ticker.isActive) _ticker.start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        size: Size.infinite,
        painter: widget.day
            ? DaySkyPainter(_time, MediaQuery.sizeOf(context))
            : _SkyPainter(_time, MediaQuery.sizeOf(context)),
      ),
    );
  }
}

class _Star {
  final double x, y; // 0..1 of the screen
  final double r, base, speed, phase;
  final bool warm;
  const _Star(
    this.x,
    this.y,
    this.r,
    this.base,
    this.speed,
    this.phase,
    this.warm,
  );
}

final List<_Star> _stars = () {
  final rnd = math.Random(11);
  final out = <_Star>[];
  for (var i = 0; i < 120; i++) {
    final big = rnd.nextDouble() < 0.06;
    out.add(
      _Star(
        rnd.nextDouble(),
        math.pow(rnd.nextDouble(), 1.15).toDouble(),
        big ? 1.3 + rnd.nextDouble() * 0.6 : 0.45 + rnd.nextDouble() * 0.6,
        big ? 0.95 : 0.35 + rnd.nextDouble() * 0.5,
        0.15 + rnd.nextDouble() * 0.35, // twinkles per second
        rnd.nextDouble(),
        rnd.nextDouble() < 0.1,
      ),
    );
  }
  for (var i = 0; i < 140; i++) {
    final along = rnd.nextDouble();
    final g =
        (rnd.nextDouble() + rnd.nextDouble() + rnd.nextDouble() - 1.5) * 0.12;
    out.add(
      _Star(
        along + g * 0.6,
        0.05 + along * 0.55 - g,
        0.3 + rnd.nextDouble() * 0.45,
        0.2 + rnd.nextDouble() * 0.35,
        0.15 + rnd.nextDouble() * 0.3,
        rnd.nextDouble(),
        false,
      ),
    );
  }
  return out;
}();

class _SkyPainter extends CustomPainter {
  final ValueNotifier<double> time;
  // Stars are laid out against the full screen, not this box, so every page
  // shows the same sky whatever its own size.
  final Size screen;
  _SkyPainter(this.time, this.screen) : super(repaint: time);

  static const _top = Color(0xFF080C18);
  static const _mid = Color(0xFF0E1422); // dark palette bg
  static const _bottom = Color(0xFF141E38);

  @override
  void paint(Canvas canvas, Size size) {
    final t = time.value;
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(0, screen.height),
          const [_top, _mid, _bottom],
          const [0.0, 0.55, 1.0],
        ),
    );

    // Faint Milky Way haze.
    canvas.save();
    canvas.translate(screen.width * 0.5, screen.height * 0.33);
    canvas.rotate(math.atan2(screen.height * 0.55, screen.width));
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset.zero,
        width: screen.width * 1.9,
        height: screen.height * 0.14,
      ),
      Paint()
        ..color = const Color(0xFF8FA8E0).withValues(alpha: 0.07)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 40),
    );
    canvas.restore();

    final dot = Paint();
    final glow = Paint()
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5);
    for (final s in _stars) {
      final p = Offset(s.x * screen.width, s.y * screen.height);
      if (!rect.inflate(4).contains(p)) continue;
      final tw = 0.5 + 0.5 * math.sin(2 * math.pi * (s.speed * t + s.phase));
      final a = s.base * (0.4 + 0.6 * tw);
      final col = s.warm ? const Color(0xFFFFE6C4) : const Color(0xFFE8EFFF);
      if (s.r > 1.2) {
        glow.color = col.withValues(alpha: a * 0.35);
        canvas.drawCircle(p, s.r * 2.6, glow);
      }
      dot.color = col.withValues(alpha: a);
      canvas.drawCircle(p, s.r, dot);
    }

    _shootingStar(canvas, t);
  }

  // One faint shooting star every 14 s, on a path picked from the cycle number.
  void _shootingStar(Canvas canvas, double t) {
    const period = 14.0, dur = 0.9;
    final cycle = (t / period).floor();
    final local = (t - cycle * period) / dur;
    if (local <= 0 || local >= 1) return;
    final rnd = math.Random(cycle);
    final from = Offset(
      (0.3 + rnd.nextDouble() * 0.7) * screen.width,
      rnd.nextDouble() * 0.3 * screen.height,
    );
    final dir = Offset(-0.85, 0.35 + rnd.nextDouble() * 0.2);
    final len = screen.width * 0.55;
    final e = Curves.easeOutCubic.transform(local);
    final head = from + dir * (len * e);
    final tail = from + dir * (len * math.max(0, e - 0.3));
    final fade = math.sin(local * math.pi) * 0.6;
    canvas.drawLine(
      tail,
      head,
      Paint()
        ..strokeWidth = 1.5
        ..strokeCap = StrokeCap.round
        ..shader = ui.Gradient.linear(tail, head, [
          Colors.white.withValues(alpha: 0),
          Colors.white.withValues(alpha: fade),
        ]),
    );
  }

  @override
  bool shouldRepaint(_SkyPainter old) => old.screen != screen;
}
