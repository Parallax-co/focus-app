// Detailed study stats. Tapping the blue summary card on the 기록 screen
// grows the card itself into a near-full-screen blue panel (this kind of
// animation is called a "container transform"). Closing shrinks it back.
import 'package:flutter/material.dart';

import '../services/stats.dart';
import '../services/storage.dart';
import '../theme/themes.dart';
import '../utils/format.dart';
import '../widgets/app_icon.dart';
import '../widgets/common.dart';
import '../widgets/motion.dart';

const _openCurve = Curves.easeInOutCubic;

const _dayLabels = ['월', '화', '수', '목', '금', '토', '일'];

// ─── Summary (used by the card and the top of the open panel) ────────────

/// The summary numbers (total, sessions, study days, average). Shared by the
/// card and the top of the expanded panel so the expansion reads as one piece.
class _SummaryHeader extends StatelessWidget {
  final List<Session> sessions;

  /// Shown at the top right, e.g. "자세히 >" on the card.
  final Widget? trailing;
  const _SummaryHeader({required this.sessions, this.trailing});

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final onPrimary = context.colors.onPrimary;

    var totalMs = 0;
    final studyDays = <int>{}; // a Set, so each day is only counted once
    for (final session in sessions) {
      totalMs += session.durationMs;
      studyDays.add(startOfDay(session.startTime));
    }

    var averageText = '—';
    if (sessions.isNotEmpty) {
      final averageMs = totalMs ~/ sessions.length;
      averageText = formatMs(_roundDownToMinute(averageMs));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: scaled(20),
          child: Row(
            children: [
              Text(
                '총 집중 시간',
                style: TextStyle(
                  fontSize: scaled(12),
                  color: onPrimary.withValues(alpha: 0.7),
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              // "?" means: only add it when it isn't null.
              ?trailing,
            ],
          ),
        ),
        SizedBox(height: scaled(4)),
        CountUp(
          value: totalMs,
          format: (value) => formatMs(_roundDownToMinute(value.round())),
          style: TextStyle(
            fontSize: scaled(30).clamp(0, 36),
            fontWeight: FontWeight.w800,
            letterSpacing: -0.5,
            color: onPrimary,
          ),
        ),
        SizedBox(height: scaled(16)),
        Container(height: 1, color: onPrimary.withValues(alpha: 0.15)),
        SizedBox(height: scaled(14)),
        Row(
          children: [
            _SummaryStat(label: '세션', value: '${sessions.length}회'),
            _SummaryStat(label: '공부한 날', value: '${studyDays.length}일'),
            _SummaryStat(label: '평균', value: averageText),
          ],
        ),
      ],
    );
  }
}

/// Drops the seconds, so 25m 40s becomes 25m.
int _roundDownToMinute(int ms) => ms ~/ 60000 * 60000;

/// One small "label over number" column in the summary.
class _SummaryStat extends StatelessWidget {
  final String label;
  final String value;
  const _SummaryStat({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final onPrimary = context.colors.onPrimary;
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: scaled(11),
              color: onPrimary.withValues(alpha: 0.65),
              fontWeight: FontWeight.w600,
            ),
          ),
          SizedBox(height: scaled(3)),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              maxLines: 1,
              style: TextStyle(
                fontSize: scaled(16),
                fontWeight: FontWeight.w800,
                color: onPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── The card on the 기록 list ───────────────────────────────────────────

/// The blue card on the 기록 list. Tap it to grow it into the stats panel.
class HistorySummaryCard extends StatefulWidget {
  final List<Session> sessions;
  const HistorySummaryCard({super.key, required this.sessions});

  @override
  State<HistorySummaryCard> createState() => _HistorySummaryCardState();
}

class _HistorySummaryCardState extends State<HistorySummaryCard> {
  /// Lets us find where the card is on screen, so the panel grows from there.
  final _cardKey = GlobalKey();

  /// True while the panel is open. The card hides itself then, so it
  /// looks like the card itself turned into the panel.
  bool _isOpen = false;

  Future<void> _open() async {
    final cardBox = _cardKey.currentContext?.findRenderObject() as RenderBox?;
    if (cardBox == null) return;
    final cardRect = cardBox.localToGlobal(Offset.zero) & cardBox.size;

    setState(() => _isOpen = true);
    final navigator = Navigator.of(context, rootNavigator: true);
    await navigator.push(
      _ExpandRoute(from: cardRect, sessions: widget.sessions),
    );
    if (mounted) setState(() => _isOpen = false);
  }

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final colors = context.colors;
    final faded = colors.onPrimary.withValues(alpha: 0.7);
    return Opacity(
      key: _cardKey,
      opacity: _isOpen ? 0 : 1,
      child: Tap(
        activeOpacity: 0.85,
        onTap: _open,
        child: Container(
          padding: EdgeInsets.fromLTRB(
            scaled(20),
            scaled(20),
            scaled(20),
            scaled(18),
          ),
          decoration: BoxDecoration(
            color: colors.primary,
            borderRadius: BorderRadius.circular(kSharp),
            boxShadow: primaryShadow(
              colors.primary,
              opacity: 0.22,
              blur: 18,
              dy: 8,
            ),
          ),
          child: _SummaryHeader(
            sessions: widget.sessions,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '자세히',
                  style: TextStyle(
                    fontSize: scaled(12),
                    color: faded,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                AppIcon('chevron-forward', size: scaled(16), color: faded),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─── The open panel ──────────────────────────────────────────────────────

/// A see-through page route, so the screen behind stays visible while the
/// panel grows.
class _ExpandRoute extends PageRoute<void> {
  final Rect from;
  final List<Session> sessions;
  _ExpandRoute({required this.from, required this.sessions});

  @override
  bool get opaque => false;
  @override
  bool get barrierDismissible => true;
  @override
  String? get barrierLabel => '닫기';
  @override
  Color? get barrierColor => const Color.fromRGBO(5, 12, 30, 0.45);
  @override
  bool get maintainState => true;
  @override
  Duration get transitionDuration => const Duration(milliseconds: 480);
  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 380);

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    return _ExpandedStats(from: from, sessions: sessions, animation: animation);
  }
}

class _ExpandedStats extends StatelessWidget {
  /// Where the card was, so the panel can grow out of it.
  final Rect from;
  final List<Session> sessions;

  /// Goes from 0 (closed) to 1 (fully open).
  final Animation<double> animation;
  const _ExpandedStats({
    required this.from,
    required this.sessions,
    required this.animation,
  });

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final colors = context.colors;
    final onPrimary = colors.onPrimary;
    final screen = MediaQuery.of(context);

    // Where the panel ends up: almost the whole screen.
    final openRect = Rect.fromLTRB(
      scaled(12),
      screen.padding.top + scaled(10),
      screen.size.width - scaled(12),
      screen.size.height - screen.padding.bottom - scaled(12),
    );
    final stats = _Stats.from(sessions);

    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        final openProgress = _openCurve.transform(animation.value);
        final panelRect = Rect.lerp(from, openRect, openProgress)!;

        // The details fade in once the panel has mostly grown,
        // and fade out first when it closes.
        final detailsProgress = const Interval(
          0.45,
          1,
          curve: Curves.easeOut,
        ).transform(animation.value);

        return Stack(
          children: [
            Positioned.fromRect(
              rect: panelRect,
              child: Container(
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: colors.primary,
                  borderRadius: BorderRadius.circular(kSharp),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(
                        alpha: 0.25 * openProgress,
                      ),
                      blurRadius: 30,
                      offset: const Offset(0, 12),
                    ),
                  ],
                ),
                // Lay the content out at the final size and reveal it as the
                // panel grows, so nothing jumps around mid-animation.
                child: OverflowBox(
                  alignment: Alignment.topLeft,
                  minWidth: openRect.width,
                  maxWidth: openRect.width,
                  minHeight: openRect.height,
                  maxHeight: openRect.height,
                  child: Material(
                    type: MaterialType.transparency,
                    child: ListView(
                      padding: EdgeInsets.fromLTRB(
                        scaled(20),
                        scaled(20),
                        scaled(20),
                        scaled(28),
                      ),
                      // No scrolling until the panel is fully open.
                      physics: openProgress < 1
                          ? const NeverScrollableScrollPhysics()
                          : null,
                      children: [
                        KeepAliveItem(
                          child: _SummaryHeader(sessions: sessions),
                        ),
                        SizedBox(height: scaled(22)),
                        KeepAliveItem(
                          child: Opacity(
                            opacity: detailsProgress,
                            child: Transform.translate(
                              offset: Offset(0, 20 * (1 - detailsProgress)),
                              child: _Details(stats: stats),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            // The close button stays in the panel's corner while it scrolls.
            Positioned(
              top: panelRect.top + scaled(16),
              left: panelRect.right - scaled(16) - scaled(32),
              child: Opacity(
                opacity: detailsProgress,
                child: Tap(
                  onTap: () => Navigator.of(context).pop(),
                  child: Container(
                    width: scaled(32),
                    height: scaled(32),
                    decoration: BoxDecoration(
                      color: onPrimary.withValues(alpha: 0.18),
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: AppIcon('close', size: scaled(17), color: onPrimary),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Everything below the summary, in light colours on blue.
class _Details extends StatelessWidget {
  final _Stats stats;
  const _Details({required this.stats});

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final onPrimary = context.colors.onPrimary;

    final bestDay = stats.bestDay;
    var bestDayText = '—';
    if (bestDay != null) {
      bestDayText = '${_shortDate(bestDay.date)} · ${formatMs(bestDay.ms)}';
    }

    var longestSessionText = '—';
    if (stats.longestSessionMs > 0) {
      longestSessionText = formatMs(stats.longestSessionMs);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _DetailSection(
          title: '이번 주',
          trailing: stats.weekChangeLabel,
          child: _WeekChart(days: stats.week, todayIndex: stats.todayIndex),
        ),
        Row(
          children: [
            _MiniStat(label: '이번 주', value: formatMs(stats.weekMs)),
            SizedBox(width: scaled(10)),
            _MiniStat(label: '이번 달', value: formatMs(stats.monthMs)),
          ],
        ),
        SizedBox(height: scaled(12)),
        _DetailSection(
          title: '최근 5주',
          trailing: '밝을수록 많이 공부',
          child: _Heatmap(
            dailyMs: stats.heatmapDays,
            busiestDayMs: stats.heatmapBusiestDayMs,
          ),
        ),
        _DetailSection(
          title: '과목별 시간',
          child: stats.subjects.isEmpty
              ? Text(
                  '아직 기록이 없어요',
                  style: TextStyle(
                    fontSize: scaled(13),
                    color: onPrimary.withValues(alpha: 0.6),
                  ),
                )
              : Column(
                  children: [
                    // Only the 6 biggest subjects.
                    for (final subject in stats.subjects.take(6))
                      _SubjectBar(
                        name: subject.name,
                        ms: subject.ms,
                        fraction: stats.totalMs == 0
                            ? 0
                            : subject.ms / stats.totalMs,
                      ),
                  ],
                ),
        ),
        _DetailSection(
          title: '나의 기록',
          child: Column(
            children: [
              _RecordRow(
                icon: 'flame',
                label: '현재 연속 공부일',
                value: '${stats.currentStreak}일',
              ),
              _RecordRow(
                icon: 'trophy',
                label: '최장 연속 공부일',
                value: '${stats.longestStreak}일',
              ),
              _RecordRow(
                icon: 'calendar-outline',
                label: '최고의 날',
                value: bestDayText,
              ),
              _RecordRow(
                icon: 'time-outline',
                label: '가장 긴 세션',
                value: longestSessionText,
              ),
              _RecordRow(
                icon: 'sunny-outline',
                label: '주로 공부하는 시간',
                value: stats.peakTime ?? '—',
                last: true,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// A see-through box with a title (and optional grey text on the right).
class _DetailSection extends StatelessWidget {
  final String title;
  final String? trailing;
  final Widget child;
  const _DetailSection({
    required this.title,
    required this.child,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final onPrimary = context.colors.onPrimary;
    final trailingText = trailing;
    return Container(
      margin: EdgeInsets.only(bottom: scaled(12)),
      padding: EdgeInsets.all(scaled(16)),
      decoration: BoxDecoration(
        color: onPrimary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(kSharp),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: scaled(15),
                  fontWeight: FontWeight.w800,
                  color: onPrimary,
                ),
              ),
              SizedBox(width: scaled(12)),
              if (trailingText != null)
                Expanded(
                  child: Text(
                    trailingText,
                    textAlign: TextAlign.right,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: scaled(12),
                      color: onPrimary.withValues(alpha: 0.6),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
          SizedBox(height: scaled(14)),
          child,
        ],
      ),
    );
  }
}

/// A small box with a label and a big number, two of them side by side.
class _MiniStat extends StatelessWidget {
  final String label;
  final String value;
  const _MiniStat({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final onPrimary = context.colors.onPrimary;
    return Expanded(
      child: Container(
        padding: EdgeInsets.all(scaled(14)),
        decoration: BoxDecoration(
          color: onPrimary.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(kSharp),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: scaled(12),
                color: onPrimary.withValues(alpha: 0.6),
                fontWeight: FontWeight.w600,
              ),
            ),
            SizedBox(height: scaled(4)),
            OneLineText(
              value,
              alignment: Alignment.centerLeft,
              style: TextStyle(
                fontSize: scaled(18),
                fontWeight: FontWeight.w800,
                color: onPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "11월 25일"
String _shortDate(DateTime date) => '${date.month}월 ${date.day}일';

// ─── The numbers ─────────────────────────────────────────────────────────

/// How long you studied on one weekday.
class _DayTotal {
  final String label; // '월', '화', ...
  final int ms;
  const _DayTotal(this.label, this.ms);
}

/// How long you studied one subject, in total.
class _SubjectTotal {
  final String name;
  final int ms;
  const _SubjectTotal(this.name, this.ms);
}

/// The day you studied the most.
class _BestDay {
  final DateTime date;
  final int ms;
  const _BestDay(this.date, this.ms);
}

/// Every number the panel shows, worked out once from the sessions.
class _Stats {
  final int totalMs;

  /// Monday to Sunday of this week.
  final List<_DayTotal> week;

  /// 0 = Monday ... 6 = Sunday.
  final int todayIndex;
  final int weekMs;

  /// Last week, but only up to the same weekday as today.
  final int lastWeekMs;
  final int monthMs;

  /// Study time for each of the last 35 days (5 weeks), oldest first.
  final List<int> heatmapDays;
  final int heatmapBusiestDayMs;

  /// Biggest subject first.
  final List<_SubjectTotal> subjects;
  final int currentStreak;
  final int longestStreak;
  final _BestDay? bestDay;
  final int longestSessionMs;

  /// Like '저녁 (18–24시)', or null if there's nothing yet.
  final String? peakTime;

  _Stats({
    required this.totalMs,
    required this.week,
    required this.todayIndex,
    required this.weekMs,
    required this.lastWeekMs,
    required this.monthMs,
    required this.heatmapDays,
    required this.heatmapBusiestDayMs,
    required this.subjects,
    required this.currentStreak,
    required this.longestStreak,
    required this.bestDay,
    required this.longestSessionMs,
    required this.peakTime,
  });

  /// Like '지난주 이맘때보다 +20%', or null when there's nothing to compare.
  String? get weekChangeLabel {
    if (lastWeekMs == 0) {
      if (weekMs == 0) return null;
      return '지난주 기록 없음';
    }
    final changePercent = ((weekMs - lastWeekMs) / lastWeekMs * 100).round();
    if (changePercent >= 0) return '지난주 이맘때보다 +$changePercent%';
    return '지난주 이맘때보다 $changePercent%'; // already has a minus sign
  }

  factory _Stats.from(List<Session> sessions) {
    final now = DateTime.now();
    final todayStartMs = startOfDay(now.millisecondsSinceEpoch);
    final msByDay = dailyTotals(sessions);

    var totalMs = 0;
    var longestSessionMs = 0;
    for (final session in sessions) {
      totalMs += session.durationMs;
      if (session.durationMs > longestSessionMs) {
        longestSessionMs = session.durationMs;
      }
    }

    // This week (Monday to Sunday).
    final mondayMs = weekMonday(now).millisecondsSinceEpoch;
    final week = <_DayTotal>[];
    var weekMs = 0;
    for (var dayIndex = 0; dayIndex < 7; dayIndex++) {
      final dayMs = msByDay[addDays(mondayMs, dayIndex)] ?? 0;
      week.add(_DayTotal(_dayLabels[dayIndex], dayMs));
      weekMs += dayMs;
    }
    final todayIndex = (now.weekday + 6) % 7; // DateTime.monday is 1

    // Last week, only Monday up to today's weekday, so that comparing on a
    // Wednesday isn't unfair.
    var lastWeekMs = 0;
    for (var dayIndex = 0; dayIndex <= todayIndex; dayIndex++) {
      lastWeekMs += msByDay[addDays(mondayMs, dayIndex - 7)] ?? 0;
    }

    // This month.
    final monthStartMs = DateTime(now.year, now.month).millisecondsSinceEpoch;
    var monthMs = 0;
    for (final session in sessions) {
      if (session.startTime >= monthStartMs) monthMs += session.durationMs;
    }

    // Heatmap: 5 full weeks, ending this Sunday.
    final heatmapStartMs = addDays(mondayMs, -28);
    final heatmapDays = <int>[];
    var heatmapBusiestDayMs = 0;
    for (var dayIndex = 0; dayIndex < 35; dayIndex++) {
      final dayMs = msByDay[addDays(heatmapStartMs, dayIndex)] ?? 0;
      heatmapDays.add(dayMs);
      if (dayMs > heatmapBusiestDayMs) heatmapBusiestDayMs = dayMs;
    }

    return _Stats(
      totalMs: totalMs,
      week: week,
      todayIndex: todayIndex,
      weekMs: weekMs,
      lastWeekMs: lastWeekMs,
      monthMs: monthMs,
      heatmapDays: heatmapDays,
      heatmapBusiestDayMs: heatmapBusiestDayMs,
      subjects: _subjectTotals(sessions),
      currentStreak: _currentStreak(msByDay, todayStartMs),
      longestStreak: _longestStreak(msByDay),
      bestDay: _findBestDay(msByDay),
      longestSessionMs: longestSessionMs,
      peakTime: _peakTimeOfDay(sessions),
    );
  }
}

/// Total time per subject, biggest first. Sessions with no subject are '기타'.
List<_SubjectTotal> _subjectTotals(List<Session> sessions) {
  final msBySubject = <String, int>{};
  for (final session in sessions) {
    var name = session.subject?.trim() ?? '';
    if (name.isEmpty) name = '기타';
    msBySubject[name] = (msBySubject[name] ?? 0) + session.durationMs;
  }

  final subjects = <_SubjectTotal>[];
  msBySubject.forEach((name, ms) => subjects.add(_SubjectTotal(name, ms)));
  subjects.sort((a, b) => b.ms.compareTo(a.ms));
  return subjects;
}

/// The longest run of days in a row with any study.
int _longestStreak(Map<int, int> msByDay) {
  final studyDays = msByDay.keys.toList();
  studyDays.sort();

  var longest = 0;
  var currentRun = 0;
  int? previousDay;
  for (final day in studyDays) {
    final continuesRun = previousDay != null && addDays(previousDay, 1) == day;
    if (continuesRun) {
      currentRun++;
    } else {
      currentRun = 1;
    }
    if (currentRun > longest) longest = currentRun;
    previousDay = day;
  }
  return longest;
}

/// How many days in a row you've studied, up to today.
int _currentStreak(Map<int, int> msByDay, int todayStartMs) {
  // Not having studied yet today doesn't break the streak,
  // so in that case we start counting from yesterday.
  var day = todayStartMs;
  if (!msByDay.containsKey(day)) day = prevDay(day);

  var streak = 0;
  while (msByDay.containsKey(day)) {
    streak++;
    day = prevDay(day);
  }
  return streak;
}

_BestDay? _findBestDay(Map<int, int> msByDay) {
  _BestDay? best;
  msByDay.forEach((dayStartMs, ms) {
    if (best == null || ms > best!.ms) {
      best = _BestDay(DateTime.fromMillisecondsSinceEpoch(dayStartMs), ms);
    }
  });
  return best;
}

String _timeOfDayLabel(int hour) {
  if (hour < 6) return '새벽 (0–6시)';
  if (hour < 12) return '아침 (6–12시)';
  if (hour < 18) return '오후 (12–18시)';
  return '저녁 (18–24시)';
}

/// The part of the day you study the most (by total time), or null.
String? _peakTimeOfDay(List<Session> sessions) {
  // The order here decides who wins a tie: the earlier one.
  final msByTimeOfDay = <String, int>{
    '아침 (6–12시)': 0,
    '오후 (12–18시)': 0,
    '저녁 (18–24시)': 0,
    '새벽 (0–6시)': 0,
  };
  for (final session in sessions) {
    final label = _timeOfDayLabel(session.start.hour);
    msByTimeOfDay[label] = msByTimeOfDay[label]! + session.durationMs;
  }

  String? peakLabel;
  var peakMs = 0;
  msByTimeOfDay.forEach((label, ms) {
    if (ms > peakMs) {
      peakLabel = label;
      peakMs = ms;
    }
  });
  return peakLabel;
}

// ─── Charts and rows ─────────────────────────────────────────────────────

class _WeekChart extends StatelessWidget {
  final List<_DayTotal> days;
  final int todayIndex;
  const _WeekChart({required this.days, required this.todayIndex});

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final onPrimary = context.colors.onPrimary;

    var longestDayMs = 0;
    for (final day in days) {
      if (day.ms > longestDayMs) longestDayMs = day.ms;
    }

    // Fixed slots for the labels and a flexible bar area, so nothing can
    // overflow whatever the screen size or system text size.
    return SizedBox(
      height: scaled(150),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var dayIndex = 0; dayIndex < days.length; dayIndex++)
            Expanded(
              child: _WeekChartColumn(
                day: days[dayIndex],
                dayIndex: dayIndex,
                isToday: dayIndex == todayIndex,
                longestDayMs: longestDayMs,
                onPrimary: onPrimary,
              ),
            ),
        ],
      ),
    );
  }
}

/// One day of the week chart: time label, bar, and weekday name.
class _WeekChartColumn extends StatelessWidget {
  final _DayTotal day;
  final int dayIndex;
  final bool isToday;
  final int longestDayMs;
  final Color onPrimary;
  const _WeekChartColumn({
    required this.day,
    required this.dayIndex,
    required this.isToday,
    required this.longestDayMs,
    required this.onPrimary,
  });

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final textOpacity = isToday ? 1.0 : 0.6;

    double barOpacity;
    if (isToday) {
      barOpacity = 1;
    } else if (day.ms == 0) {
      barOpacity = 0.12;
    } else {
      barOpacity = 0.4;
    }

    return Column(
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final labelHeight = scaled(16);
              final gap = scaled(4);
              final minBarHeight = scaled(4);
              final maxBarHeight = (constraints.maxHeight - labelHeight - gap)
                  .clamp(0.0, double.infinity);

              var barHeight = minBarHeight;
              if (longestDayMs > 0) {
                barHeight = (maxBarHeight * day.ms / longestDayMs).clamp(
                  minBarHeight,
                  maxBarHeight,
                );
              }

              return Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  SizedBox(
                    height: labelHeight,
                    child: day.ms > 0
                        ? FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              _shortDuration(day.ms),
                              style: TextStyle(
                                fontSize: scaled(10),
                                color: onPrimary.withValues(alpha: textOpacity),
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          )
                        : null,
                  ),
                  SizedBox(height: gap),
                  GrowIn(
                    value: barHeight,
                    // Each bar starts a little later than the one before.
                    duration: Duration(milliseconds: 700 + dayIndex * 60),
                    builder: (context, animatedHeight) => Container(
                      width: scaled(22),
                      height: animatedHeight,
                      decoration: BoxDecoration(
                        color: onPrimary.withValues(alpha: barOpacity),
                        borderRadius: BorderRadius.circular(scaled(7)),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        SizedBox(height: scaled(8)),
        SizedBox(
          height: scaled(18),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              day.label,
              style: TextStyle(
                fontSize: scaled(12),
                color: onPrimary.withValues(alpha: textOpacity),
                fontWeight: isToday ? FontWeight.w800 : FontWeight.w600,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Short labels above the bars: "1.5h", "12h", "40m", "<1m".
String _shortDuration(int ms) {
  final minutes = ms ~/ 60000;
  if (minutes == 0) return '<1m';
  if (minutes < 60) return '${minutes}m';
  final hours = minutes / 60;
  if (hours >= 10) return '${hours.round()}h';
  return '${hours.toStringAsFixed(1)}h';
}

/// A 7 x 5 grid of squares, one per day. Brighter = more study.
class _Heatmap extends StatelessWidget {
  /// 35 values, oldest first, starting on a Monday.
  final List<int> dailyMs;
  final int busiestDayMs;
  const _Heatmap({required this.dailyMs, required this.busiestDayMs});

  /// Square brightness for 1 to 4 "levels" of study.
  static const _levelOpacities = [0.25, 0.45, 0.7, 0.95];

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final onPrimary = context.colors.onPrimary;
    final todayStartMs = startOfDay(DateTime.now().millisecondsSinceEpoch);
    final firstDayMs = addDays(
      weekMonday(DateTime.now()).millisecondsSinceEpoch,
      -28,
    );

    Color squareColor(int ms) {
      if (ms == 0 || busiestDayMs == 0) {
        return onPrimary.withValues(alpha: 0.08);
      }
      // Split into 4 levels: 1 = a little ... 4 = close to your busiest day.
      final level = (ms / busiestDayMs * 4).ceil().clamp(1, 4);
      return onPrimary.withValues(alpha: _levelOpacities[level - 1]);
    }

    return Column(
      children: [
        Row(
          children: [
            for (final label in _dayLabels)
              Expanded(
                child: Center(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: scaled(11),
                      color: onPrimary.withValues(alpha: 0.6),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
          ],
        ),
        SizedBox(height: scaled(8)),
        for (var weekIndex = 0; weekIndex < 5; weekIndex++)
          Padding(
            padding: EdgeInsets.only(bottom: scaled(6)),
            child: Row(
              children: [
                for (var weekday = 0; weekday < 7; weekday++)
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: scaled(3)),
                      child: AspectRatio(
                        aspectRatio: 1,
                        child: Builder(
                          builder: (_) {
                            final cellIndex = weekIndex * 7 + weekday;
                            final dayMs = addDays(firstDayMs, cellIndex);
                            final isFuture = dayMs > todayStartMs;
                            final isToday = dayMs == todayStartMs;
                            return FadeSlideIn(
                              // Squares appear in a diagonal wave.
                              index: weekIndex + weekday,
                              offsetY: 6,
                              stagger: const Duration(milliseconds: 35),
                              child: Container(
                                decoration: BoxDecoration(
                                  color: isFuture
                                      ? Colors.transparent
                                      : squareColor(dailyMs[cellIndex]),
                                  borderRadius: BorderRadius.circular(
                                    scaled(6),
                                  ),
                                  border: isToday
                                      ? Border.all(color: onPrimary, width: 2)
                                      : null,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// A subject's name, time and share, with a bar under it.
class _SubjectBar extends StatelessWidget {
  final String name;
  final int ms;

  /// This subject's share of all study time, from 0 to 1.
  final double fraction;
  const _SubjectBar({
    required this.name,
    required this.ms,
    required this.fraction,
  });

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final onPrimary = context.colors.onPrimary;
    return Padding(
      padding: EdgeInsets.only(bottom: scaled(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: scaled(14),
                    fontWeight: FontWeight.w700,
                    color: onPrimary,
                  ),
                ),
              ),
              Text(
                formatMs(ms),
                style: TextStyle(
                  fontSize: scaled(13),
                  fontWeight: FontWeight.w700,
                  color: onPrimary,
                ),
              ),
              SizedBox(width: scaled(6)),
              SizedBox(
                width: scaled(36),
                child: Text(
                  '${(fraction * 100).round()}%',
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    fontSize: scaled(12),
                    color: onPrimary.withValues(alpha: 0.6),
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: scaled(6)),
          ClipRRect(
            borderRadius: BorderRadius.circular(scaled(4)),
            child: GrowIn(
              value: fraction.clamp(0, 1).toDouble(),
              builder: (context, animatedFraction) => LinearProgressIndicator(
                value: animatedFraction,
                minHeight: scaled(8),
                backgroundColor: onPrimary.withValues(alpha: 0.12),
                valueColor: AlwaysStoppedAnimation(onPrimary),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One row of 나의 기록: icon, label, and value. [last] hides the divider.
class _RecordRow extends StatelessWidget {
  final String icon;
  final String label;
  final String value;
  final bool last;
  const _RecordRow({
    required this.icon,
    required this.label,
    required this.value,
    this.last = false,
  });

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final onPrimary = context.colors.onPrimary;
    return Container(
      padding: EdgeInsets.symmetric(vertical: scaled(11)),
      decoration: BoxDecoration(
        border: last
            ? null
            : Border(
                bottom: BorderSide(color: onPrimary.withValues(alpha: 0.1)),
              ),
      ),
      child: Row(
        children: [
          Container(
            width: scaled(32),
            height: scaled(32),
            decoration: BoxDecoration(
              color: onPrimary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(scaled(10)),
            ),
            alignment: Alignment.center,
            child: AppIcon(icon, size: scaled(17), color: onPrimary),
          ),
          SizedBox(width: scaled(12)),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: scaled(14),
                color: onPrimary.withValues(alpha: 0.75),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          SizedBox(width: scaled(8)),
          // The value keeps its natural width (the label shrinks first),
          // up to a limit so it can't overflow.
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: scaled(190)),
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: scaled(14),
                fontWeight: FontWeight.w800,
                color: onPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
