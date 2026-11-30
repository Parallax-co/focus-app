// Detailed study stats. Tapping the navy summary card on the 기록 screen
// expands the card itself into a near-full-screen navy modal (a container
// transform); closing shrinks it back into the card.
import 'package:flutter/material.dart';

import '../theme/themes.dart';

import '../services/stats.dart';
import '../services/storage.dart';
import '../utils/format.dart';
import '../widgets/app_icon.dart';
import '../widgets/common.dart';
import '../widgets/motion.dart';

const _openCurve = Curves.easeInOutCubic;

/// The summary numbers (total, sessions, study days, average). Shared by the
/// card and the top of the expanded modal so the expansion reads as one piece.
class _SummaryHeader extends StatelessWidget {
  final List<Session> sessions;
  final Widget? trailing;
  const _SummaryHeader({required this.sessions, this.trailing});

  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    final on = context.colors.onPrimary;
    final totalMs = sessions.fold<int>(0, (a, s) => a + s.durationMs);
    final studyDays = sessions
        .map((s) => startOfDay(s.startTime))
        .toSet()
        .length;
    final avgMs = sessions.isEmpty
        ? 0
        : (totalMs ~/ sessions.length) ~/ 60000 * 60000;

    Widget stat(String label, String value) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: rs(11),
              color: on.withValues(alpha: 0.65),
              fontWeight: FontWeight.w600,
            ),
          ),
          SizedBox(height: rs(3)),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              maxLines: 1,
              style: TextStyle(
                fontSize: rs(16),
                fontWeight: FontWeight.w800,
                color: on,
              ),
            ),
          ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: rs(20),
          child: Row(
            children: [
              Text(
                '총 집중 시간',
                style: TextStyle(
                  fontSize: rs(12),
                  color: on.withValues(alpha: 0.7),
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              if (trailing != null) trailing!,
            ],
          ),
        ),
        SizedBox(height: rs(4)),
        CountUp(
          value: totalMs,
          format: (v) => formatMs(v.round() ~/ 60000 * 60000),
          style: TextStyle(
            fontSize: rs(30).clamp(0, 36),
            fontWeight: FontWeight.w800,
            letterSpacing: -0.5,
            color: on,
          ),
        ),
        SizedBox(height: rs(16)),
        Container(height: 1, color: on.withValues(alpha: 0.15)),
        SizedBox(height: rs(14)),
        Row(
          children: [
            stat('세션', '${sessions.length}회'),
            stat('공부한 날', '$studyDays일'),
            stat('평균', sessions.isEmpty ? '—' : formatMs(avgMs)),
          ],
        ),
      ],
    );
  }
}

/// The navy card on the 기록 list. Tap to expand it into the stats modal.
class HistorySummaryCard extends StatefulWidget {
  final List<Session> sessions;
  const HistorySummaryCard({super.key, required this.sessions});

  @override
  State<HistorySummaryCard> createState() => _HistorySummaryCardState();
}

class _HistorySummaryCardState extends State<HistorySummaryCard> {
  final _key = GlobalKey();
  bool _open = false; // hide the card while its expanded copy is on screen

  Future<void> _expand() async {
    final box = _key.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return;
    final rect = box.localToGlobal(Offset.zero) & box.size;
    setState(() => _open = true);
    await Navigator.of(
      context,
      rootNavigator: true,
    ).push(_ExpandRoute(from: rect, sessions: widget.sessions));
    if (mounted) setState(() => _open = false);
  }

  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    final colors = context.colors;
    final on = colors.onPrimary;
    return Opacity(
      key: _key,
      opacity: _open ? 0 : 1,
      child: Tap(
        activeOpacity: 0.85,
        onTap: _expand,
        child: Container(
          padding: EdgeInsets.fromLTRB(rs(20), rs(20), rs(20), rs(18)),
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
                    fontSize: rs(12),
                    color: on.withValues(alpha: 0.7),
                    fontWeight: FontWeight.w600,
                  ),
                ),
                AppIcon(
                  'chevron-forward',
                  size: rs(16),
                  color: on.withValues(alpha: 0.7),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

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
  ) => _ExpandedStats(from: from, sessions: sessions, animation: animation);
}

class _ExpandedStats extends StatelessWidget {
  final Rect from;
  final List<Session> sessions;
  final Animation<double> animation;
  const _ExpandedStats({
    required this.from,
    required this.sessions,
    required this.animation,
  });

  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    final colors = context.colors;
    final mq = MediaQuery.of(context);
    final to = Rect.fromLTRB(
      rs(12),
      mq.padding.top + rs(10),
      mq.size.width - rs(12),
      mq.size.height - mq.padding.bottom - rs(12),
    );
    final st = _Stats.from(sessions);
    final on = colors.onPrimary;

    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        final t = _openCurve.transform(animation.value);
        final rect = Rect.lerp(from, to, t)!;
        final radius = kSharp;
        // Details appear once the card has mostly grown, and leave first on close.
        final detailT = const Interval(
          0.45,
          1,
          curve: Curves.easeOut,
        ).transform(animation.value);
        return Stack(
          children: [
            Positioned.fromRect(
              rect: rect,
              child: Container(
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: colors.primary,
                  borderRadius: BorderRadius.circular(radius),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.25 * t),
                      blurRadius: 30,
                      offset: const Offset(0, 12),
                    ),
                  ],
                ),
                // Lay the content out at the final size and reveal it as the
                // card grows, so nothing reflows mid-animation.
                child: OverflowBox(
                  alignment: Alignment.topLeft,
                  minWidth: to.width,
                  maxWidth: to.width,
                  minHeight: to.height,
                  maxHeight: to.height,
                  child: Material(
                    type: MaterialType.transparency,
                    child: ListView(
                      padding: EdgeInsets.fromLTRB(
                        rs(20),
                        rs(20),
                        rs(20),
                        rs(28),
                      ),
                      physics: t < 1
                          ? const NeverScrollableScrollPhysics()
                          : null,
                      children: [
                        KeepAliveItem(child: _SummaryHeader(sessions: sessions)),
                        SizedBox(height: rs(22)),
                        KeepAliveItem(
                          child: Opacity(
                            opacity: detailT,
                            child: Transform.translate(
                              offset: Offset(0, 20 * (1 - detailT)),
                              child: _Details(st: st),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            // Close button stays pinned to the modal's corner while content scrolls.
            Positioned(
              top: rect.top + rs(16),
              left: rect.right - rs(16) - rs(32),
              child: Opacity(
                opacity: detailT,
                child: Tap(
                  onTap: () => Navigator.of(context).pop(),
                  child: Container(
                    width: rs(32),
                    height: rs(32),
                    decoration: BoxDecoration(
                      color: on.withValues(alpha: 0.18),
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: AppIcon('close', size: rs(17), color: on),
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

/// Everything below the summary, styled light-on-navy.
class _Details extends StatelessWidget {
  final _Stats st;
  const _Details({required this.st});

  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    final on = context.colors.onPrimary;

    Widget section(String title, Widget child, {String? trailing}) => Container(
      margin: EdgeInsets.only(bottom: rs(12)),
      padding: EdgeInsets.all(rs(16)),
      decoration: BoxDecoration(
        color: on.withValues(alpha: 0.08),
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
                  fontSize: rs(15),
                  fontWeight: FontWeight.w800,
                  color: on,
                ),
              ),
              SizedBox(width: rs(12)),
              if (trailing != null)
                Expanded(
                  child: Text(
                    trailing,
                    textAlign: TextAlign.right,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: rs(12),
                      color: on.withValues(alpha: 0.6),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
          SizedBox(height: rs(14)),
          child,
        ],
      ),
    );

    Widget mini(String label, String value) => Expanded(
      child: Container(
        padding: EdgeInsets.all(rs(14)),
        decoration: BoxDecoration(
          color: on.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(kSharp),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: rs(12),
                color: on.withValues(alpha: 0.6),
                fontWeight: FontWeight.w600,
              ),
            ),
            SizedBox(height: rs(4)),
            Text(
              value,
              style: TextStyle(
                fontSize: rs(18),
                fontWeight: FontWeight.w800,
                color: on,
              ),
            ),
          ],
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        section(
          '이번 주',
          _WeekChart(days: st.week, todayIndex: st.todayIndex),
          trailing: st.weekDeltaLabel,
        ),
        Row(
          children: [
            mini('이번 주', formatMs(st.weekMs)),
            SizedBox(width: rs(10)),
            mini('이번 달', formatMs(st.monthMs)),
          ],
        ),
        SizedBox(height: rs(12)),
        section(
          '최근 5주',
          _Heatmap(cells: st.heat, max: st.heatMax),
          trailing: '밝을수록 많이 공부',
        ),
        section(
          '과목별 시간',
          st.subjects.isEmpty
              ? Text(
                  '아직 기록이 없어요',
                  style: TextStyle(
                    fontSize: rs(13),
                    color: on.withValues(alpha: 0.6),
                  ),
                )
              : Column(
                  children: [
                    for (final sub in st.subjects.take(6))
                      _SubjectBar(
                        name: sub.$1,
                        ms: sub.$2,
                        fraction: st.totalMs == 0 ? 0 : sub.$2 / st.totalMs,
                      ),
                  ],
                ),
        ),
        section(
          '나의 기록',
          Column(
            children: [
              _RecordRow(
                icon: 'flame',
                label: '현재 연속 공부일',
                value: '${st.currentStreak}일',
              ),
              _RecordRow(
                icon: 'trophy',
                label: '최장 연속 공부일',
                value: '${st.longestStreak}일',
              ),
              _RecordRow(
                icon: 'calendar-outline',
                label: '최고의 날',
                value: st.bestDay == null
                    ? '—'
                    : '${_shortDate(st.bestDay!.$1)} · ${formatMs(st.bestDay!.$2)}',
              ),
              _RecordRow(
                icon: 'time-outline',
                label: '가장 긴 세션',
                value: st.longestSession == 0
                    ? '—'
                    : formatMs(st.longestSession),
              ),
              _RecordRow(
                icon: 'sunny-outline',
                label: '주로 공부하는 시간',
                value: st.peakTime ?? '—',
                last: true,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

String _shortDate(DateTime d) => '${d.month}월 ${d.day}일';

class _Stats {
  final int totalMs;
  final List<(String, int)> week; // label, ms (Mon..Sun)
  final int todayIndex;
  final int weekMs;
  final int lastWeekMs;
  final int monthMs;
  final List<int> heat; // 35 days, oldest first
  final int heatMax;
  final List<(String, int)> subjects;
  final int currentStreak;
  final int longestStreak;
  final (DateTime, int)? bestDay;
  final int longestSession;
  final String? peakTime;

  _Stats({
    required this.totalMs,
    required this.week,
    required this.todayIndex,
    required this.weekMs,
    required this.lastWeekMs,
    required this.monthMs,
    required this.heat,
    required this.heatMax,
    required this.subjects,
    required this.currentStreak,
    required this.longestStreak,
    required this.bestDay,
    required this.longestSession,
    required this.peakTime,
  });

  String? get weekDeltaLabel {
    if (lastWeekMs == 0) return weekMs == 0 ? null : '지난주 기록 없음';
    final pct = ((weekMs - lastWeekMs) / lastWeekMs * 100).round();
    return pct >= 0 ? '지난주 이맘때보다 +$pct%' : '지난주 이맘때보다 $pct%';
  }

  factory _Stats.from(List<Session> sessions) {
    final now = DateTime.now();
    final today = startOfDay(now.millisecondsSinceEpoch);
    final daily = dailyTotals(sessions);
    final totalMs = sessions.fold<int>(0, (a, s) => a + s.durationMs);

    // Week (Mon..Sun) and last week.
    final monday = weekMonday(now).millisecondsSinceEpoch;
    const labels = ['월', '화', '수', '목', '금', '토', '일'];
    final week = [
      for (var i = 0; i < 7; i++) (labels[i], daily[addDays(monday, i)] ?? 0),
    ];
    final weekMs = week.fold<int>(0, (a, d) => a + d.$2);
    final todayIndex = (now.weekday + 6) % 7;
    // Compare with the same days of last week (Mon..today), so mid-week isn't unfair.
    var lastWeekMs = 0;
    for (var i = 0; i <= todayIndex; i++) {
      lastWeekMs += daily[addDays(monday, i - 7)] ?? 0;
    }

    // This month.
    final monthStart = DateTime(now.year, now.month).millisecondsSinceEpoch;
    final monthMs = sessions
        .where((s) => s.startTime >= monthStart)
        .fold<int>(0, (a, s) => a + s.durationMs);

    // Heatmap: 5 full weeks ending this Sunday.
    final heatStart = addDays(monday, -28);
    final heat = [
      for (var i = 0; i < 35; i++) daily[addDays(heatStart, i)] ?? 0,
    ];
    final heatMax = heat.fold<int>(0, (a, b) => a > b ? a : b);

    // Subjects.
    final bySubject = <String, int>{};
    for (final s in sessions) {
      final name = (s.subject?.trim().isNotEmpty ?? false)
          ? s.subject!.trim()
          : '기타';
      bySubject[name] = (bySubject[name] ?? 0) + s.durationMs;
    }
    final subjects = bySubject.entries.map((e) => (e.key, e.value)).toList()
      ..sort((a, b) => b.$2.compareTo(a.$2));

    // Streaks (any study on a day counts).
    final days = daily.keys.toList()..sort();
    var longest = 0, run = 0;
    int? prev;
    for (final d in days) {
      run = (prev != null && addDays(prev, 1) == d) ? run + 1 : 1;
      if (run > longest) longest = run;
      prev = d;
    }
    var current = 0;
    var check = daily.containsKey(today)
        ? today
        : prevDay(today); // today not studied yet doesn't break it
    while (daily.containsKey(check)) {
      current++;
      check = prevDay(check);
    }

    // Best day, longest session.
    (DateTime, int)? best;
    daily.forEach((k, v) {
      if (best == null || v > best!.$2)
        best = (DateTime.fromMillisecondsSinceEpoch(k), v);
    });
    final longestSession = sessions.fold<int>(
      0,
      (a, s) => s.durationMs > a ? s.durationMs : a,
    );

    // Peak time of day, weighted by minutes.
    final buckets = <String, int>{
      '아침 (6–12시)': 0,
      '오후 (12–18시)': 0,
      '저녁 (18–24시)': 0,
      '새벽 (0–6시)': 0,
    };
    for (final s in sessions) {
      final h = s.start.hour;
      final key = h < 6
          ? '새벽 (0–6시)'
          : h < 12
          ? '아침 (6–12시)'
          : h < 18
          ? '오후 (12–18시)'
          : '저녁 (18–24시)';
      buckets[key] = buckets[key]! + s.durationMs;
    }
    final peak = buckets.entries.reduce((a, b) => b.value > a.value ? b : a);

    return _Stats(
      totalMs: totalMs,
      week: week,
      todayIndex: todayIndex,
      weekMs: weekMs,
      lastWeekMs: lastWeekMs,
      monthMs: monthMs,
      heat: heat,
      heatMax: heatMax,
      subjects: subjects,
      currentStreak: current,
      longestStreak: longest,
      bestDay: best,
      longestSession: longestSession,
      peakTime: peak.value == 0 ? null : peak.key,
    );
  }
}

class _WeekChart extends StatelessWidget {
  final List<(String, int)> days;
  final int todayIndex;
  const _WeekChart({required this.days, required this.todayIndex});

  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    final on = context.colors.onPrimary;
    final max = days.fold<int>(0, (a, d) => d.$2 > a ? d.$2 : a);
    // Fixed slots for the labels and a flexible bar area, so nothing can
    // overflow whatever the screen size or system text size.
    return SizedBox(
      height: rs(150),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < days.length; i++)
            Expanded(
              child: Column(
                children: [
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, c) {
                        final labelH = rs(16), gap = rs(4);
                        final barMax = (c.maxHeight - labelH - gap).clamp(
                          0.0,
                          double.infinity,
                        );
                        final target = max == 0
                            ? rs(4)
                            : (barMax * days[i].$2 / max).clamp(rs(4), barMax);
                        return Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            SizedBox(
                              height: labelH,
                              child: days[i].$2 > 0
                                  ? FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        _compact(days[i].$2),
                                        style: TextStyle(
                                          fontSize: rs(10),
                                          color: on.withValues(
                                            alpha: i == todayIndex ? 1 : 0.6,
                                          ),
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    )
                                  : null,
                            ),
                            SizedBox(height: gap),
                            GrowIn(
                              value: target,
                              duration: Duration(milliseconds: 700 + i * 60),
                              builder: (context, barH) => Container(
                                width: rs(22),
                                height: barH,
                                decoration: BoxDecoration(
                                  color: on.withValues(
                                    alpha: i == todayIndex
                                        ? 1
                                        : (days[i].$2 == 0 ? 0.12 : 0.4),
                                  ),
                                  borderRadius: BorderRadius.circular(rs(7)),
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                  SizedBox(height: rs(8)),
                  SizedBox(
                    height: rs(18),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        days[i].$1,
                        style: TextStyle(
                          fontSize: rs(12),
                          color: on.withValues(
                            alpha: i == todayIndex ? 1 : 0.6,
                          ),
                          fontWeight: i == todayIndex
                              ? FontWeight.w800
                              : FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// "1.5h", "40m": short labels above bars.
String _compact(int ms) {
  final mins = ms ~/ 60000;
  if (mins >= 60) {
    final h = mins / 60;
    return h >= 10 ? '${h.round()}h' : '${h.toStringAsFixed(1)}h';
  }
  return mins == 0 ? '<1m' : '${mins}m';
}

class _Heatmap extends StatelessWidget {
  final List<int> cells;
  final int max;
  const _Heatmap({required this.cells, required this.max});

  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    final on = context.colors.onPrimary;
    const labels = ['월', '화', '수', '목', '금', '토', '일'];
    final today = startOfDay(DateTime.now().millisecondsSinceEpoch);
    final start = addDays(
      weekMonday(DateTime.now()).millisecondsSinceEpoch,
      -28,
    );

    Color colorFor(int ms) {
      if (ms == 0 || max == 0) return on.withValues(alpha: 0.08);
      final level = (ms / max * 4).ceil().clamp(
        1,
        4,
      ); // 1 (faint) .. 4 (bright)
      return on.withValues(alpha: const [0.25, 0.45, 0.7, 0.95][level - 1]);
    }

    return Column(
      children: [
        Row(
          children: [
            for (final l in labels)
              Expanded(
                child: Center(
                  child: Text(
                    l,
                    style: TextStyle(
                      fontSize: rs(11),
                      color: on.withValues(alpha: 0.6),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
          ],
        ),
        SizedBox(height: rs(8)),
        for (var w = 0; w < 5; w++)
          Padding(
            padding: EdgeInsets.only(bottom: rs(6)),
            child: Row(
              children: [
                for (var d = 0; d < 7; d++)
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: rs(3)),
                      child: AspectRatio(
                        aspectRatio: 1,
                        child: Builder(
                          builder: (_) {
                            final i = w * 7 + d;
                            final day = addDays(start, i);
                            return FadeSlideIn(
                              index: w + d,
                              offsetY: 6,
                              stagger: const Duration(milliseconds: 35),
                              child: Container(
                                decoration: BoxDecoration(
                                  color: day > today
                                      ? Colors.transparent
                                      : colorFor(cells[i]),
                                  borderRadius: BorderRadius.circular(rs(6)),
                                  border: day == today
                                      ? Border.all(color: on, width: 2)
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

class _SubjectBar extends StatelessWidget {
  final String name;
  final int ms;
  final double fraction;
  const _SubjectBar({
    required this.name,
    required this.ms,
    required this.fraction,
  });

  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    final on = context.colors.onPrimary;
    return Padding(
      padding: EdgeInsets.only(bottom: rs(12)),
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
                    fontSize: rs(14),
                    fontWeight: FontWeight.w700,
                    color: on,
                  ),
                ),
              ),
              Text(
                formatMs(ms),
                style: TextStyle(
                  fontSize: rs(13),
                  fontWeight: FontWeight.w700,
                  color: on,
                ),
              ),
              SizedBox(width: rs(6)),
              SizedBox(
                width: rs(36),
                child: Text(
                  '${(fraction * 100).round()}%',
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    fontSize: rs(12),
                    color: on.withValues(alpha: 0.6),
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: rs(6)),
          ClipRRect(
            borderRadius: BorderRadius.circular(rs(4)),
            child: GrowIn(
              value: fraction.clamp(0, 1).toDouble(),
              builder: (context, v) => LinearProgressIndicator(
                value: v,
                minHeight: rs(8),
                backgroundColor: on.withValues(alpha: 0.12),
                valueColor: AlwaysStoppedAnimation(on),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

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
    final rs = Rs.of(context);
    final on = context.colors.onPrimary;
    return Container(
      padding: EdgeInsets.symmetric(vertical: rs(11)),
      decoration: BoxDecoration(
        border: last
            ? null
            : Border(bottom: BorderSide(color: on.withValues(alpha: 0.1))),
      ),
      child: Row(
        children: [
          Container(
            width: rs(32),
            height: rs(32),
            decoration: BoxDecoration(
              color: on.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(rs(10)),
            ),
            alignment: Alignment.center,
            child: AppIcon(icon, size: rs(17), color: on),
          ),
          SizedBox(width: rs(12)),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: rs(14),
                color: on.withValues(alpha: 0.75),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          SizedBox(width: rs(8)),
          // Value keeps its natural width (label shrinks first), capped so it can't overflow.
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: rs(190)),
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: rs(14),
                fontWeight: FontWeight.w800,
                color: on,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
