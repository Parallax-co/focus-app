// app/index.tsx — hero, start button, week/streak
// cards and the last 3 study days.
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../router.dart';
import '../services/stats.dart';
import '../services/insights.dart';
import '../services/storage.dart';
import '../theme/themes.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import '../services/user_profile.dart';
import '../widgets/goal_sheet.dart';
import '../widgets/home_parts.dart';
import '../widgets/login_required.dart';
import '../widgets/motion.dart';
import 'focus_setup_screen.dart';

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
  static const empty = _StudyStats(
    0,
    0,
    0,
    0,
    [],
    [0, 0, 0, 0, 0, 0, 0],
    [0, 0, 0, 0, 0, 0, 0],
    [],
  );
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
  final thisWeek = [
    for (var i = 0; i < 7; i++) daily[addDays(weekStart, i)] ?? 0,
  ];
  final lastWeek = [
    for (var i = 0; i < 7; i++) daily[addDays(lastWeekStart, i)] ?? 0,
  ];
  final todayMs = daily[todayStart] ?? 0;
  final weekMs = studiedBetween(sessions, weekStart, nowMs);
  final lastWeekByNow = studiedBetween(
    sessions,
    lastWeekStart,
    nowMs - 7 * dayMs,
  );

  // Streak: consecutive days that hit the daily goal. Today counts once it's
  // reached; until then the streak runs up to yesterday.
  var streak = 0;
  var check = todayMs >= goal ? todayStart : prevDay(todayStart);
  while ((daily[check] ?? 0) >= goal) {
    streak++;
    check = prevDay(check);
  }

  final recent = [...sessions]
    ..sort((a, b) => b.startTime.compareTo(a.startTime));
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

/// Opens the 집중 준비 page (stopwatch/timer, subject, learning contract,
/// face mask) and pushes the focus screen. Used by the home card and the ▶ in the tab bar.
Future<void> startFocusFlow(
  BuildContext context, [
  List<Session>? sessions,
]) async {
  final loggedIn = context.read<User?>() != null;
  if (!loggedIn) {
    if (await showLoginRequired(context) && context.mounted) {
      context.go('/profile');
    }
    return;
  }
  final recent = recentSubjects(sessions ?? await getSessions());
  if (!context.mounted) return;
  final args = await openFocusSetup(context, recentSubjects: recent);
  if (args == null || !context.mounted) return;
  await context.push('/focus', extra: args);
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
    final stats = await _computeStats();
    if (!mounted) return;
    setState(() {
      _stats = stats;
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
    final colors = context.colors;
    final stats = _stats;
    final user = context.watch<User?>();
    final name = (user?.displayName ?? '').trim().isNotEmpty
        ? user!.displayName!.trim()
        : (user?.email ?? '').split('@').first;
    final now = DateTime.now();

    return Scaffold(
      backgroundColor: colors.bg,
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
                        color: colors.primaryDark,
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
                            color: colors.text,
                          ),
                        ),
                        Text(
                          '${now.month}월 ${now.day}일 ${weekdayKo(now)}',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: colors.textFaint,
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
                  todayMs: stats.todayMs,
                  goalMs: goal,
                  streakDays: stats.streakDays,
                  weekMs: stats.weekMs,
                  vsLastWeekMs: stats.vsLastWeekMs,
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
                      color: colors.text,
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
                        color: colors.textFaint,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (stats.recent.isEmpty)
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: colors.surface,
                    borderRadius: BorderRadius.circular(kSharp),
                  ),
                  child: Text(
                    _loading ? '불러오는 중...' : '세션을 끝내면 여기에 쌓여요',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: colors.textFaint, fontSize: 13),
                  ),
                )
              else
                Row(
                  children: [
                    for (var i = 0; i < 2; i++) ...[
                      if (i == 1) const SizedBox(width: 12),
                      Expanded(
                        child: i < stats.recent.length
                            ? RecentSessionCard(
                                session: stats.recent[i],
                                dayLabel: _dayLabel(stats.recent[i].startTime),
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
                sessions: stats.sessions,
                loading: _loading,
                onTap: () async {
                  await context.push('/ghost');
                  if (mounted) _load();
                },
              ),
              const SizedBox(height: 12),
              WeekFlowCard(
                thisWeek: stats.thisWeek,
                lastWeek: stats.lastWeek,
                todayIndex: (now.weekday + 6) % 7,
              ),
            ], start: 1),
          ),
        ),
      ),
    );
  }
}
