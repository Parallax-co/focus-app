// app/index.tsx — time-of-day hero (greeting, Orbi, today's orbit ring), start button, week/streak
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
import '../services/user_profile.dart';
import '../widgets/goal_sheet.dart';
import '../widgets/home_parts.dart';
import '../widgets/login_required.dart';
import '../widgets/motion.dart';
import 'focus_screen.dart';

class _StudyStats {
  final int todayMs;
  final int weekMs;
  final int vsLastWeekMs; // this week so far minus last week at the same point
  final int streakDays;
  final List<Session> recent; // newest first
  final List<int> thisWeek; // ms per day, Mon..Sun
  final List<int> lastWeek;
  final List<Session> sessions;
  const _StudyStats(
    this.todayMs,
    this.weekMs,
    this.vsLastWeekMs,
    this.streakDays,
    this.recent,
    this.thisWeek,
    this.lastWeek,
    this.sessions,
  );
  static const empty = _StudyStats(0, 0, 0, 0, [], [0, 0, 0, 0, 0, 0, 0], [0, 0, 0, 0, 0, 0, 0], []);
}

Future<_StudyStats> _computeStats() async {
  final sessions = await getSessions();
  final goal = await loadDailyGoal();
  final now = DateTime.now();
  final nowMs = now.millisecondsSinceEpoch;
  final todayStart = startOfDay(nowMs);
  final weekStart = weekMonday(now).millisecondsSinceEpoch;
  final lastWeekStart = addDays(weekStart, -7);

  final daily = dailyTotals(sessions);
  final thisWeek = [for (var i = 0; i < 7; i++) daily[addDays(weekStart, i)] ?? 0];
  final lastWeek = [for (var i = 0; i < 7; i++) daily[addDays(lastWeekStart, i)] ?? 0];
  final todayMs = daily[todayStart] ?? 0;
  final weekMs = studiedBetween(sessions, weekStart, nowMs);
  final lastWeekByNow = studiedBetween(sessions, lastWeekStart, nowMs - 7 * dayMs);

  // Streak: consecutive days that hit the daily goal. Today counts once it's
  // reached; until then the streak runs up to yesterday.
  var streak = 0;
  var check = todayMs >= goal ? todayStart : prevDay(todayStart);
  while ((daily[check] ?? 0) >= goal) {
    streak++;
    check = prevDay(check);
  }

  final recent = [...sessions]..sort((a, b) => b.startTime.compareTo(a.startTime));
  return _StudyStats(
    todayMs,
    weekMs,
    weekMs - lastWeekByNow,
    streak,
    recent.take(2).toList(),
    thisWeek,
    lastWeek,
    sessions,
  );
}

String _dayLabel(int ts) {
  final today = startOfDay(DateTime.now().millisecondsSinceEpoch);
  final diff = ((today - startOfDay(ts)) / dayMs).round();
  if (diff == 0) return '오늘';
  if (diff == 1) return '어제';
  return weekdayKo(DateTime.fromMillisecondsSinceEpoch(ts));
}

/// Opens the start sheet (stopwatch/timer, learning contract, face mask) and
/// pushes the focus screen. Used by the home card and the ▶ in the tab bar.
Future<void> startFocusFlow(BuildContext context, [List<Session>? sessions]) async {
  final loggedIn = context.read<User?>() != null;
  if (!loggedIn) {
    if (await showLoginRequired(context) && context.mounted) context.go('/profile');
    return;
  }
  final recent = recentSubjects(sessions ?? await getSessions());
  if (!context.mounted) return;
  final result = await showAppSheet<StartChoice>(
    context,
    barrier: const Color.fromRGBO(0, 0, 0, 0.45),
    builder: (_) => _StartSessionSheet(recentSubjects: recent),
  );
  if (result == null || !context.mounted) return;
  await context.push(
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
    await startFocusFlow(context, _stats.sessions);
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final st = _stats;
    final user = context.watch<User?>();
    final name = (user?.displayName ?? '').trim().isNotEmpty
        ? user!.displayName!.trim()
        : (user?.email ?? '').split('@').first;
    final now = DateTime.now();

    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
          children: staggered([
            // Greeting; the avatar opens the profile.
            Row(
              children: [
                Tap(
                  onTap: () => context.go('/profile'),
                  child: Container(
                    width: 46,
                    height: 46,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: c.primaryDark,
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      name.isEmpty ? '?' : initialsOf(name).characters.first,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 18,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name.isEmpty ? '안녕하세요!' : '안녕하세요, $name!',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.5,
                          color: c.text,
                        ),
                      ),
                      Text(
                        '${now.month}월 ${now.day}일 ${weekdayKo(now)}',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: c.textFaint,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            ValueListenableBuilder<int>(
              valueListenable: dailyGoalMs,
              builder: (_, goal, _) => TodayCard(
                todayMs: st.todayMs,
                goalMs: goal,
                streakDays: st.streakDays,
                weekMs: st.weekMs,
                vsLastWeekMs: st.vsLastWeekMs,
                loading: _loading,
                onGoalTap: () async {
                  await showGoalSheet(context);
                  if (mounted) _load();
                },
              ),
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Text(
                  '최근 세션',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
                    color: c.text,
                  ),
                ),
                const Spacer(),
                Tap(
                  onTap: () => context.go('/history'),
                  child: Text(
                    '전체 보기',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: c.textFaint,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (st.recent.isEmpty)
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(kSharp),
                ),
                child: Text(
                  _loading ? '불러오는 중...' : '세션을 끝내면 여기에 쌓여요',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: c.textFaint, fontSize: 13),
                ),
              )
            else
              Row(
                children: [
                  for (var i = 0; i < 2; i++) ...[
                    if (i == 1) const SizedBox(width: 12),
                    Expanded(
                      child: i < st.recent.length
                          ? RecentSessionCard(
                              session: st.recent[i],
                              dayLabel: _dayLabel(st.recent[i].startTime),
                              featured: i == 0,
                              onOpen: () => context.go('/history'),
                              onPlay: _onStart,
                            )
                          : const SizedBox.shrink(),
                    ),
                  ],
                ],
              ),
            const SizedBox(height: 12),
            GhostStrip(
              sessions: st.sessions,
              loading: _loading,
              onTap: () async {
                await context.push('/ghost');
                if (mounted) _load();
              },
            ),
            const SizedBox(height: 12),
            WeekFlowCard(
              thisWeek: st.thisWeek,
              lastWeek: st.lastWeek,
              todayIndex: (now.weekday + 6) % 7,
            ),
          ], start: 1),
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
              borderRadius: BorderRadius.circular(kSharp),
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
                              style: TextStyle(
                                fontSize: rs(12),
                                color: colors.danger,
                              ),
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
                  ? () => Navigator.of(
                      context,
                    ).pop<StartChoice>((_mode, _totalMs, _contract(), _mask))
                  : null,
              child: Container(
                padding: EdgeInsets.symmetric(vertical: rs(16)),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: colors.primary,
                  borderRadius: BorderRadius.circular(999),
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
              borderRadius: BorderRadius.circular(kSharp),
            ),
            child: Column(
              children: [
                SizedBox(
                  height: rs(30),
                  child: Center(child: icon),
                ),
                SizedBox(height: rs(4)),
                Text(
                  m.label,
                  style: TextStyle(
                    fontSize: rs(12),
                    fontWeight: FontWeight.w700,
                    color: sel ? colors.onPrimary : colors.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    Color ic(FaceMask m) => _mask == m ? colors.onPrimary : colors.primary;
    return Container(
      padding: EdgeInsets.all(rs(14)),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(kSharp),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: rs(40),
                height: rs(40),
                decoration: BoxDecoration(
                  color: colors.primarySoft,
                  borderRadius: BorderRadius.circular(kSharp),
                ),
                alignment: Alignment.center,
                child: AppIcon(
                  'timelapse',
                  size: rs(20),
                  color: colors.primary,
                ),
              ),
              SizedBox(width: rs(12)),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '집중 타임랩스',
                      style: TextStyle(
                        fontSize: rs(15),
                        fontWeight: FontWeight.w800,
                        color: colors.text,
                      ),
                    ),
                    SizedBox(height: rs(2)),
                    Text(
                      '카메라가 공부하는 모습을 15초 영상으로 남겨요',
                      style: TextStyle(
                        fontSize: rs(12),
                        color: colors.textFaint,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: rs(14)),
          Text(
            '얼굴 가리기',
            style: TextStyle(
              fontSize: rs(11),
              color: colors.textFaint,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5,
            ),
          ),
          SizedBox(height: rs(8)),
          Row(
            children: [
              option(
                FaceMask.none,
                Icon(
                  Icons.face_rounded,
                  size: rs(24),
                  color: ic(FaceMask.none),
                ),
              ),
              SizedBox(width: rs(8)),
              option(FaceMask.orbi, Image.asset(orbiMaskAsset, height: rs(30))),
              SizedBox(width: rs(8)),
              option(
                FaceMask.blur,
                Icon(
                  Icons.blur_on_rounded,
                  size: rs(26),
                  color: ic(FaceMask.blur),
                ),
              ),
            ],
          ),
        ],
      ),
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
      hintStyle: TextStyle(
        color: colors.textFaint,
        fontWeight: FontWeight.w500,
      ),
    );
    Widget field(TextEditingController c, String hint, int max) => Container(
      padding: EdgeInsets.symmetric(horizontal: rs(14), vertical: rs(13)),
      decoration: BoxDecoration(
        color: colors.bg,
        borderRadius: BorderRadius.circular(kSharp),
      ),
      child: TextField(
        controller: c,
        maxLength: max,
        style: TextStyle(
          fontSize: rs(14),
          color: colors.text,
          fontWeight: FontWeight.w600,
        ),
        decoration: deco(hint),
      ),
    );

    return AnimatedContainer(
      duration: const Duration(milliseconds: 280),
      curve: kMotionCurve,
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(kSharp),
        border: Border.all(
          color: _contractOn
              ? colors.primary.withValues(alpha: 0.5)
              : Colors.transparent,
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
                      borderRadius: BorderRadius.circular(kSharp),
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
                          style: TextStyle(
                            fontSize: rs(12),
                            color: colors.textFaint,
                          ),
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
                                  onTap: () =>
                                      setState(() => _subject.text = sub),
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
                              onTap: _count == 0
                                  ? null
                                  : () => setState(
                                      () => _count =
                                          (_count - (_count > 10 ? 5 : 1))
                                              .clamp(0, 999),
                                    ),
                            ),
                            SizedBox(
                              width: rs(64),
                              child: AnimatedSwitcher(
                                duration: const Duration(milliseconds: 180),
                                transitionBuilder: (c, a) => ScaleTransition(
                                  scale: a,
                                  child: FadeTransition(opacity: a, child: c),
                                ),
                                child: Text(
                                  _count == 0 ? '—' : '$_count',
                                  key: ValueKey(_count),
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: rs(20),
                                    fontWeight: FontWeight.w800,
                                    color: colors.text,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            _StepButton(
                              icon: 'add',
                              onTap: () => setState(
                                () => _count = (_count + (_count >= 10 ? 5 : 1))
                                    .clamp(0, 999),
                              ),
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
                            _totalMs > 0
                                ? '타이머 시간(${formatMs(_totalMs)})으로 약속해요'
                                : '위에서 타이머 시간을 정해주세요',
                            style: TextStyle(
                              fontSize: rs(13),
                              color: colors.textMuted,
                            ),
                          )
                        else
                          Wrap(
                            spacing: rs(6),
                            runSpacing: rs(6),
                            children: [
                              for (final e in _estimates)
                                _Chip(
                                  label: e < 60
                                      ? '$e분'
                                      : (e % 60 == 0
                                            ? '${e ~/ 60}시간'
                                            : '${e ~/ 60}시간 ${e % 60}분'),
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
        decoration: const BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _Chip({
    required this.label,
    required this.selected,
    required this.onTap,
  });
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
