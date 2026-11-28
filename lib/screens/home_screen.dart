// app/index.tsx — greeting, today's progress ring, start button, week/streak
// cards and the last 3 study days.
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../router.dart';
import '../services/active_session.dart';
import '../services/stats.dart';
import '../services/insights.dart';
import '../services/storage.dart';
import '../services/timelapse.dart';
import '../theme/themes.dart';
import '../utils/format.dart';
import '../widgets/app_icon.dart';
import '../widgets/common.dart';
import '../widgets/duration_picker.dart';
import '../widgets/login_required.dart';
import '../widgets/motion.dart';
import 'focus_screen.dart';
import 'ghost_screen.dart';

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
  final List<Session> sessions;
  const _StudyStats(this.todayMs, this.weekMs, this.streakDays, this.recent, this.sessions);
  static const empty = _StudyStats(0, 0, 0, [], []);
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
  return _StudyStats(todayMs, weekMs, streak, recent, sessions);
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
    final result = await showAppSheet<StartChoice>(
      context,
      barrier: const Color.fromRGBO(0, 0, 0, 0.4),
      builder: (_) => _StartSessionSheet(recentSubjects: recentSubjects(_stats.sessions)),
    );
    if (result == null || !mounted) return;
    context.push(
      '/focus',
      extra: FocusArgs(
        sessionId: DateTime.now().millisecondsSinceEpoch.toString(),
        mode: result.$1,
        targetMs: result.$1 == FocusMode.timer ? result.$2 : null,
        contract: result.$3,
        faceMask: result.$4,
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
      backgroundColor: colors.pageBg,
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

              // Ghost Mode: you vs. past you
              Padding(
                padding: EdgeInsets.only(bottom: rs(16)),
                child: GhostMiniCard(
                  sessions: st.sessions,
                  loading: _loading,
                  onTap: () async {
                    await context.push('/ghost');
                    if (mounted) _load();
                  },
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
                      child: Row(
                        children: [
                          Text('최근 세션', style: smallTitle()),
                          const Spacer(),
                          Tap(
                            onTap: () => context.push('/replay'),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                AppIcon('replay', size: rs(14), color: colors.primary),
                                SizedBox(width: rs(4)),
                                Text(
                                  '리플레이',
                                  style: TextStyle(
                                    fontSize: rs(12),
                                    fontWeight: FontWeight.w700,
                                    color: colors.primary,
                                  ),
                                ),
                                AppIcon('chevron-forward', size: rs(14), color: colors.primary),
                              ],
                            ),
                          ),
                        ],
                      ),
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

// ─── Start-session sheet (stopwatch / timer + learning contract) ───────────

typedef StartChoice = (FocusMode, int, LearningContract?, FaceMask);

const _units = ['문제', '페이지', '개념', '강의'];
const _estimates = [30, 45, 60, 90, 120];

class _StartSessionSheet extends StatefulWidget {
  final List<String> recentSubjects;
  const _StartSessionSheet({this.recentSubjects = const []});
  @override
  State<_StartSessionSheet> createState() => _StartSessionSheetState();
}

class _StartSessionSheetState extends State<_StartSessionSheet> {
  FocusMode _mode = FocusMode.stopwatch;
  int _h = 0, _m = 0, _s = 0;
  static const _minTimerMs = 60 * 1000;

  bool _contractOn = false;
  FaceMask _mask = FaceMask.none;
  final _subject = TextEditingController();
  final _objective = TextEditingController();
  int _count = 0;
  String _unit = _units.first;
  int _estMin = 60;

  int get _totalMs => (_h * 3600 + _m * 60 + _s) * 1000;

  @override
  void initState() {
    super.initState();
    _objective.addListener(() => setState(() {}));
    if (timelapseSupported) {
      faceMaskPreferred().then((v) {
        if (mounted) setState(() => _mask = v);
      });
    }
  }

  @override
  void dispose() {
    _subject.dispose();
    _objective.dispose();
    super.dispose();
  }

  LearningContract? _contract() {
    if (!_contractOn) return null;
    final sub = _subject.text.trim();
    return LearningContract(
      objective: _objective.text.trim(),
      subject: sub.isEmpty ? null : sub,
      targetCount: _count > 0 ? _count : null,
      unit: _count > 0 ? _unit : null,
      estimatedMs: _mode == FocusMode.timer ? _totalMs : _estMin * 60000,
    );
  }

  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    final colors = context.colors;
    final timeOk = _mode == FocusMode.stopwatch || _totalMs > _minTimerMs;
    final contractOk = !_contractOn || _objective.text.trim().isNotEmpty;
    final canStart = timeOk && contractOk;

    return SingleChildScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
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
          AnimatedSize(
            duration: const Duration(milliseconds: 320),
            curve: kMotionCurve,
            alignment: Alignment.topCenter,
            child: _mode != FocusMode.timer
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: EdgeInsets.only(top: rs(20)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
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
                    ),
                  ),
          ),
          SizedBox(height: rs(16)),
          _buildContract(rs, colors),
          if (timelapseSupported) ...[
            SizedBox(height: rs(10)),
            _buildTimelapse(rs, colors),
          ],
          SizedBox(height: rs(20)),
          AnimatedOpacity(
            duration: const Duration(milliseconds: 200),
            opacity: canStart ? 1 : 0.4,
            child: Tap(
              activeOpacity: 0.85,
              onTap: canStart
                  ? () => Navigator.of(context).pop<StartChoice>((_mode, _totalMs, _contract(), _mask))
                  : null,
              child: Container(
                padding: EdgeInsets.symmetric(vertical: rs(16)),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: colors.primary,
                  borderRadius: BorderRadius.circular(rs(20)),
                ),
                child: Text(
                  _contractOn ? '계약하고 시작하기' : '시작하기',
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

  /// The camera always records the session; the one choice is how the
  /// face is hidden in the clip. Fixed once the session starts.
  Widget _buildTimelapse(Rs rs, ThemePalette colors) {
    Widget option(FaceMask m, Widget icon) {
      final sel = _mask == m;
      return Expanded(
        child: Tap(
          activeOpacity: 0.85,
          onTap: () {
            setState(() => _mask = m);
            setFaceMaskPreferred(m);
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: kMotionCurve,
            padding: EdgeInsets.symmetric(vertical: rs(10)),
            decoration: BoxDecoration(
              color: sel ? colors.primary : colors.bg,
              borderRadius: BorderRadius.circular(rs(12)),
            ),
            child: Column(children: [
              SizedBox(height: rs(30), child: Center(child: icon)),
              SizedBox(height: rs(4)),
              Text(m.label,
                  style: TextStyle(
                      fontSize: rs(12),
                      fontWeight: FontWeight.w700,
                      color: sel ? colors.onPrimary : colors.textMuted)),
            ]),
          ),
        ),
      );
    }

    Color ic(FaceMask m) => _mask == m ? colors.onPrimary : colors.primary;
    return Container(
      padding: EdgeInsets.all(rs(14)),
      decoration: BoxDecoration(color: colors.surface, borderRadius: BorderRadius.circular(rs(18))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Container(
            width: rs(40),
            height: rs(40),
            decoration: BoxDecoration(color: colors.primarySoft, borderRadius: BorderRadius.circular(rs(12))),
            alignment: Alignment.center,
            child: AppIcon('timelapse', size: rs(20), color: colors.primary),
          ),
          SizedBox(width: rs(12)),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('집중 타임랩스',
                  style: TextStyle(fontSize: rs(15), fontWeight: FontWeight.w800, color: colors.text)),
              SizedBox(height: rs(2)),
              Text('카메라가 공부하는 모습을 15초 영상으로 남겨요',
                  style: TextStyle(fontSize: rs(12), color: colors.textFaint, height: 1.35)),
            ]),
          ),
        ]),
        SizedBox(height: rs(14)),
        Text('얼굴 가리기',
            style: TextStyle(
                fontSize: rs(11), color: colors.textFaint, fontWeight: FontWeight.w700, letterSpacing: 0.5)),
        SizedBox(height: rs(8)),
        Row(children: [
          option(FaceMask.none, Icon(Icons.face_rounded, size: rs(24), color: ic(FaceMask.none))),
          SizedBox(width: rs(8)),
          option(FaceMask.orbi, Image.asset(orbiMaskAsset, height: rs(30))),
          SizedBox(width: rs(8)),
          option(FaceMask.blur, Icon(Icons.blur_on_rounded, size: rs(26), color: ic(FaceMask.blur))),
        ]),
      ]),
    );
  }

  Widget _buildContract(Rs rs, ThemePalette colors) {
    final label = TextStyle(
      fontSize: rs(11),
      color: colors.textFaint,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.5,
    );
    InputDecoration deco(String hint) => InputDecoration(
      isCollapsed: true,
      border: InputBorder.none,
      counterText: '',
      hintText: hint,
      hintStyle: TextStyle(color: colors.textFaint, fontWeight: FontWeight.w500),
    );
    Widget field(TextEditingController c, String hint, int max) => Container(
      padding: EdgeInsets.symmetric(horizontal: rs(14), vertical: rs(13)),
      decoration: BoxDecoration(
        color: colors.bg,
        borderRadius: BorderRadius.circular(rs(12)),
      ),
      child: TextField(
        controller: c,
        maxLength: max,
        style: TextStyle(fontSize: rs(14), color: colors.text, fontWeight: FontWeight.w600),
        decoration: deco(hint),
      ),
    );

    return AnimatedContainer(
      duration: const Duration(milliseconds: 280),
      curve: kMotionCurve,
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(rs(18)),
        border: Border.all(
          color: _contractOn ? colors.primary.withValues(alpha: 0.5) : Colors.transparent,
          width: 1.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Tap(
            activeOpacity: 0.9,
            onTap: () => setState(() => _contractOn = !_contractOn),
            child: Padding(
              padding: EdgeInsets.all(rs(14)),
              child: Row(
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 280),
                    width: rs(40),
                    height: rs(40),
                    decoration: BoxDecoration(
                      color: _contractOn ? colors.primary : colors.primarySoft,
                      borderRadius: BorderRadius.circular(rs(12)),
                    ),
                    alignment: Alignment.center,
                    child: AppIcon(
                      'contract',
                      size: rs(20),
                      color: _contractOn ? colors.onPrimary : colors.primary,
                    ),
                  ),
                  SizedBox(width: rs(12)),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '학습 계약',
                          style: TextStyle(
                            fontSize: rs(15),
                            fontWeight: FontWeight.w800,
                            color: colors.text,
                          ),
                        ),
                        SizedBox(height: rs(2)),
                        Text(
                          '시간보다 무엇을 해낼지 먼저 약속해요',
                          style: TextStyle(fontSize: rs(12), color: colors.textFaint),
                        ),
                      ],
                    ),
                  ),
                  _Switch(on: _contractOn, rs: rs),
                ],
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 340),
            curve: kMotionCurve,
            alignment: Alignment.topCenter,
            child: !_contractOn
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: EdgeInsets.fromLTRB(rs(14), 0, rs(14), rs(16)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text('과목', style: label),
                        SizedBox(height: rs(8)),
                        field(_subject, '예: 수학', 20),
                        if (widget.recentSubjects.isNotEmpty) ...[
                          SizedBox(height: rs(8)),
                          Wrap(
                            spacing: rs(6),
                            runSpacing: rs(6),
                            children: [
                              for (final sub in widget.recentSubjects)
                                _Chip(
                                  label: sub,
                                  selected: _subject.text.trim() == sub,
                                  onTap: () => setState(() => _subject.text = sub),
                                ),
                            ],
                          ),
                        ],
                        SizedBox(height: rs(14)),
                        Text('목표', style: label),
                        SizedBox(height: rs(8)),
                        field(_objective, '예: 확률 문제 20개 풀기', 40),
                        SizedBox(height: rs(14)),
                        Text('목표량 (선택)', style: label),
                        SizedBox(height: rs(8)),
                        Row(
                          children: [
                            _StepButton(
                              icon: 'remove',
                              onTap: _count == 0 ? null : () => setState(() => _count = (_count - (_count > 10 ? 5 : 1)).clamp(0, 999)),
                            ),
                            SizedBox(
                              width: rs(64),
                              child: AnimatedSwitcher(
                                duration: const Duration(milliseconds: 180),
                                transitionBuilder: (c, a) => ScaleTransition(scale: a, child: FadeTransition(opacity: a, child: c)),
                                child: Text(
                                  _count == 0 ? '—' : '$_count',
                                  key: ValueKey(_count),
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: rs(20),
                                    fontWeight: FontWeight.w800,
                                    color: colors.text,
                                    fontFeatures: const [FontFeature.tabularFigures()],
                                  ),
                                ),
                              ),
                            ),
                            _StepButton(
                              icon: 'add',
                              onTap: () => setState(() => _count = (_count + (_count >= 10 ? 5 : 1)).clamp(0, 999)),
                            ),
                            SizedBox(width: rs(10)),
                            Expanded(
                              child: SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: Row(
                                  children: [
                                    for (final u in _units)
                                      Padding(
                                        padding: EdgeInsets.only(right: rs(6)),
                                        child: _Chip(
                                          label: u,
                                          selected: _unit == u && _count > 0,
                                          onTap: () => setState(() {
                                            _unit = u;
                                            if (_count == 0) _count = 10;
                                          }),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: rs(14)),
                        Text('예상 시간', style: label),
                        SizedBox(height: rs(8)),
                        if (_mode == FocusMode.timer)
                          Text(
                            _totalMs > 0 ? '타이머 시간(${formatMs(_totalMs)})으로 약속해요' : '위에서 타이머 시간을 정해주세요',
                            style: TextStyle(fontSize: rs(13), color: colors.textMuted),
                          )
                        else
                          Wrap(
                            spacing: rs(6),
                            runSpacing: rs(6),
                            children: [
                              for (final e in _estimates)
                                _Chip(
                                  label: e < 60 ? '$e분' : (e % 60 == 0 ? '${e ~/ 60}시간' : '${e ~/ 60}시간 ${e % 60}분'),
                                  selected: _estMin == e,
                                  onTap: () => setState(() => _estMin = e),
                                ),
                            ],
                          ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _Switch extends StatelessWidget {
  final bool on;
  final Rs rs;
  const _Switch({required this.on, required this.rs});
  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutBack,
      width: rs(46),
      height: rs(28),
      padding: EdgeInsets.all(rs(3)),
      decoration: BoxDecoration(
        color: on ? colors.primary : colors.border,
        borderRadius: BorderRadius.circular(999),
      ),
      alignment: on ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        width: rs(22),
        height: rs(22),
        decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _Chip({required this.label, required this.selected, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    final colors = context.colors;
    return Tap(
      activeOpacity: 0.85,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: EdgeInsets.symmetric(horizontal: rs(12), vertical: rs(8)),
        decoration: BoxDecoration(
          color: selected ? colors.primary : colors.bg,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: rs(12),
            fontWeight: FontWeight.w700,
            color: selected ? colors.onPrimary : colors.textMuted,
          ),
        ),
      ),
    );
  }
}

class _StepButton extends StatelessWidget {
  final String icon;
  final VoidCallback? onTap;
  const _StepButton({required this.icon, this.onTap});
  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    final colors = context.colors;
    return Tap(
      activeOpacity: 0.8,
      onTap: onTap,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 160),
        opacity: onTap == null ? 0.35 : 1,
        child: Container(
          width: rs(36),
          height: rs(36),
          decoration: BoxDecoration(color: colors.bg, shape: BoxShape.circle),
          alignment: Alignment.center,
          child: AppIcon(icon, size: rs(18), color: colors.primary),
        ),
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
