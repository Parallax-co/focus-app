// app/index.tsx — greeting, today's progress ring, start button, week/streak
// cards and the last 3 study days.
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../router.dart';
import '../services/active_session.dart';
import '../services/stats.dart';
import '../services/storage.dart';
import '../utils/format.dart';
import '../widgets/app_icon.dart';
import '../widgets/common.dart';
import '../widgets/duration_picker.dart';
import '../widgets/login_required.dart';
import '../widgets/motion.dart';
import 'focus_screen.dart';

const dailyGoalMs = 3 * 60 * 60 * 1000; // 3 hours

String _greeting() {
  final h = DateTime.now().hour;
  if (h < 12) return '좋은 아침이에요';
  if (h < 18) return '좋은 오후예요';
  return '좋은 저녁이에요';
}

class _StudyStats {
  final int todayMs;
  final int weekMs;
  final int streakDays;
  final List<(String, int)> recent;
  const _StudyStats(this.todayMs, this.weekMs, this.streakDays, this.recent);
  static const empty = _StudyStats(0, 0, 0, []);
}

/// hooks/useStudyStats.ts
Future<_StudyStats> _computeStats() async {
  final sessions = await getSessions();
  final now = DateTime.now();
  final todayStart = startOfDay(now.millisecondsSinceEpoch);
  final weekStart = weekMonday(now).millisecondsSinceEpoch;

  var todayMs = 0, weekMs = 0;
  final daily = <int, int>{};
  for (final s in sessions) {
    final day = startOfDay(s.startTime);
    if (day == todayStart) todayMs += s.durationMs;
    if (s.startTime >= weekStart) weekMs += s.durationMs;
    daily[day] = (daily[day] ?? 0) + s.durationMs;
  }

  // Streak: consecutive days ending today that hit the daily goal.
  var streak = 0;
  var check = todayStart;
  while ((daily[check] ?? 0) >= dailyGoalMs) {
    streak++;
    check = prevDay(check);
  }

  String label(int day) {
    final diff = ((todayStart - day) / dayMs).round();
    if (diff == 0) return '오늘';
    if (diff == 1) return '어제';
    return weekdayKo(DateTime.fromMillisecondsSinceEpoch(day));
  }

  final days = daily.keys.toList()..sort((a, b) => b.compareTo(a));
  final recent = days.take(3).map((d) => (label(d), daily[d]!)).toList();
  return _StudyStats(todayMs, weekMs, streak, recent);
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with RouteFocusReload {
  _StudyStats _stats = _StudyStats.empty;
  bool _loading = true;
  String? _lastUid;

  @override
  String get focusPath => '/';

  @override
  void onRouteFocused() => _load();

  Future<void> _load() async {
    setState(() => _loading = true);
    final s = await _computeStats();
    if (!mounted) return;
    setState(() {
      _stats = s;
      _loading = false;
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Re-fetch when auth state changes (login / logout / account switch).
    final uid = context.watch<User?>()?.uid;
    if (uid != _lastUid) {
      _lastUid = uid;
      WidgetsBinding.instance.addPostFrameCallback((_) => _load());
    }
  }

  Future<void> _onStart() async {
    final loggedIn = context.read<User?>() != null;
    if (!loggedIn) {
      if (await showLoginRequired(context) && mounted) context.go('/profile');
      return;
    }
    final result = await showAppSheet<(FocusMode, int)>(
      context,
      barrier: const Color.fromRGBO(0, 0, 0, 0.4),
      builder: (_) => const _StartSessionSheet(),
    );
    if (result == null || !mounted) return;
    context.push(
      '/focus',
      extra: FocusArgs(
        sessionId: DateTime.now().millisecondsSinceEpoch.toString(),
        mode: result.$1,
        targetMs: result.$1 == FocusMode.timer ? result.$2 : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    final colors = context.colors;
    final st = _stats;
    final progress = (st.todayMs / dailyGoalMs).clamp(0.0, 1.0);
    final pct = (progress * 100).round();
    final circleSize = rs(120).clamp(32.0, 160.0);
    final radius = (circleSize / 2 - 8).clamp(1.0, double.infinity);
    final stroke = rs(8);

    TextStyle smallTitle() => TextStyle(
      color: colors.textFaint,
      fontSize: rs(11),
      fontWeight: FontWeight.w600,
      letterSpacing: 0.5,
    );
    TextStyle smallValue() => TextStyle(
      fontSize: rs(18).clamp(0, 24),
      fontWeight: FontWeight.bold,
      color: colors.text,
    );
    BoxDecoration card(double r) => BoxDecoration(
      color: colors.surface,
      borderRadius: BorderRadius.circular(rs(r)),
    );

    return Scaffold(
      backgroundColor: colors.bg,
      body: SafeArea(
        bottom: false,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(rs(24), 0, rs(24), rs(48)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: staggered([
              SizedBox(height: rs(16)),
              Text(
                _greeting(),
                style: TextStyle(
                  color: colors.textFaint,
                  fontSize: rs(13),
                  fontWeight: FontWeight.w500,
                ),
              ),
              SizedBox(height: rs(4)),
              Text(
                '집중할 준비 됐나요?',
                style: TextStyle(
                  fontSize: rs(28).clamp(0, 36),
                  fontWeight: FontWeight.bold,
                  color: colors.text,
                ),
              ),
              SizedBox(height: rs(24)),

              // Today ring
              Container(
                padding: EdgeInsets.all(rs(20)),
                margin: EdgeInsets.only(bottom: rs(16)),
                decoration: card(20),
                child: Column(
                  children: [
                    SizedBox(
                      width: circleSize,
                      height: circleSize,
                      child: GrowIn(
                        value: _loading ? 0 : progress,
                        builder: (context, ringProgress) => CustomPaint(
                          painter: RingPainter(
                            progress: ringProgress,
                            track: colors.border,
                            color: colors.primary,
                            strokeWidth: stroke,
                            radius: radius,
                          ),
                          child: Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (_loading)
                                  Text(
                                    '...',
                                    style: TextStyle(
                                      fontSize: rs(20).clamp(0, 28),
                                      fontWeight: FontWeight.bold,
                                      color: colors.text,
                                    ),
                                  )
                                else
                                  CountUp(
                                    value: st.todayMs,
                                    format: (v) => formatMs(v.round()),
                                    style: TextStyle(
                                      fontSize: rs(20).clamp(0, 28),
                                      fontWeight: FontWeight.bold,
                                      color: colors.text,
                                    ),
                                  ),
                                Text(
                                  '오늘',
                                  style: TextStyle(
                                    color: colors.textFaint,
                                    fontSize: rs(12),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    SizedBox(height: rs(4) + rs(8)),
                    Text(
                      _loading
                          ? '학습 기록을 불러오는 중...'
                          : st.todayMs == 0
                          ? '아직 세션이 없어요 — 시작해볼까요!'
                          : '오늘 목표의 $pct%를 달성했어요',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: colors.textMuted,
                        fontSize: rs(13),
                      ),
                    ),
                  ],
                ),
              ),

              // Start button
              Tap(
                onTap: _onStart,
                child: Container(
                  padding: EdgeInsets.all(rs(18)),
                  margin: EdgeInsets.only(bottom: rs(16)),
                  decoration: BoxDecoration(
                    color: colors.primary,
                    borderRadius: BorderRadius.circular(rs(20)),
                    boxShadow: primaryShadow(colors.primary),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      AppIcon('play', size: rs(16), color: colors.onPrimary),
                      SizedBox(width: rs(8)),
                      Text(
                        '집중 시작',
                        style: TextStyle(
                          color: colors.onPrimary,
                          fontWeight: FontWeight.bold,
                          fontSize: rs(16).clamp(0, 20),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Week + streak
              Padding(
                padding: EdgeInsets.only(bottom: rs(16)),
                child: Row(
                  children: [
                    Expanded(
                      child: Container(
                        padding: EdgeInsets.all(rs(18)),
                        decoration: card(18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('이번 주', style: smallTitle()),
                            SizedBox(height: rs(6)),
                            _loading || st.weekMs == 0
                                ? Text(
                                    _loading ? '...' : '—',
                                    style: smallValue(),
                                  )
                                : CountUp(
                                    value: st.weekMs,
                                    format: (v) => formatMs(v.round()),
                                    style: smallValue(),
                                  ),
                          ],
                        ),
                      ),
                    ),
                    SizedBox(width: rs(12)),
                    Expanded(
                      child: Container(
                        padding: EdgeInsets.all(rs(18)),
                        decoration: card(18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('연속 일수', style: smallTitle()),
                            SizedBox(height: rs(6)),
                            if (_loading)
                              Text('...', style: smallValue())
                            else if (st.streakDays > 0)
                              Row(
                                children: [
                                  AppIcon(
                                    'flame',
                                    size: rs(16),
                                    color: colors.warning,
                                  ),
                                  SizedBox(width: rs(4)),
                                  Text(
                                    '${st.streakDays}일',
                                    style: smallValue(),
                                  ),
                                ],
                              )
                            else
                              Text('—', style: smallValue()),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // Recent sessions
              Container(
                padding: EdgeInsets.all(rs(20)),
                decoration: card(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: EdgeInsets.only(bottom: rs(8)),
                      child: Text('최근 세션', style: smallTitle()),
                    ),
                    if (_loading || st.recent.isEmpty)
                      Padding(
                        padding: EdgeInsets.only(top: rs(8)),
                        child: Text(
                          _loading ? '최근 세션 불러오는 중...' : '세션을 완료하면 여기에 표시돼요',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: colors.textFaint,
                            fontSize: rs(13),
                          ),
                        ),
                      )
                    else
                      for (var i = 0; i < st.recent.length; i++)
                        Container(
                          padding: EdgeInsets.symmetric(vertical: rs(8)),
                          decoration: BoxDecoration(
                            border: i == st.recent.length - 1
                                ? null
                                : Border(
                                    bottom: BorderSide(color: colors.border),
                                  ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                st.recent[i].$1,
                                style: TextStyle(
                                  color: colors.textMuted,
                                  fontSize: rs(13),
                                ),
                              ),
                              Text(
                                formatMs(st.recent[i].$2),
                                style: TextStyle(
                                  color: colors.primary,
                                  fontWeight: FontWeight.w600,
                                  fontSize: rs(13),
                                ),
                              ),
                            ],
                          ),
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
}

// ─── Start-session sheet (stopwatch / timer) ───────────────────────────────

class _StartSessionSheet extends StatefulWidget {
  const _StartSessionSheet();
  @override
  State<_StartSessionSheet> createState() => _StartSessionSheetState();
}

class _StartSessionSheetState extends State<_StartSessionSheet> {
  FocusMode _mode = FocusMode.stopwatch;
  int _h = 0, _m = 0, _s = 0;
  static const _minTimerMs = 60 * 1000;

  int get _totalMs => (_h * 3600 + _m * 60 + _s) * 1000;

  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    final colors = context.colors;
    final canStart = _mode == FocusMode.stopwatch || _totalMs > _minTimerMs;

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '집중 세션 시작',
            style: TextStyle(
              fontSize: rs(20),
              fontWeight: FontWeight.w800,
              color: colors.text,
            ),
          ),
          SizedBox(height: rs(4)),
          Text(
            '스톱워치 또는 타이머 중에서 선택하세요',
            style: TextStyle(fontSize: rs(13), color: colors.textFaint),
          ),
          SizedBox(height: rs(20)),
          Container(
            padding: EdgeInsets.all(rs(4)),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(rs(14)),
            ),
            child: Row(
              children: [
                _ModeButton(
                  label: '스톱워치',
                  selected: _mode == FocusMode.stopwatch,
                  onTap: () => setState(() => _mode = FocusMode.stopwatch),
                ),
                _ModeButton(
                  label: '타이머',
                  selected: _mode == FocusMode.timer,
                  onTap: () => setState(() => _mode = FocusMode.timer),
                ),
              ],
            ),
          ),
          SizedBox(height: rs(20)),
          if (_mode == FocusMode.timer) ...[
            Text(
              '시간 설정',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: rs(11),
                color: colors.textFaint,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.5,
              ),
            ),
            SizedBox(height: rs(8)),
            TimeWheelPicker(
              hours: _h,
              minutes: _m,
              seconds: _s,
              rs: rs,
              onChanged: (h, m, s) => setState(() {
                _h = h;
                _m = m;
                _s = s;
              }),
            ),
            if (_totalMs > 0 && _totalMs < _minTimerMs)
              Padding(
                padding: EdgeInsets.only(top: rs(8)),
                child: Text(
                  '최소 1분 이상 설정해주세요',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: rs(12), color: colors.danger),
                ),
              ),
          ],
          SizedBox(height: rs(20)),
          Opacity(
            opacity: canStart ? 1 : 0.4,
            child: Tap(
              activeOpacity: 0.85,
              onTap: canStart
                  ? () => Navigator.of(context).pop((_mode, _totalMs))
                  : null,
              child: Container(
                padding: EdgeInsets.symmetric(vertical: rs(16)),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: colors.primary,
                  borderRadius: BorderRadius.circular(rs(20)),
                ),
                child: Text(
                  '시작하기',
                  style: TextStyle(
                    color: colors.onPrimary,
                    fontWeight: FontWeight.w800,
                    fontSize: rs(15),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ModeButton extends StatefulWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _ModeButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });
  @override
  State<_ModeButton> createState() => _ModeButtonState();
}

class _ModeButtonState extends State<_ModeButton> {
  bool _down = false;
  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    final colors = context.colors;
    return Expanded(
      child: GestureDetector(
        onTapDown: (_) => setState(() => _down = true),
        onTapUp: (_) => setState(() => _down = false),
        onTapCancel: () => setState(() => _down = false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _down ? 0.94 : 1,
          duration: Duration(milliseconds: _down ? 80 : 220),
          curve: _down ? Curves.easeOut : Curves.elasticOut,
          child: Container(
            padding: EdgeInsets.symmetric(vertical: rs(12)),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: widget.selected ? colors.bg : Colors.transparent,
              borderRadius: BorderRadius.circular(rs(11)),
            ),
            child: Text(
              widget.label,
              style: TextStyle(
                fontSize: rs(14),
                fontWeight: FontWeight.w700,
                color: widget.selected ? colors.text : colors.textFaint,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
