// Home page pieces for the Orbit redesign: the blue "오늘의 집중" card, recent
// session cards, the ghost-mode strip and the 한 주의 집중 흐름 line chart.
// Shape rule: containers are sharp (kSharp); buttons and avatars are round.
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/insights.dart';
import '../services/storage.dart';
import '../theme/themes.dart';
import '../utils/format.dart';
import 'common.dart';

/// Diamond badge with an icon in the middle (the rotated-square motif).
class DiamondIcon extends StatelessWidget {
  final IconData icon;
  final Color fill;
  final Color iconColor;
  final double size;

  /// When set, the icon sits on a small rounded tile of this colour inside
  /// the diamond (the session-card look).
  final Color? tile;
  const DiamondIcon(
    this.icon, {
    super.key,
    required this.fill,
    required this.iconColor,
    this.size = 40,
    this.tile,
  });

  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: size,
    child: Stack(
      alignment: Alignment.center,
      children: [
        Transform.rotate(
          angle: math.pi / 4,
          child: Container(
            width: size * 0.7,
            height: size * 0.7,
            decoration: BoxDecoration(
              color: fill,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
        ),
        if (tile != null)
          Container(
            width: size * 0.48,
            height: size * 0.48,
            decoration: BoxDecoration(
              color: tile,
              borderRadius: BorderRadius.circular(size * 0.1),
            ),
            child: Icon(icon, size: size * 0.34, color: iconColor),
          )
        else
          Icon(icon, size: size * 0.45, color: iconColor),
      ],
    ),
  );
}

/// Blue card: today's time, goal ring (tap → goal sheet) and three quick stats.
class TodayCard extends StatelessWidget {
  final int todayMs;
  final int goalMs;
  final int streakDays;
  final int weekMs;
  final int vsLastWeekMs; // this week so far minus last week at the same point
  final bool loading;
  final VoidCallback onGoalTap;
  const TodayCard({
    super.key,
    required this.todayMs,
    required this.goalMs,
    required this.streakDays,
    required this.weekMs,
    required this.vsLastWeekMs,
    required this.loading,
    required this.onGoalTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final progress = goalMs <= 0 ? 0.0 : (todayMs / goalMs).clamp(0.0, 1.0);
    const white = Colors.white;
    TextStyle small = TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w600,
      color: white.withValues(alpha: 0.72),
    );
    Widget stat(String v, String label) => Flexible(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          OneLineText(
            v,
            alignment: Alignment.centerLeft,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: white,
              letterSpacing: -0.4,
            ),
          ),
          OneLineText(label, style: small, alignment: Alignment.centerLeft),
        ],
      ),
    );
    final difference = vsLastWeekMs;
    final vsText = difference.abs() < 60000
        ? '±0분'
        : '${difference > 0 ? '+' : '−'}${formatHmCoarse(difference.abs())}';

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
      decoration: BoxDecoration(
        color: colors.primary,
        borderRadius: BorderRadius.circular(kSharp),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '오늘의 집중',
                      style: small.copyWith(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text.rich(
                        maxLines: 1,
                        softWrap: false,
                        TextSpan(
                          children: [
                            TextSpan(
                              text: loading ? '—' : formatHmCoarse(todayMs),
                              style: const TextStyle(
                                fontSize: 44,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -1.5,
                                color: white,
                              ),
                            ),
                            TextSpan(
                              text: '  / ${formatHmCoarse(goalMs)}',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                                color: white.withValues(alpha: 0.55),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Tap(
                onTap: onGoalTap,
                child: SizedBox(
                  width: 58,
                  height: 58,
                  child: CustomPaint(
                    painter: RingPainter(
                      progress: progress,
                      track: white.withValues(alpha: 0.18),
                      color: colors.secondary,
                      strokeWidth: 6,
                      radius: 25,
                    ),
                    child: Center(
                      child: Text(
                        '${(progress * 100).round()}%',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: white,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          CustomPaint(
            size: const Size(double.infinity, 1.5),
            painter: DashedLine(color: white.withValues(alpha: 0.3)),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              stat(loading ? '—' : '$streakDays일', '연속'),
              stat(loading ? '—' : formatHmCoarse(weekMs), '이번 주'),
              stat(loading ? '—' : vsText, '지난주보다'),
            ],
          ),
        ],
      ),
    );
  }
}

/// Horizontal dashed rule.
class DashedLine extends CustomPainter {
  final Color color;
  DashedLine({required this.color});
  @override
  void paint(Canvas canvas, Size size) {
    final dashPaint = Paint()
      ..color = color
      ..strokeWidth = size.height;
    var dashStart = 0.0;
    while (dashStart < size.width) {
      canvas.drawLine(
        Offset(dashStart, 0),
        Offset(math.min(dashStart + 4, size.width), 0),
        dashPaint,
      );
      dashStart += 7;
    }
  }

  @override
  bool shouldRepaint(DashedLine old) => old.color != color;
}

/// One recent session as a chunky card; the first one is the dark featured card.
class RecentSessionCard extends StatelessWidget {
  final Session session;
  final String dayLabel;
  final bool featured;
  final VoidCallback onOpen;
  final VoidCallback onPlay;
  const RecentSessionCard({
    super.key,
    required this.session,
    required this.dayLabel,
    required this.featured,
    required this.onOpen,
    required this.onPlay,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final fg = featured ? Colors.white : colors.text;
    final sub = subjectOf(session);
    final objective = session.contract?.objective.trim() ?? '';
    return Tap(
      onTap: onOpen,
      child: Container(
        height: 176,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: featured ? colors.ink : colors.surface,
          borderRadius: BorderRadius.circular(kSharp),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DiamondIcon(
              Icons.checklist_rounded,
              fill: featured ? Colors.white : colors.primary,
              tile: featured ? colors.secondary : Colors.white,
              iconColor: colors.ink,
              size: 44,
            ),
            const Spacer(),
            Text(
              sub,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textScaler: MediaQuery.textScalerOf(
                context,
              ).clamp(maxScaleFactor: 1.15),
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: fg,
                letterSpacing: -0.4,
              ),
            ),
            Text(
              objective.isEmpty ? dayLabel : '$objective · $dayLabel',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textScaler: MediaQuery.textScalerOf(
                context,
              ).clamp(maxScaleFactor: 1.15),
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: fg.withValues(alpha: 0.6),
              ),
            ),
            const Flexible(child: SizedBox(height: 10)),
            CustomPaint(
              size: const Size(double.infinity, 1.5),
              painter: DashedLine(
                color: featured
                    ? Colors.white.withValues(alpha: 0.2)
                    : colors.border,
              ),
            ),
            const Flexible(child: SizedBox(height: 8)),
            Row(
              children: [
                Expanded(
                  child: OneLineText(
                    formatMs(session.durationMs),
                    alignment: Alignment.centerLeft,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: fg,
                    ),
                  ),
                ),
                Tap(
                  onTap: onPlay,
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: featured ? colors.secondary : colors.bg,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.play_arrow_rounded,
                      size: 20,
                      color: featured ? colors.onSecondary : colors.text,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Pale-blue strip: today vs the same weekday last week.
class GhostStrip extends StatelessWidget {
  final List<Session> sessions;
  final bool loading;
  final VoidCallback onTap;
  const GhostStrip({
    super.key,
    required this.sessions,
    required this.loading,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final race = ghostRace(sessions, GhostPeriod.day);
    final String line;
    if (loading) {
      line = '...';
    } else if (race.ghostEmpty) {
      line = '${race.ghostLabel}엔 기록이 없어요';
    } else if (race.diffMs.abs() < 60000) {
      line = '${race.ghostLabel}의 나와 나란히 달리는 중';
    } else {
      line = race.ahead
          ? '${race.ghostLabel}의 나보다 ${formatHmCoarse(race.diffMs)} 앞서요'
          : '${race.ghostLabel}의 나까지 ${formatHmCoarse(-race.diffMs)} 남았어요';
    }
    return Tap(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: colors.tint,
          borderRadius: BorderRadius.circular(kSharp),
        ),
        child: Row(
          children: [
            DiamondIcon(
              Icons.directions_run_rounded,
              fill: colors.primary,
              iconColor: Colors.white,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '고스트 모드',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: colors.ink,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    line,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: colors.ink.withValues(alpha: 0.65),
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.arrow_forward_rounded, color: colors.ink),
          ],
        ),
      ),
    );
  }
}

/// 한 주의 집중 흐름: this week (solid blue, dots) vs last week (dashed grey),
/// Monday to Sunday. Today's dot is moon yellow.
class WeekFlowCard extends StatelessWidget {
  final List<int> thisWeek; // ms per day, Mon..Sun (future days = 0)
  final List<int> lastWeek; // ms per day, Mon..Sun
  final int todayIndex; // 0 = Monday
  const WeekFlowCard({
    super.key,
    required this.thisWeek,
    required this.lastWeek,
    required this.todayIndex,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final weekTotal = thisWeek.take(todayIndex + 1).fold(0, (a, b) => a + b);
    final lastSame = lastWeek.take(todayIndex + 1).fold(0, (a, b) => a + b);
    final diff = weekTotal - lastSame;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      decoration: BoxDecoration(
        border: Border.all(color: colors.border, width: 1.5),
        borderRadius: BorderRadius.circular(kSharp),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '한 주의 집중 흐름',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: colors.text,
                        letterSpacing: -0.4,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '매일 쌓은 집중 시간을 지난주와 비교해요',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: colors.textFaint,
                      ),
                    ),
                  ],
                ),
              ),
              _legend(colors.primary, '이번 주', colors.text),
              const SizedBox(width: 10),
              _legend(colors.textFaint, '지난주', colors.textFaint),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 160,
            child: CustomPaint(
              painter: _WeekFlowPainter(
                thisWeek: thisWeek,
                lastWeek: lastWeek,
                todayIndex: todayIndex,
                line: colors.primary,
                ghost: colors.textFaint,
                grid: colors.border,
                label: colors.textFaint,
                labelActive: colors.text,
                dotFill: colors.bg,
                today: colors.secondary,
                todayStroke: colors.onSecondary,
              ),
            ),
          ),
          const SizedBox(height: 8),
          CustomPaint(
            size: const Size(double.infinity, 1.5),
            painter: DashedLine(color: colors.border),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                flex: 2,
                child: OneLineText(
                  '이번 주 ${formatHmCoarse(weekTotal)}',
                  alignment: Alignment.centerLeft,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: colors.textFaint,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                flex: 3,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text.rich(
                    TextSpan(
                      text: '지난주 같은 요일보다 ',
                      children: [
                        TextSpan(
                          text: diff.abs() < 60000
                              ? '비슷해요'
                              : '${diff > 0 ? '+' : '−'}${formatHmCoarse(diff.abs())}',
                          style: TextStyle(color: colors.primary),
                        ),
                      ],
                    ),
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: colors.text,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _legend(Color dot, String t, Color fg) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
      ),
      const SizedBox(width: 4),
      Text(
        t,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: fg),
      ),
    ],
  );
}

class _WeekFlowPainter extends CustomPainter {
  final List<int> thisWeek, lastWeek;
  final int todayIndex;
  final Color line,
      ghost,
      grid,
      label,
      labelActive,
      dotFill,
      today,
      todayStroke;
  _WeekFlowPainter({
    required this.thisWeek,
    required this.lastWeek,
    required this.todayIndex,
    required this.line,
    required this.ghost,
    required this.grid,
    required this.label,
    required this.labelActive,
    required this.dotFill,
    required this.today,
    required this.todayStroke,
  });

  static const _days = ['월', '화', '수', '목', '금', '토', '일'];

  @override
  void paint(Canvas canvas, Size size) {
    // Space around the chart for the hour labels and weekdays.
    const left = 28.0;
    const bottom = 22.0;
    const top = 6.0;
    final chartWidth = size.width - left - 8;
    final chartHeight = size.height - bottom - top;
    final maxMs = [...thisWeek, ...lastWeek].fold(0, math.max);
    // Round the scale up to whole hours (at least 1h).
    final maxHours = math.max(1, (maxMs / 3600000).ceil());
    final step = maxHours <= 2 ? 1 : (maxHours / 2).ceil();
    final topHours = step * ((maxHours + step - 1) ~/ step);
    double x(int i) => left + chartWidth * i / 6;
    double y(int ms) => top + chartHeight * (1 - ms / (topHours * 3600000));

    final gridPaint = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (var hours = 0; hours <= topHours; hours += step) {
      final lineY = y(hours * 3600000);
      canvas.drawLine(
        Offset(left, lineY),
        Offset(size.width - 8, lineY),
        gridPaint,
      );
      _text(
        canvas,
        '${hours}chartHeight',
        Offset(0, lineY - 7),
        label,
        10,
        FontWeight.w700,
      );
    }

    // Last week: dashed.
    final dashPaint = Paint()
      ..color = ghost.withValues(alpha: 0.6)
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    for (var i = 0; i < 6; i++) {
      _dashed(
        canvas,
        Offset(x(i), y(lastWeek[i])),
        Offset(x(i + 1), y(lastWeek[i + 1])),
        dashPaint,
      );
    }

    // This week: solid up to today.
    final path = Path();
    for (var i = 0; i <= todayIndex; i++) {
      final point = Offset(x(i), y(thisWeek[i]));
      if (i == 0) {
        path.moveTo(point.dx, point.dy);
      } else {
        path.lineTo(point.dx, point.dy);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = line
        ..strokeWidth = 2.5
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.miter,
    );
    for (var i = 0; i <= todayIndex; i++) {
      final point = Offset(x(i), y(thisWeek[i]));
      final isToday = i == todayIndex;
      canvas.drawCircle(
        point,
        isToday ? 5.5 : 4.5,
        Paint()..color = isToday ? today : dotFill,
      );
      canvas.drawCircle(
        point,
        isToday ? 5.5 : 4.5,
        Paint()
          ..color = isToday ? todayStroke : line
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }

    for (var i = 0; i < 7; i++) {
      _text(
        canvas,
        _days[i],
        Offset(x(i), size.height - 14),
        i == todayIndex ? labelActive : label,
        11,
        FontWeight.w700,
        center: true,
      );
    }
  }

  /// Draws a dashed line from [from] to [to].
  void _dashed(Canvas canvas, Offset from, Offset to, Paint paint) {
    final length = (to - from).distance;
    final direction = (to - from) / length; // a step of length 1
    var dashStart = 0.0;
    while (dashStart < length) {
      final dashEnd = math.min(dashStart + 5, length);
      canvas.drawLine(
        from + direction * dashStart,
        from + direction * dashEnd,
        paint,
      );
      dashStart += 10;
    }
  }

  void _text(
    Canvas canvas,
    String text,
    Offset at,
    Color color,
    double size,
    FontWeight weight, {
    bool center = false,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(color: color, fontSize: size, fontWeight: weight),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(canvas, center ? at - Offset(painter.width / 2, 0) : at);
  }

  @override
  bool shouldRepaint(_WeekFlowPainter old) => true;
}
