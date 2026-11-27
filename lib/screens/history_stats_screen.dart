// Detailed study stats, opened by tapping the summary card on the 기록 screen.
// The card flies up with a Hero animation and the details fade in below it.
import 'package:flutter/material.dart';

import '../services/stats.dart';
import '../services/storage.dart';
import '../utils/format.dart';
import '../widgets/app_icon.dart';
import '../widgets/common.dart';

const historySummaryHeroTag = 'history-summary-card';

/// The navy summary card. Used on the 기록 list and as the header of the
/// detail screen, so the Hero flight is seamless.
class HistorySummaryCard extends StatelessWidget {
  final List<Session> sessions;
  final bool expanded;
  final VoidCallback? onTap;
  const HistorySummaryCard({super.key, required this.sessions, this.expanded = false, this.onTap});

  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    final colors = context.colors;
    final totalMs = sessions.fold<int>(0, (a, s) => a + s.durationMs);
    final studyDays = sessions.map((s) => startOfDay(s.startTime)).toSet().length;
    final avgMs = sessions.isEmpty ? 0 : (totalMs ~/ sessions.length) ~/ 60000 * 60000;
    final on = colors.onPrimary;

    Widget stat(String label, String value) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: TextStyle(fontSize: rs(11), color: on.withValues(alpha: 0.65), fontWeight: FontWeight.w600)),
            SizedBox(height: rs(3)),
            Text(value, style: TextStyle(fontSize: rs(16), fontWeight: FontWeight.w800, color: on)),
          ]),
        );

    final card = Container(
      padding: EdgeInsets.fromLTRB(rs(20), rs(20), rs(20), rs(18)),
      decoration: BoxDecoration(
        color: colors.primary,
        borderRadius: BorderRadius.circular(rs(22)),
        boxShadow: primaryShadow(colors.primary, opacity: 0.22, blur: 18, dy: 8),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text('총 집중 시간',
              style: TextStyle(fontSize: rs(12), color: on.withValues(alpha: 0.7), fontWeight: FontWeight.w600)),
          const Spacer(),
          if (!expanded)
            Row(children: [
              Text('자세히', style: TextStyle(fontSize: rs(12), color: on.withValues(alpha: 0.7), fontWeight: FontWeight.w600)),
              AppIcon('chevron-forward', size: rs(16), color: on.withValues(alpha: 0.7)),
            ]),
        ]),
        SizedBox(height: rs(4)),
        Text(formatMs(totalMs),
            style: TextStyle(fontSize: rs(30).clamp(0, 36), fontWeight: FontWeight.w800, letterSpacing: -0.5, color: on)),
        SizedBox(height: rs(16)),
        Container(height: 1, color: on.withValues(alpha: 0.15)),
        SizedBox(height: rs(14)),
        Row(children: [
          stat('세션', '${sessions.length}회'),
          stat('공부한 날', '$studyDays일'),
          stat('평균', sessions.isEmpty ? '—' : formatMs(avgMs)),
        ]),
      ]),
    );

    return Hero(
      tag: historySummaryHeroTag,
      // Material keeps text styles intact while the card is in flight.
      child: Material(
        type: MaterialType.transparency,
        child: onTap == null ? card : Tap(activeOpacity: 0.85, onTap: onTap, child: card),
      ),
    );
  }
}

/// Opens the detail screen above the tab bar with a Hero transition.
Future<void> openHistoryStats(BuildContext context, List<Session> sessions) {
  return Navigator.of(context, rootNavigator: true).push(PageRouteBuilder(
    transitionDuration: const Duration(milliseconds: 420),
    reverseTransitionDuration: const Duration(milliseconds: 320),
    pageBuilder: (_, __, ___) => HistoryStatsScreen(sessions: sessions),
    transitionsBuilder: (_, anim, __, child) => FadeTransition(
      opacity: CurvedAnimation(parent: anim, curve: Curves.easeOut),
      child: child,
    ),
  ));
}

class HistoryStatsScreen extends StatelessWidget {
  final List<Session> sessions;
  const HistoryStatsScreen({super.key, required this.sessions});

  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    final colors = context.colors;
    final route = ModalRoute.of(context);
    final st = _Stats.from(sessions);

    Widget sectionCard(String title, Widget child, {String? trailing}) => Container(
          margin: EdgeInsets.only(bottom: rs(14)),
          padding: EdgeInsets.all(rs(18)),
          decoration: BoxDecoration(color: colors.surface, borderRadius: BorderRadius.circular(rs(20))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Text(title, style: TextStyle(fontSize: rs(15), fontWeight: FontWeight.w800, color: colors.text)),
              const Spacer(),
              if (trailing != null)
                Text(trailing, style: TextStyle(fontSize: rs(12), color: colors.textFaint, fontWeight: FontWeight.w600)),
            ]),
            SizedBox(height: rs(14)),
            child,
          ]),
        );

    final details = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // This week vs last week, with a bar per day.
      sectionCard(
        '이번 주',
        _WeekChart(days: st.week, todayIndex: st.todayIndex),
        trailing: st.weekDeltaLabel,
      ),
      Row(children: [
        Expanded(child: _MiniStat(label: '이번 주', value: formatMs(st.weekMs))),
        SizedBox(width: rs(10)),
        Expanded(child: _MiniStat(label: '이번 달', value: formatMs(st.monthMs))),
      ]),
      SizedBox(height: rs(14)),

      // Last 5 weeks heatmap.
      sectionCard('최근 5주', _Heatmap(cells: st.heat, max: st.heatMax), trailing: '진할수록 많이 공부'),

      // Time by subject.
      sectionCard(
        '과목별 시간',
        st.subjects.isEmpty
            ? Text('아직 기록이 없어요', style: TextStyle(fontSize: rs(13), color: colors.textFaint))
            : Column(children: [
                for (final sub in st.subjects.take(6))
                  _SubjectBar(name: sub.$1, ms: sub.$2, fraction: st.totalMs == 0 ? 0 : sub.$2 / st.totalMs),
              ]),
      ),

      // Records.
      sectionCard(
        '나의 기록',
        Column(children: [
          _RecordRow(icon: 'flame', label: '현재 연속 공부일', value: '${st.currentStreak}일'),
          _RecordRow(icon: 'trophy', label: '최장 연속 공부일', value: '${st.longestStreak}일'),
          _RecordRow(
              icon: 'calendar-outline',
              label: '최고의 날',
              value: st.bestDay == null ? '—' : '${_shortDate(st.bestDay!.$1)} · ${formatMs(st.bestDay!.$2)}'),
          _RecordRow(icon: 'time-outline', label: '가장 긴 세션', value: st.longestSession == 0 ? '—' : formatMs(st.longestSession)),
          _RecordRow(icon: 'sunny-outline', label: '주로 공부하는 시간', value: st.peakTime ?? '—', last: true),
        ]),
      ),
    ]);

    return Scaffold(
      backgroundColor: colors.bg,
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(rs(20), rs(8), rs(20), rs(40)),
          children: [
            Row(children: [
              Text('자세한 통계',
                  style: TextStyle(fontSize: rs(22), fontWeight: FontWeight.w800, color: colors.text)),
              const Spacer(),
              Tap(
                onTap: () => Navigator.of(context).pop(),
                child: Container(
                  width: rs(36),
                  height: rs(36),
                  decoration: BoxDecoration(color: colors.surface, shape: BoxShape.circle),
                  alignment: Alignment.center,
                  child: AppIcon('close', size: rs(18), color: colors.textMuted),
                ),
              ),
            ]),
            SizedBox(height: rs(16)),
            HistorySummaryCard(sessions: sessions, expanded: true),
            SizedBox(height: rs(16)),
            // Details slide up and fade in after the card lands.
            if (route?.animation != null)
              AnimatedBuilder(
                animation: route!.animation!,
                builder: (_, child) {
                  final t = const Interval(0.35, 1, curve: Curves.easeOutCubic).transform(route.animation!.value);
                  return Opacity(opacity: t, child: Transform.translate(offset: Offset(0, 24 * (1 - t)), child: child));
                },
                child: details,
              )
            else
              details,
          ],
        ),
      ),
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
    final week = [for (var i = 0; i < 7; i++) (labels[i], daily[addDays(monday, i)] ?? 0)];
    final weekMs = week.fold<int>(0, (a, d) => a + d.$2);
    final todayIndex = (now.weekday + 6) % 7;
    // Compare with the same days of last week (Mon..today), so mid-week isn't unfair.
    var lastWeekMs = 0;
    for (var i = 0; i <= todayIndex; i++) {
      lastWeekMs += daily[addDays(monday, i - 7)] ?? 0;
    }

    // This month.
    final monthStart = DateTime(now.year, now.month).millisecondsSinceEpoch;
    final monthMs = sessions.where((s) => s.startTime >= monthStart).fold<int>(0, (a, s) => a + s.durationMs);

    // Heatmap: 5 full weeks ending this Sunday.
    final heatStart = addDays(monday, -28);
    final heat = [for (var i = 0; i < 35; i++) daily[addDays(heatStart, i)] ?? 0];
    final heatMax = heat.fold<int>(0, (a, b) => a > b ? a : b);

    // Subjects.
    final bySubject = <String, int>{};
    for (final s in sessions) {
      final name = (s.subject?.trim().isNotEmpty ?? false) ? s.subject!.trim() : '기타';
      bySubject[name] = (bySubject[name] ?? 0) + s.durationMs;
    }
    final subjects = bySubject.entries.map((e) => (e.key, e.value)).toList()..sort((a, b) => b.$2.compareTo(a.$2));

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
    var check = daily.containsKey(today) ? today : prevDay(today); // today not studied yet doesn't break it
    while (daily.containsKey(check)) {
      current++;
      check = prevDay(check);
    }

    // Best day, longest session.
    (DateTime, int)? best;
    daily.forEach((k, v) {
      if (best == null || v > best!.$2) best = (DateTime.fromMillisecondsSinceEpoch(k), v);
    });
    final longestSession = sessions.fold<int>(0, (a, s) => s.durationMs > a ? s.durationMs : a);

    // Peak time of day, weighted by minutes.
    final buckets = <String, int>{'아침 (6–12시)': 0, '오후 (12–18시)': 0, '저녁 (18–24시)': 0, '새벽 (0–6시)': 0};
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
    final colors = context.colors;
    final max = days.fold<int>(0, (a, d) => d.$2 > a ? d.$2 : a);
    final h = rs(110);
    return SizedBox(
      height: h + rs(40),
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        for (var i = 0; i < days.length; i++)
          Expanded(
            child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
              if (days[i].$2 > 0)
                Text(_compact(days[i].$2),
                    style: TextStyle(
                        fontSize: rs(10),
                        color: i == todayIndex ? colors.primary : colors.textFaint,
                        fontWeight: FontWeight.w700)),
              SizedBox(height: rs(4)),
              Container(
                width: rs(22),
                height: max == 0 ? rs(4) : (h * days[i].$2 / max).clamp(rs(4), h),
                decoration: BoxDecoration(
                  color: i == todayIndex ? colors.primary : colors.primary.withValues(alpha: days[i].$2 == 0 ? 0.1 : 0.35),
                  borderRadius: BorderRadius.circular(rs(7)),
                ),
              ),
              SizedBox(height: rs(8)),
              Text(days[i].$1,
                  style: TextStyle(
                    fontSize: rs(12),
                    color: i == todayIndex ? colors.primary : colors.textFaint,
                    fontWeight: i == todayIndex ? FontWeight.w800 : FontWeight.w600,
                  )),
            ]),
          ),
      ]),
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
  return '${mins}m';
}

class _Heatmap extends StatelessWidget {
  final List<int> cells;
  final int max;
  const _Heatmap({required this.cells, required this.max});

  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    final colors = context.colors;
    const labels = ['월', '화', '수', '목', '금', '토', '일'];
    final today = startOfDay(DateTime.now().millisecondsSinceEpoch);
    final start = addDays(weekMonday(DateTime.now()).millisecondsSinceEpoch, -28);

    Color colorFor(int ms) {
      if (ms == 0 || max == 0) return colors.surfaceAlt;
      final level = (ms / max * 4).ceil().clamp(1, 4); // 1 (light) .. 4 (navy)
      return colors.heat[level];
    }

    return Column(children: [
      Row(children: [
        for (final l in labels)
          Expanded(
            child: Center(
              child: Text(l, style: TextStyle(fontSize: rs(11), color: colors.textFaint, fontWeight: FontWeight.w600)),
            ),
          ),
      ]),
      SizedBox(height: rs(8)),
      for (var w = 0; w < 5; w++)
        Padding(
          padding: EdgeInsets.only(bottom: rs(6)),
          child: Row(children: [
            for (var d = 0; d < 7; d++)
              Expanded(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: rs(3)),
                  child: AspectRatio(
                    aspectRatio: 1,
                    child: Builder(builder: (_) {
                      final i = w * 7 + d;
                      final isToday = addDays(start, i) == today;
                      final future = addDays(start, i) > today;
                      return Container(
                        decoration: BoxDecoration(
                          color: future ? Colors.transparent : colorFor(cells[i]),
                          borderRadius: BorderRadius.circular(rs(6)),
                          border: isToday ? Border.all(color: colors.primary, width: 2) : null,
                        ),
                      );
                    }),
                  ),
                ),
              ),
          ]),
        ),
    ]);
  }
}

class _SubjectBar extends StatelessWidget {
  final String name;
  final int ms;
  final double fraction;
  const _SubjectBar({required this.name, required this.ms, required this.fraction});

  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    final colors = context.colors;
    return Padding(
      padding: EdgeInsets.only(bottom: rs(12)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: Text(name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: rs(14), fontWeight: FontWeight.w700, color: colors.text)),
          ),
          Text(formatMs(ms), style: TextStyle(fontSize: rs(13), fontWeight: FontWeight.w700, color: colors.primary)),
          SizedBox(width: rs(6)),
          SizedBox(
            width: rs(36),
            child: Text('${(fraction * 100).round()}%',
                textAlign: TextAlign.right, style: TextStyle(fontSize: rs(12), color: colors.textFaint)),
          ),
        ]),
        SizedBox(height: rs(6)),
        ClipRRect(
          borderRadius: BorderRadius.circular(rs(4)),
          child: LinearProgressIndicator(
            value: fraction.clamp(0, 1),
            minHeight: rs(8),
            backgroundColor: colors.primarySoft,
            valueColor: AlwaysStoppedAnimation(colors.primary),
          ),
        ),
      ]),
    );
  }
}

class _MiniStat extends StatelessWidget {
  final String label;
  final String value;
  const _MiniStat({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    final colors = context.colors;
    return Container(
      padding: EdgeInsets.all(rs(16)),
      decoration: BoxDecoration(color: colors.surface, borderRadius: BorderRadius.circular(rs(18))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: TextStyle(fontSize: rs(12), color: colors.textFaint, fontWeight: FontWeight.w600)),
        SizedBox(height: rs(4)),
        Text(value, style: TextStyle(fontSize: rs(19), fontWeight: FontWeight.w800, color: colors.text)),
      ]),
    );
  }
}

class _RecordRow extends StatelessWidget {
  final String icon;
  final String label;
  final String value;
  final bool last;
  const _RecordRow({required this.icon, required this.label, required this.value, this.last = false});

  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    final colors = context.colors;
    return Container(
      padding: EdgeInsets.symmetric(vertical: rs(12)),
      decoration: BoxDecoration(border: last ? null : Border(bottom: BorderSide(color: colors.border))),
      child: Row(children: [
        Container(
          width: rs(32),
          height: rs(32),
          decoration: BoxDecoration(color: colors.primarySoft, borderRadius: BorderRadius.circular(rs(10))),
          alignment: Alignment.center,
          child: AppIcon(icon, size: rs(17), color: colors.primary),
        ),
        SizedBox(width: rs(12)),
        Expanded(child: Text(label, style: TextStyle(fontSize: rs(14), color: colors.textMuted, fontWeight: FontWeight.w600))),
        Text(value, style: TextStyle(fontSize: rs(14), fontWeight: FontWeight.w800, color: colors.text)),
      ]),
    );
  }
}
