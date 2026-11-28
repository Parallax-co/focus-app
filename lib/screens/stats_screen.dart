// app/stats.tsx — streak/week/total cards, leaderboard (global · friends ·
// streak), weekly bar chart with week navigation, quiz score trend (7/30 days)
// and an 18-week study heatmap.
import 'dart:math' as math;

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../router.dart';
import '../services/friends.dart';
import '../services/leaderboard.dart';
import '../services/stats.dart';
import '../services/storage.dart';
import '../theme/themes.dart';
import '../utils/format.dart';
import '../widgets/app_icon.dart';
import '../widgets/common.dart';
import '../widgets/motion.dart';

const _dayLabels = ['월', '화', '수', '목', '금', '토', '일'];
const _heatWeeks = 18;

enum _LbMode { global, friends, streak }

String _lbTime(int ms) {
  final t = ms ~/ 1000;
  return '${two(t ~/ 3600)}:${two((t % 3600) ~/ 60)}:${two(t % 60)}';
}

Color _heatColor(int ms, List<Color> heat) {
  if (ms == 0) return heat[0];
  final mins = ms / 60000;
  if (mins < 30) return heat[1];
  if (mins < 60) return heat[2];
  if (mins < 120) return heat[3];
  if (mins < 180) return heat[4];
  return heat[5];
}

class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key});
  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> with RouteFocusReload {
  List<Session> _sessions = [];
  List<QuizAttempt> _attempts = [];
  bool _loading = true;
  (String, int)? _selectedDay;
  int _weekOffset = 0;
  int _quizRange = 7;
  List<LeaderboardEntry> _leaderboard = [];
  Set<String> _friendUids = {};
  _LbMode _lbMode = _LbMode.global;

  @override
  String get focusPath => '/stats';

  @override
  void onRouteFocused() => _load();

  Future<void> _load() async {
    if (_sessions.isEmpty) setState(() => _loading = true);
    final results = await Future.wait([getSessions(), getQuizAttempts()]);
    if (!mounted) return;
    setState(() {
      _sessions = results[0] as List<Session>;
      _attempts = results[1] as List<QuizAttempt>;
      _loading = false;
    });
    // Best effort: push my stats, then pull leaderboard + friends.
    syncMyLeaderboardEntry()
        .then((_) => getLeaderboard())
        .then((lb) => mounted ? setState(() => _leaderboard = lb) : null)
        .catchError((e) => debugPrint('leaderboard failed: $e'));
    getMyFriends()
        .then(
          (f) => mounted
              ? setState(
                  () => _friendUids = f
                      .where((x) => x.status == 'accepted')
                      .map((x) => x.uid)
                      .toSet(),
                )
              : null,
        )
        .catchError((e) => debugPrint('friends fetch failed: $e'));
  }

  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    final colors = context.colors;
    final width = MediaQuery.sizeOf(context).width;

    if (_loading) {
      return Scaffold(
        backgroundColor: colors.pageBg,
        body: Center(
          child: Text(
            '불러오는 중…',
            style: TextStyle(color: colors.textFaint, fontSize: rs(14)),
          ),
        ),
      );
    }

    final daily = dailyTotals(_sessions);
    final todayTs = startOfDay(DateTime.now().millisecondsSinceEpoch);
    final thisMonday = weekMonday(DateTime.now());
    final displayMonday = DateTime(
      thisMonday.year,
      thisMonday.month,
      thisMonday.day + _weekOffset * 7,
    );
    final week = [
      for (var i = 0; i < 7; i++)
        () {
          final ts = DateTime(
            displayMonday.year,
            displayMonday.month,
            displayMonday.day + i,
          ).millisecondsSinceEpoch;
          return (_dayLabels[i], daily[ts] ?? 0, ts);
        }(),
    ];
    final maxMs = math.max(1, week.map((d) => d.$2).reduce(math.max));
    final weekTotal = week.fold<int>(0, (a, d) => a + d.$2);
    final totalMs = _sessions.fold<int>(0, (a, s) => a + s.durationMs);
    final streak = streakFrom(daily);

    final weekLabel = _weekOffset == 0
        ? '이번 주'
        : _weekOffset == -1
        ? '지난 주'
        : '${_weekOffset.abs()}주 전';

    // Leaderboard lists
    final myUid = context.read<User?>()?.uid;
    final globalWeekly = [..._leaderboard]
      ..sort((a, b) => b.weeklyMs.compareTo(a.weeklyMs));
    final globalStreak = [..._leaderboard]
      ..sort((a, b) => b.streak.compareTo(a.streak));
    final friendsWeekly = globalWeekly
        .where((e) => _friendUids.contains(e.uid) || e.uid == myUid)
        .toList();
    final active = switch (_lbMode) {
      _LbMode.friends => friendsWeekly,
      _LbMode.streak => globalStreak,
      _LbMode.global => globalWeekly,
    };
    final myIdx = active.indexWhere((e) => e.uid == myUid);
    final myRank = myIdx == -1 ? null : myIdx + 1;
    String lbValue(LeaderboardEntry e) =>
        _lbMode == _LbMode.streak ? '${e.streak}일' : _lbTime(e.weeklyMs);
    String lbModeLabel(_LbMode m) => switch (m) {
      _LbMode.friends => '친구',
      _LbMode.streak => '연속 기록',
      _LbMode.global => '전체 · 이번 주',
    };

    // Quiz series
    final quizPoints = <(int, int?)>[];
    final sums = <int, (int, int)>{};
    for (final a in _attempts) {
      final k = startOfDay(a.takenAt);
      final cur = sums[k] ?? (0, 0);
      sums[k] = (cur.$1 + a.percentage, cur.$2 + 1);
    }
    for (var i = _quizRange - 1; i >= 0; i--) {
      final ts = addDays(todayTs, -i);
      final s = sums[ts];
      quizPoints.add((ts, s == null ? null : (s.$1 / s.$2).round()));
    }
    final avgPct = _attempts.isEmpty
        ? 0
        : (_attempts.fold<int>(0, (a, x) => a + x.percentage) /
                  _attempts.length)
              .round();
    final bestPct = _attempts.isEmpty
        ? 0
        : _attempts.map((a) => a.percentage).reduce(math.max);

    // Heatmap
    final heatPad = rs(20) * 2;
    final heatGap = rs(3);
    final cell =
        ((width - rs(24) * 2 - heatPad - heatGap * (_heatWeeks - 1)) /
                _heatWeeks)
            .floorToDouble();
    final heat = [
      for (var w = _heatWeeks - 1; w >= 0; w--)
        [
          for (var i = 0; i < 7; i++)
            () {
              final ts = DateTime(
                thisMonday.year,
                thisMonday.month,
                thisMonday.day - w * 7 + i,
              ).millisecondsSinceEpoch;
              return (ts, daily[ts] ?? 0);
            }(),
        ],
    ];
    final monthLabels = <(String, int)>[];
    var lastMonth = -1;
    for (var wi = 0; wi < heat.length; wi++) {
      final m = DateTime.fromMillisecondsSinceEpoch(heat[wi][0].$1).month;
      if (m != lastMonth) {
        monthLabels.add(('$m월', wi));
        lastMonth = m;
      }
    }

    Widget sectionCard({required Widget child, VoidCallback? onTap}) {
      final card = Container(
        margin: EdgeInsets.fromLTRB(rs(24), 0, rs(24), rs(16)),
        padding: EdgeInsets.all(rs(20)),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(rs(20)),
        ),
        child: child,
      );
      return onTap == null
          ? card
          : Tap(activeOpacity: 0.85, onTap: onTap, child: card);
    }

    TextStyle title() => TextStyle(
      fontSize: rs(14),
      fontWeight: FontWeight.w700,
      color: colors.text,
    );
    TextStyle sub() => TextStyle(fontSize: rs(12), color: colors.textFaint);

    Widget summaryCard(String value, Widget label, {bool green = false}) =>
        Expanded(
          child: Container(
            padding: EdgeInsets.symmetric(vertical: rs(14), horizontal: rs(12)),
            decoration: BoxDecoration(
              color: green ? colors.primary : colors.surface,
              borderRadius: BorderRadius.circular(rs(16)),
            ),
            child: Column(
              children: [
                Text(
                  value,
                  style: TextStyle(
                    fontSize: rs(18),
                    fontWeight: FontWeight.w800,
                    color: green ? colors.onPrimary : colors.text,
                  ),
                ),
                SizedBox(height: rs(4)),
                label,
              ],
            ),
          ),
        );
    TextStyle summaryLabel({bool green = false}) => TextStyle(
      fontSize: rs(10),
      color: green ? onPrimaryAlpha(0.75) : colors.textFaint,
      fontWeight: FontWeight.w600,
      letterSpacing: 0.4,
    );

    Widget navBtn(
      String icon, {
      required bool disabled,
      required VoidCallback onTap,
    }) => Opacity(
      opacity: disabled ? 0.35 : 1,
      child: Tap(
        onTap: disabled ? null : onTap,
        child: Container(
          width: rs(28),
          height: rs(28),
          decoration: BoxDecoration(color: colors.bg, shape: BoxShape.circle),
          alignment: Alignment.center,
          child: AppIcon(icon, size: rs(14), color: colors.textMuted),
        ),
      ),
    );

    final barArea = rs(140);

    return Scaffold(
      backgroundColor: colors.pageBg,
      body: SafeArea(
        bottom: false,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 400),
          builder: (_, v, child) => Opacity(opacity: v, child: child),
          child: ListView(
            padding: EdgeInsets.only(bottom: rs(48)),
            children: staggered([
              Padding(
                padding: EdgeInsets.fromLTRB(rs(24), rs(20), rs(24), rs(16)),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '통계',
                            style: TextStyle(
                              fontSize: rs(22),
                              fontWeight: FontWeight.w800,
                              color: colors.text,
                              letterSpacing: -0.5,
                            ),
                          ),
                          SizedBox(height: rs(2)),
                          Text(
                            '공부 기록을 한눈에',
                            style: TextStyle(
                              fontSize: rs(13),
                              color: colors.textFaint,
                            ),
                          ),
                        ],
                      ),
                    ),
                    AppIcon('stats-chart', size: rs(22), color: colors.primary),
                  ],
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(rs(24), 0, rs(24), rs(24)),
                child: Row(
                  children: [
                    summaryCard(
                      '$streak일',
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          AppIcon(
                            'fire',
                            size: rs(10),
                            color: onPrimaryAlpha(0.75),
                          ),
                          SizedBox(width: rs(4)),
                          Text('연속', style: summaryLabel(green: true)),
                        ],
                      ),
                      green: true,
                    ),
                    SizedBox(width: rs(10)),
                    summaryCard(
                      formatMs(weekTotal),
                      Text('이번 주', style: summaryLabel()),
                    ),
                    SizedBox(width: rs(10)),
                    summaryCard(
                      formatMs(totalMs),
                      Text('누적 시간', style: summaryLabel()),
                    ),
                  ],
                ),
              ),

              // ── Leaderboard (collapsed) ──
              sectionCard(
                onTap: () => _openLeaderboard(
                  context,
                  myUid,
                  globalWeekly,
                  friendsWeekly,
                  globalStreak,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        AppIcon('trophy', size: rs(16), color: colors.primary),
                        SizedBox(width: rs(8)),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('리더보드', style: title()),
                              Text(lbModeLabel(_lbMode), style: sub()),
                            ],
                          ),
                        ),
                        AppIcon(
                          'chevron-forward',
                          size: rs(16),
                          color: colors.border,
                        ),
                      ],
                    ),
                    SizedBox(height: rs(16)),
                    if (active.isEmpty)
                      Text(
                        _lbMode == _LbMode.friends
                            ? '친구를 추가하면 순위가 표시돼요'
                            : '아직 데이터가 없어요',
                        style: TextStyle(
                          fontSize: rs(12),
                          color: colors.textFaint,
                        ),
                      )
                    else ...[
                      for (var i = 0; i < math.min(3, active.length); i++)
                        _LbRow(
                          rank: i + 1,
                          entry: active[i],
                          value: lbValue(active[i]),
                          isMe: active[i].uid == myUid,
                        ),
                      if (myRank != null && myRank > 3)
                        _LbRow(
                          rank: myRank,
                          entry: active[myRank - 1],
                          value: lbValue(active[myRank - 1]),
                          isMe: true,
                          nameOverride: '나',
                        ),
                    ],
                  ],
                ),
              ),

              // ── Weekly bars ──
              sectionCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('주간 공부 시간', style: title()),
                              Text('${formatMs(weekTotal)} 합계', style: sub()),
                            ],
                          ),
                        ),
                        navBtn(
                          'chevron-back',
                          disabled: false,
                          onTap: () => setState(() {
                            _weekOffset--;
                            _selectedDay = null;
                          }),
                        ),
                        SizedBox(width: rs(8)),
                        SizedBox(
                          width: rs(48),
                          child: Text(
                            weekLabel,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: rs(12),
                              color: colors.textMuted,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        SizedBox(width: rs(8)),
                        navBtn(
                          'chevron-forward',
                          disabled: _weekOffset == 0,
                          onTap: () => setState(() {
                            _weekOffset++;
                            _selectedDay = null;
                          }),
                        ),
                      ],
                    ),
                    SizedBox(height: rs(16)),
                    SizedBox(
                      height: barArea,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          for (var i = 0; i < 7; i++) ...[
                            if (i > 0) SizedBox(width: rs(6)),
                            Expanded(
                              child: Tap(
                                activeOpacity: 0.75,
                                onTap: () => setState(
                                  () => _selectedDay = week[i].$2 > 0
                                      ? (week[i].$1, week[i].$2)
                                      : null,
                                ),
                                child: Column(
                                  children: [
                                    Expanded(
                                      child: Align(
                                        alignment: Alignment.bottomCenter,
                                        child: _AnimatedBar(
                                          key: ValueKey('$_weekOffset-$i'),
                                          height: week[i].$2 == 0
                                              ? 0
                                              : math.max(
                                                  week[i].$2 /
                                                      maxMs *
                                                      (barArea - rs(20)),
                                                  4,
                                                ),
                                          isToday: week[i].$3 == todayTs,
                                          delay: i * 40,
                                        ),
                                      ),
                                    ),
                                    SizedBox(height: rs(6)),
                                    Text(
                                      week[i].$1,
                                      style: TextStyle(
                                        fontSize: rs(11),
                                        color: week[i].$3 == todayTs
                                            ? colors.primary
                                            : colors.textFaint,
                                        fontWeight: week[i].$3 == todayTs
                                            ? FontWeight.w800
                                            : FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (_selectedDay != null)
                      Container(
                        margin: EdgeInsets.only(top: rs(14)),
                        padding: EdgeInsets.only(top: rs(14)),
                        decoration: BoxDecoration(
                          border: Border(
                            top: BorderSide(color: colors.borderSoft),
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: rs(8),
                              height: rs(8),
                              decoration: BoxDecoration(
                                color: colors.primary,
                                shape: BoxShape.circle,
                              ),
                            ),
                            SizedBox(width: rs(8)),
                            Expanded(
                              child: Text(
                                '${_selectedDay!.$1} — ${formatMs(_selectedDay!.$2)} 공부',
                                style: TextStyle(
                                  fontSize: rs(13),
                                  color: colors.textMuted,
                                ),
                              ),
                            ),
                            Tap(
                              onTap: () => setState(() => _selectedDay = null),
                              child: AppIcon(
                                'close-circle',
                                size: rs(16),
                                color: colors.border,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),

              // ── Quiz trend ──
              sectionCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('퀴즈 점수 추이', style: title()),
                              Text('일별 평균 정답률', style: sub()),
                            ],
                          ),
                        ),
                        Container(
                          padding: EdgeInsets.all(rs(2)),
                          decoration: BoxDecoration(
                            color: colors.bg,
                            borderRadius: BorderRadius.circular(rs(10)),
                          ),
                          child: Row(
                            children: [
                              for (final r in [7, 30])
                                Tap(
                                  activeOpacity: 0.8,
                                  onTap: () => setState(() => _quizRange = r),
                                  child: Container(
                                    padding: EdgeInsets.symmetric(
                                      vertical: rs(5),
                                      horizontal: rs(10),
                                    ),
                                    decoration: BoxDecoration(
                                      color: _quizRange == r
                                          ? colors.surface
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(
                                        rs(8),
                                      ),
                                    ),
                                    child: Text(
                                      '$r일',
                                      style: TextStyle(
                                        fontSize: rs(11),
                                        fontWeight: FontWeight.w700,
                                        color: _quizRange == r
                                            ? colors.text
                                            : colors.textFaint,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: rs(16)),
                    Row(
                      children: [
                        for (final (v, l) in [
                          ('${_attempts.length}회', '총 횟수'),
                          ('$avgPct%', '평균'),
                          ('$bestPct%', '최고'),
                        ]) ...[
                          if (l != '총 횟수') SizedBox(width: rs(10)),
                          Expanded(
                            child: Container(
                              padding: EdgeInsets.symmetric(vertical: rs(10)),
                              decoration: BoxDecoration(
                                color: colors.bg,
                                borderRadius: BorderRadius.circular(rs(12)),
                              ),
                              child: Column(
                                children: [
                                  Text(
                                    v,
                                    style: TextStyle(
                                      fontSize: rs(16),
                                      fontWeight: FontWeight.w800,
                                      color: colors.text,
                                    ),
                                  ),
                                  SizedBox(height: rs(2)),
                                  Text(
                                    l,
                                    style: TextStyle(
                                      fontSize: rs(10),
                                      color: colors.textFaint,
                                      fontWeight: FontWeight.w600,
                                      letterSpacing: 0.4,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    SizedBox(height: rs(16)),
                    if (_attempts.isEmpty)
                      Padding(
                        padding: EdgeInsets.symmetric(vertical: rs(24)),
                        child: Column(
                          children: [
                            AppIcon(
                              'help-circle-outline',
                              size: rs(28),
                              color: colors.border,
                            ),
                            SizedBox(height: rs(6)),
                            Text(
                              '아직 퀴즈 기록이 없어요',
                              style: TextStyle(
                                fontSize: rs(13),
                                color: colors.textMuted,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            SizedBox(height: rs(6)),
                            Text(
                              '기록에서 세션을 열어 객관식 퀴즈를 풀어보세요',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: rs(11),
                                color: colors.textFaint,
                              ),
                            ),
                          ],
                        ),
                      )
                    else ...[
                      SizedBox(
                        height: rs(160),
                        child: CustomPaint(
                          size: Size.infinite,
                          painter: _QuizChartPainter(
                            points: quizPoints.map((p) => p.$2).toList(),
                            colors: colors,
                            labelSize: rs(9),
                          ),
                        ),
                      ),
                      SizedBox(height: rs(4)),
                      Text(
                        '지난 $_quizRange일',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: rs(10),
                          color: colors.textFaint,
                        ),
                      ),
                    ],
                  ],
                ),
              ),

              // ── Heatmap ──
              sectionCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('공부 캘린더', style: title()),
                    Text('진할수록 오래 공부한 날', style: sub()),
                    SizedBox(height: rs(8)),
                    SizedBox(
                      height: rs(14) + rs(6),
                      child: Stack(
                        children: [
                          for (final m in monthLabels)
                            Positioned(
                              left: m.$2 * (cell + heatGap),
                              child: Text(
                                m.$1,
                                style: TextStyle(
                                  fontSize: rs(9),
                                  color: colors.textFaint,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (var wi = 0; wi < heat.length; wi++) ...[
                          if (wi > 0) SizedBox(width: heatGap),
                          Column(
                            children: [
                              for (var di = 0; di < 7; di++) ...[
                                if (di > 0) SizedBox(height: heatGap),
                                Opacity(
                                  opacity: heat[wi][di].$1 > todayTs ? 0 : 1,
                                  child: Container(
                                    width: cell,
                                    height: cell,
                                    decoration: BoxDecoration(
                                      color: _heatColor(
                                        heat[wi][di].$2,
                                        colors.heat,
                                      ),
                                      borderRadius: BorderRadius.circular(
                                        rs(3),
                                      ),
                                      border: Border.all(
                                        color: colors.borderSoft,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ],
                    ),
                    SizedBox(height: rs(10)),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Text(
                          '적음',
                          style: TextStyle(
                            fontSize: rs(10),
                            color: colors.textFaint,
                          ),
                        ),
                        for (final c in colors.heat) ...[
                          SizedBox(width: rs(4)),
                          Container(
                            width: cell,
                            height: cell,
                            decoration: BoxDecoration(
                              color: c,
                              borderRadius: BorderRadius.circular(rs(2)),
                            ),
                          ),
                        ],
                        SizedBox(width: rs(4)),
                        Text(
                          '많음',
                          style: TextStyle(
                            fontSize: rs(10),
                            color: colors.textFaint,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  void _openLeaderboard(
    BuildContext context,
    String? myUid,
    List<LeaderboardEntry> global,
    List<LeaderboardEntry> friends,
    List<LeaderboardEntry> streak,
  ) {
    showAppSheet(
      context,
      maxHeightFactor: 0.82,
      padding: const EdgeInsets.fromLTRB(22, 14, 22, 36),
      handleWidth: 38,
      handleGap: 18,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          final rs = Rs.of(ctx);
          final colors = ctx.colors;
          final list = switch (_lbMode) {
            _LbMode.friends => friends,
            _LbMode.streak => streak,
            _LbMode.global => global,
          };
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '리더보드',
                      style: TextStyle(
                        fontSize: rs(18),
                        fontWeight: FontWeight.w800,
                        color: colors.text,
                      ),
                    ),
                  ),
                  Tap(
                    onTap: () => Navigator.of(ctx).pop(),
                    child: AppIcon(
                      'close',
                      size: rs(20),
                      color: colors.textFaint,
                    ),
                  ),
                ],
              ),
              SizedBox(height: rs(16)),
              Container(
                padding: EdgeInsets.all(rs(4)),
                decoration: BoxDecoration(
                  color: colors.surface,
                  borderRadius: BorderRadius.circular(rs(14)),
                ),
                child: Row(
                  children: [
                    for (final (m, l) in [
                      (_LbMode.global, '전체 · 이번 주'),
                      (_LbMode.friends, '친구'),
                      (_LbMode.streak, '연속 기록'),
                    ])
                      Expanded(
                        child: Tap(
                          activeOpacity: 0.85,
                          onTap: () {
                            setState(() => _lbMode = m);
                            setSheet(() {});
                          },
                          child: Container(
                            padding: EdgeInsets.symmetric(vertical: rs(9)),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: _lbMode == m
                                  ? colors.bg
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(rs(11)),
                            ),
                            child: Text(
                              l,
                              style: TextStyle(
                                fontSize: rs(12),
                                fontWeight: FontWeight.w700,
                                color: _lbMode == m
                                    ? colors.text
                                    : colors.textFaint,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              SizedBox(height: rs(16)),
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: rs(420)),
                child: list.isEmpty
                    ? Padding(
                        padding: EdgeInsets.symmetric(vertical: rs(24)),
                        child: Text(
                          _lbMode == _LbMode.friends
                              ? '친구를 추가하면 순위가 표시돼요'
                              : '아직 데이터가 없어요',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: rs(13),
                            color: colors.textFaint,
                          ),
                        ),
                      )
                    : ListView.builder(
                        shrinkWrap: true,
                        itemCount: list.length,
                        itemBuilder: (_, i) {
                          final e = list[i];
                          return _LbRow(
                            rank: i + 1,
                            entry: e,
                            value: _lbMode == _LbMode.streak
                                ? '${e.streak}일'
                                : _lbTime(e.weeklyMs),
                            isMe: e.uid == myUid,
                            full: true,
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _LbRow extends StatelessWidget {
  final int rank;
  final LeaderboardEntry entry;
  final String value;
  final bool isMe;
  final bool full;
  final String? nameOverride;
  const _LbRow({
    required this.rank,
    required this.entry,
    required this.value,
    required this.isMe,
    this.full = false,
    this.nameOverride,
  });

  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    final colors = context.colors;
    final highlightRank = full && rank <= 3;
    return Container(
      padding: full
          ? EdgeInsets.symmetric(vertical: rs(10), horizontal: rs(10))
          : EdgeInsets.symmetric(vertical: rs(8)),
      decoration: full && isMe
          ? BoxDecoration(
              color: colors.primarySoft,
              borderRadius: BorderRadius.circular(rs(14)),
            )
          : null,
      child: Row(
        children: [
          SizedBox(
            width: rs(18),
            child: Text(
              '$rank',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: rs(12),
                fontWeight: FontWeight.w800,
                color: highlightRank ? colors.primary : colors.textFaint,
              ),
            ),
          ),
          SizedBox(width: rs(full ? 12 : 10)),
          Container(
            width: rs(28),
            height: rs(28),
            decoration: BoxDecoration(
              color: colors.primarySoft,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Text(
              initialsOf(entry.displayName),
              style: TextStyle(
                fontSize: rs(11),
                fontWeight: FontWeight.w800,
                color: colors.primary,
              ),
            ),
          ),
          SizedBox(width: rs(full ? 12 : 10)),
          Expanded(
            child: Text(
              nameOverride ?? '${entry.displayName}${isMe ? ' (나)' : ''}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: rs(13),
                fontWeight: FontWeight.w600,
                color: isMe && !full ? colors.primary : colors.text,
              ),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: rs(13),
              fontWeight: FontWeight.w800,
              color: colors.text,
            ),
          ),
        ],
      ),
    );
  }
}

class _AnimatedBar extends StatelessWidget {
  final double height;
  final bool isToday;
  final int delay;
  const _AnimatedBar({
    super.key,
    required this.height,
    required this.isToday,
    required this.delay,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return FutureBuilder(
      future: Future.delayed(Duration(milliseconds: delay)),
      builder: (_, snap) => TweenAnimationBuilder<double>(
        tween: Tween(
          begin: 0,
          end: snap.connectionState == ConnectionState.done ? height : 0,
        ),
        duration: const Duration(milliseconds: 600),
        curve: Curves.easeOutBack,
        builder: (_, h, __) => Container(
          height: h < 0 ? 0 : h,
          width: double.infinity,
          decoration: BoxDecoration(
            color: isToday ? colors.primary : colors.heat[2],
            borderRadius: BorderRadius.circular(6),
            boxShadow: isToday
                ? primaryShadow(colors.primary, opacity: 0.35, blur: 6, dy: 2)
                : null,
          ),
        ),
      ),
    );
  }
}

class _QuizChartPainter extends CustomPainter {
  final List<int?> points;
  final ThemePalette colors;
  final double labelSize;
  _QuizChartPainter({
    required this.points,
    required this.colors,
    required this.labelSize,
  });

  static const padTop = 12.0, padBottom = 24.0, padLeft = 28.0, padRight = 8.0;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width - padLeft - padRight;
    final h = size.height - padTop - padBottom;
    double x(int i) =>
        padLeft + (points.length > 1 ? i / (points.length - 1) * w : w / 2);
    double y(num pct) => padTop + (1 - pct / 100) * h;

    final grid = Paint()
      ..color = colors.borderSoft
      ..strokeWidth = 1;
    for (final pct in [0, 50, 100]) {
      canvas.drawLine(
        Offset(padLeft, y(pct)),
        Offset(size.width - padRight, y(pct)),
        grid,
      );
      final tp = TextPainter(
        text: TextSpan(
          text: '$pct%',
          style: TextStyle(
            fontSize: labelSize,
            color: colors.textFaint,
            fontWeight: FontWeight.w600,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(0, y(pct) - tp.height / 2));
    }

    final pts = <Offset>[
      for (var i = 0; i < points.length; i++)
        if (points[i] != null) Offset(x(i), y(points[i]!)),
    ];
    if (pts.length > 1) {
      final path = Path()..moveTo(pts.first.dx, pts.first.dy);
      for (final p in pts.skip(1)) {
        path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = colors.primary
          ..strokeWidth = 2.5
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round,
      );
    }
    for (final p in pts) {
      canvas.drawCircle(p, 4, Paint()..color = colors.bg);
      canvas.drawCircle(
        p,
        4,
        Paint()
          ..color = colors.primary
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }
  }

  @override
  bool shouldRepaint(_QuizChartPainter old) =>
      old.points != points || old.colors != colors;
}
