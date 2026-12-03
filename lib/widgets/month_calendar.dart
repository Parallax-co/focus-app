// 공부 캘린더: one month as a grid of square day cells. Each cell shows the
// date on top and that day's study time at the bottom; the fill gets darker
// the longer you studied. Today is moon yellow with a dark outline.
import 'package:flutter/material.dart';

import 'common.dart';

class MonthCalendar extends StatefulWidget {
  /// Study time per day, keyed by the day's local-midnight epoch ms.
  final Map<int, int> daily;

  /// Called with the tapped day (past days and today only).
  final ValueChanged<DateTime>? onDayTap;
  const MonthCalendar({super.key, required this.daily, this.onDayTap});

  @override
  State<MonthCalendar> createState() => _MonthCalendarState();
}

class _MonthCalendarState extends State<MonthCalendar> {
  late DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  static const _weekdays = ['일', '월', '화', '수', '목', '금', '토'];

  static String _time(int ms) {
    final totalMinutes = ms ~/ 60000;
    if (totalMinutes <= 0) return ms > 0 ? '<1m' : '—';
    final hours = totalMinutes ~/ 60;
    final minutes = totalMinutes % 60;
    if (hours == 0) return '${minutes}m';
    if (minutes == 0) return '${hours}h';
    return '${hours}h ${minutes}m';
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final isCurrent = _month.year == now.year && _month.month == now.month;
    final first = DateTime(_month.year, _month.month, 1);
    final daysIn = DateTime(_month.year, _month.month + 1, 0).day;
    final lead = first.weekday % 7; // Sunday-first grid

    // Fill: none / under 1h / 1–3h / 3h+.
    (Color, Color) look(int ms, bool isToday) {
      if (isToday) return (colors.secondary, colors.onSecondary);
      if (ms <= 0) return (colors.surfaceAlt, colors.text);
      if (ms < 3600000) return (colors.tintStrong, colors.ink);
      if (ms < 3 * 3600000) return (colors.primary, Colors.white);
      return (colors.heat.last, colors.bg);
    }

    Widget pillBtn(IconData icon, VoidCallback? onTap) => Tap(
      onTap: onTap,
      child: Opacity(
        opacity: onTap == null ? 0.3 : 1,
        child: Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(color: colors.bg, shape: BoxShape.circle),
          child: Icon(icon, size: 20, color: colors.text),
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              flex: 3,
              child: Container(
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  color: colors.surface,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    pillBtn(
                      Icons.chevron_left_rounded,
                      () => setState(
                        () => _month = DateTime(_month.year, _month.month - 1),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Flexible(
                      child: OneLineText(
                        '${_month.year}년 ${_month.month}월',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: colors.text,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    pillBtn(
                      Icons.chevron_right_rounded,
                      isCurrent
                          ? null
                          : () => setState(
                              () => _month = DateTime(
                                _month.year,
                                _month.month + 1,
                              ),
                            ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              flex: 2,
              child: OneLineText(
                '공부 캘린더',
                alignment: Alignment.centerRight,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: colors.text,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            for (final d in _weekdays)
              Expanded(
                child: Text(
                  d,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: colors.textFaint,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        GridView.count(
          crossAxisCount: 7,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 5,
          crossAxisSpacing: 5,
          childAspectRatio: 1 / 1.12,
          padding: EdgeInsets.zero,
          children: [
            for (var i = 0; i < lead; i++) const SizedBox.shrink(),
            for (var day = 1; day <= daysIn; day++)
              () {
                final date = DateTime(_month.year, _month.month, day);
                final ms = widget.daily[date.millisecondsSinceEpoch] ?? 0;
                final isToday = date == today;
                final future = date.isAfter(today);
                final (bg, fg) = look(ms, isToday);
                return Tap(
                  onTap: future || widget.onDayTap == null
                      ? null
                      : () => widget.onDayTap!(date),
                  child: Opacity(
                    opacity: future ? 0.35 : 1,
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(5, 5, 4, 4),
                      decoration: BoxDecoration(
                        color: bg,
                        borderRadius: BorderRadius.circular(7),
                      ),
                      // Outline drawn on top so it doesn't eat into the content.
                      foregroundDecoration: isToday
                          ? BoxDecoration(
                              borderRadius: BorderRadius.circular(7),
                              border: Border.all(
                                color: colors.onSecondary,
                                width: 2,
                              ),
                            )
                          : null,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Flexible(
                            child: OneLineText(
                              '$day',
                              alignment: Alignment.topLeft,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: fg,
                              ),
                            ),
                          ),
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.bottomLeft,
                              child: Text(
                                future ? '' : _time(ms),
                                style: TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.3,
                                  color: fg.withValues(
                                    alpha: ms > 0 || isToday ? 0.9 : 0.45,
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
              }(),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          alignment: WrapAlignment.end,
          spacing: 12,
          children: [
            for (final (col, label) in [
              (colors.surfaceAlt, '없음'),
              (colors.tintStrong, '~1h'),
              (colors.primary, '1~3h'),
              (colors.heat.last, '3h+'),
              (colors.secondary, '오늘'),
            ])
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: col,
                      borderRadius: BorderRadius.circular(3),
                      border: Border.all(color: colors.border),
                    ),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: colors.textFaint,
                    ),
                  ),
                ],
              ),
          ],
        ),
      ],
    );
  }
}
