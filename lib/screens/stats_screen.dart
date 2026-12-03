// The 통계 (stats) tab. From top to bottom it shows:
//   1. a header
//   2. three summary cards: streak, this week, all time
//   3. a leaderboard preview (tap it to open the full leaderboard)
//   4. a weekly bar chart you can move back through past weeks
//   5. a quiz score line chart for the last 7 or 30 days
//   6. a month calendar of study time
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
import '../widgets/month_calendar.dart';
import '../widgets/motion.dart';
import 'day_screen.dart';

const _dayLabels = ['월', '화', '수', '목', '금', '토', '일'];

// ─── Small data helpers ──────────────────────────────────────────────────

/// One day in the weekly bar chart.
class _DayBar {
  /// Short weekday name, like '월'.
  final String label;

  /// How long you studied that day, in milliseconds.
  final int studiedMs;

  /// Midnight at the start of that day, in milliseconds.
  final int dayStartMs;

  const _DayBar({
    required this.label,
    required this.studiedMs,
    required this.dayStartMs,
  });
}

/// Builds the 7 bars (Monday to Sunday) for the week that starts on [monday].
List<_DayBar> _buildWeek(DateTime monday, Map<int, int> studiedMsByDay) {
  final bars = <_DayBar>[];
  for (var dayIndex = 0; dayIndex < 7; dayIndex++) {
    final day = DateTime(monday.year, monday.month, monday.day + dayIndex);
    final dayStartMs = day.millisecondsSinceEpoch;
    bars.add(
      _DayBar(
        label: _dayLabels[dayIndex],
        studiedMs: studiedMsByDay[dayStartMs] ?? 0,
        dayStartMs: dayStartMs,
      ),
    );
  }
  return bars;
}

/// '이번 주' for this week, '지난 주' for last week, otherwise 'N주 전'.
String _weekLabel(int weekOffset) {
  if (weekOffset == 0) return '이번 주';
  if (weekOffset == -1) return '지난 주';
  return '${weekOffset.abs()}주 전';
}

/// The average quiz score for each of the last [dayCount] days, oldest first.
/// A day with no quizzes is `null`, so the chart leaves a gap there.
List<int?> _dailyQuizAverages(
  List<QuizAttempt> attempts,
  int dayCount,
  int todayStartMs,
) {
  final percentSumByDay = <int, int>{};
  final attemptCountByDay = <int, int>{};
  for (final attempt in attempts) {
    final dayStartMs = startOfDay(attempt.takenAt);
    percentSumByDay[dayStartMs] =
        (percentSumByDay[dayStartMs] ?? 0) + attempt.percentage;
    attemptCountByDay[dayStartMs] = (attemptCountByDay[dayStartMs] ?? 0) + 1;
  }

  final averages = <int?>[];
  for (var daysAgo = dayCount - 1; daysAgo >= 0; daysAgo--) {
    final dayStartMs = addDays(todayStartMs, -daysAgo);
    final count = attemptCountByDay[dayStartMs];
    if (count == null) {
      averages.add(null);
    } else {
      averages.add((percentSumByDay[dayStartMs]! / count).round());
    }
  }
  return averages;
}

int _averagePercent(List<QuizAttempt> attempts) {
  if (attempts.isEmpty) return 0;
  var sum = 0;
  for (final attempt in attempts) {
    sum += attempt.percentage;
  }
  return (sum / attempts.length).round();
}

int _bestPercent(List<QuizAttempt> attempts) {
  if (attempts.isEmpty) return 0;
  var best = attempts.first.percentage;
  for (final attempt in attempts) {
    best = math.max(best, attempt.percentage);
  }
  return best;
}

// ─── Leaderboard helpers ─────────────────────────────────────────────────

/// Which ranking the leaderboard shows.
enum _LeaderboardMode { global, friends, streak }

String _leaderboardModeLabel(_LeaderboardMode mode) => switch (mode) {
  _LeaderboardMode.global => '전체 · 이번 주',
  _LeaderboardMode.friends => '친구',
  _LeaderboardMode.streak => '연속 기록',
};

String _emptyLeaderboardMessage(_LeaderboardMode mode) {
  if (mode == _LeaderboardMode.friends) return '친구를 추가하면 순위가 표시돼요';
  return '아직 데이터가 없어요';
}

/// "HH:MM:SS", used for weekly study time on the leaderboard.
String _hoursMinutesSeconds(int ms) {
  final totalSeconds = ms ~/ 1000;
  final hours = totalSeconds ~/ 3600;
  final minutes = (totalSeconds % 3600) ~/ 60;
  final seconds = totalSeconds % 60;
  return '${two(hours)}:${two(minutes)}:${two(seconds)}';
}

/// The number shown on the right of a leaderboard row.
String _leaderboardValue(_LeaderboardMode mode, LeaderboardEntry entry) {
  if (mode == _LeaderboardMode.streak) return '${entry.streak}일';
  return _hoursMinutesSeconds(entry.weeklyMs);
}

/// The three sorted leaderboard lists, built once per screen build.
class _LeaderboardLists {
  final List<LeaderboardEntry> globalWeekly;
  final List<LeaderboardEntry> friendsWeekly;
  final List<LeaderboardEntry> globalStreak;

  const _LeaderboardLists({
    required this.globalWeekly,
    required this.friendsWeekly,
    required this.globalStreak,
  });

  factory _LeaderboardLists.from(
    List<LeaderboardEntry> entries,
    Set<String> friendUids,
    String? myUid,
  ) {
    final byWeeklyTime = [...entries];
    byWeeklyTime.sort((a, b) => b.weeklyMs.compareTo(a.weeklyMs));

    final byStreak = [...entries];
    byStreak.sort((a, b) => b.streak.compareTo(a.streak));

    // Friends list = my friends plus me, still sorted by weekly time.
    final friendsAndMe = byWeeklyTime.where((entry) {
      return friendUids.contains(entry.uid) || entry.uid == myUid;
    }).toList();

    return _LeaderboardLists(
      globalWeekly: byWeeklyTime,
      friendsWeekly: friendsAndMe,
      globalStreak: byStreak,
    );
  }

  List<LeaderboardEntry> forMode(_LeaderboardMode mode) => switch (mode) {
    _LeaderboardMode.global => globalWeekly,
    _LeaderboardMode.friends => friendsWeekly,
    _LeaderboardMode.streak => globalStreak,
  };
}

// ─── The screen ──────────────────────────────────────────────────────────

class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key});
  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> with RouteFocusReload {
  List<Session> _sessions = [];
  List<QuizAttempt> _attempts = [];
  bool _loading = true;

  /// The bar the user tapped in the weekly chart, or null.
  _DayBar? _selectedDay;

  /// 0 = this week, -1 = last week, -2 = two weeks ago, ...
  int _weekOffset = 0;

  /// How many days the quiz chart shows: 7 or 30.
  int _quizRangeDays = 7;

  List<LeaderboardEntry> _leaderboard = [];
  Set<String> _friendUids = {};
  _LeaderboardMode _leaderboardMode = _LeaderboardMode.global;

  @override
  String get focusPath => '/stats';

  @override
  void onRouteFocused() => _load();

  Future<void> _load() async {
    if (_sessions.isEmpty) setState(() => _loading = true);

    // Start both loads first, then wait, so they run at the same time.
    final sessionsFuture = getSessions();
    final attemptsFuture = getQuizAttempts();
    final sessions = await sessionsFuture;
    final attempts = await attemptsFuture;
    if (!mounted) return;
    setState(() {
      _sessions = sessions;
      _attempts = attempts;
      _loading = false;
    });

    // These two are "best effort": if they fail, the rest of the screen
    // still works, so we only log the error.
    _loadLeaderboard();
    _loadFriends();
  }

  /// Uploads my latest stats, then downloads the leaderboard.
  Future<void> _loadLeaderboard() async {
    try {
      await syncMyLeaderboardEntry();
      final leaderboard = await getLeaderboard();
      if (mounted) setState(() => _leaderboard = leaderboard);
    } catch (error) {
      debugPrint('leaderboard failed: $error');
    }
  }

  Future<void> _loadFriends() async {
    try {
      final friends = await getMyFriends();
      final acceptedUids = <String>{};
      for (final friend in friends) {
        if (friend.status == 'accepted') acceptedUids.add(friend.uid);
      }
      if (mounted) setState(() => _friendUids = acceptedUids);
    } catch (error) {
      debugPrint('friends fetch failed: $error');
    }
  }

  void _changeWeek(int step) {
    setState(() {
      _weekOffset += step;
      _selectedDay = null;
    });
  }

  void _selectDay(_DayBar bar) {
    setState(() {
      // Days with no study have nothing to show, so tapping them clears it.
      _selectedDay = bar.studiedMs > 0 ? bar : null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final colors = context.colors;

    if (_loading) {
      return Scaffold(
        backgroundColor: colors.bg,
        body: Center(
          child: Text(
            '불러오는 중…',
            style: TextStyle(color: colors.textFaint, fontSize: scaled(14)),
          ),
        ),
      );
    }

    // Study time
    final studiedMsByDay = dailyTotals(_sessions);
    final todayStartMs = startOfDay(DateTime.now().millisecondsSinceEpoch);
    final thisMonday = weekMonday(DateTime.now());
    final shownMonday = DateTime(
      thisMonday.year,
      thisMonday.month,
      thisMonday.day + _weekOffset * 7,
    );
    final week = _buildWeek(shownMonday, studiedMsByDay);
    var weekTotalMs = 0;
    for (final bar in week) {
      weekTotalMs += bar.studiedMs;
    }
    var allTimeMs = 0;
    for (final session in _sessions) {
      allTimeMs += session.durationMs;
    }
    final streakDays = streakFrom(studiedMsByDay);

    // Leaderboard
    final myUid = context.read<User?>()?.uid;
    final leaderboardLists = _LeaderboardLists.from(
      _leaderboard,
      _friendUids,
      myUid,
    );

    return Scaffold(
      backgroundColor: colors.bg,
      body: SafeArea(
        bottom: false,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 400),
          builder: (_, opacity, child) =>
              Opacity(opacity: opacity, child: child),
          child: ListView(
            padding: EdgeInsets.only(bottom: scaled(48)),
            children: staggered([
              const _StatsHeader(),
              _SummaryCards(
                streakDays: streakDays,
                weekTotalMs: weekTotalMs,
                allTimeMs: allTimeMs,
              ),
              _SectionCard(
                onTap: () => _openLeaderboard(context, myUid, leaderboardLists),
                child: _LeaderboardPreview(
                  mode: _leaderboardMode,
                  entries: leaderboardLists.forMode(_leaderboardMode),
                  myUid: myUid,
                ),
              ),
              _SectionCard(
                child: _WeeklyBarsContent(
                  week: week,
                  weekOffset: _weekOffset,
                  weekTotalMs: weekTotalMs,
                  todayStartMs: todayStartMs,
                  selectedDay: _selectedDay,
                  onPreviousWeek: () => _changeWeek(-1),
                  onNextWeek: () => _changeWeek(1),
                  onDayTap: _selectDay,
                  onClearSelection: () => setState(() => _selectedDay = null),
                ),
              ),
              _SectionCard(
                child: _QuizTrendContent(
                  attempts: _attempts,
                  rangeDays: _quizRangeDays,
                  dailyAverages: _dailyQuizAverages(
                    _attempts,
                    _quizRangeDays,
                    todayStartMs,
                  ),
                  onRangeChanged: (days) =>
                      setState(() => _quizRangeDays = days),
                ),
              ),
              _SectionCard(
                child: MonthCalendar(
                  daily: studiedMsByDay,
                  onDayTap: (day) async {
                    await openDayScreen(context, day);
                    if (mounted) _load();
                  },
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
    _LeaderboardLists lists,
  ) {
    showAppSheet(
      context,
      maxHeightFactor: 0.82,
      padding: const EdgeInsets.fromLTRB(22, 14, 22, 36),
      handleWidth: 38,
      handleGap: 18,
      // StatefulBuilder lets the sheet redraw itself when the mode changes.
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) => _LeaderboardSheet(
          mode: _leaderboardMode,
          lists: lists,
          myUid: myUid,
          onModeChanged: (mode) {
            setState(() => _leaderboardMode = mode); // the screen behind
            setSheetState(() {}); // the sheet itself
          },
        ),
      ),
    );
  }
}

// ─── Shared pieces ───────────────────────────────────────────────────────

/// A white rounded card. If [onTap] is given, the whole card is tappable.
class _SectionCard extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  const _SectionCard({required this.child, this.onTap});

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final card = Container(
      margin: EdgeInsets.fromLTRB(scaled(24), 0, scaled(24), scaled(16)),
      padding: EdgeInsets.all(scaled(20)),
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(kSharp),
      ),
      child: child,
    );
    if (onTap == null) return card;
    return Tap(activeOpacity: 0.85, onTap: onTap, child: card);
  }
}

/// A bold card title with a small grey line under it.
class _CardTitle extends StatelessWidget {
  final String title;
  final String subtitle;
  const _CardTitle({required this.title, required this.subtitle});

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final colors = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: scaled(14),
            fontWeight: FontWeight.w700,
            color: colors.text,
          ),
        ),
        Text(
          subtitle,
          style: TextStyle(fontSize: scaled(12), color: colors.textFaint),
        ),
      ],
    );
  }
}

// ─── 1. Header ───────────────────────────────────────────────────────────

class _StatsHeader extends StatelessWidget {
  const _StatsHeader();

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final colors = context.colors;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        scaled(24),
        scaled(20),
        scaled(24),
        scaled(16),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '통계',
                  style: TextStyle(
                    fontSize: scaled(22),
                    fontWeight: FontWeight.w800,
                    color: colors.text,
                    letterSpacing: -0.5,
                  ),
                ),
                SizedBox(height: scaled(2)),
                Text(
                  '공부 기록을 한눈에',
                  style: TextStyle(
                    fontSize: scaled(13),
                    color: colors.textFaint,
                  ),
                ),
              ],
            ),
          ),
          AppIcon('stats-chart', size: scaled(22), color: colors.primary),
        ],
      ),
    );
  }
}

// ─── 2. Summary cards ────────────────────────────────────────────────────

class _SummaryCards extends StatelessWidget {
  final int streakDays;
  final int weekTotalMs;
  final int allTimeMs;
  const _SummaryCards({
    required this.streakDays,
    required this.weekTotalMs,
    required this.allTimeMs,
  });

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final colors = context.colors;
    final streakLabelColor = colors.onSecondary.withValues(alpha: 0.7);

    return Padding(
      padding: EdgeInsets.fromLTRB(scaled(24), 0, scaled(24), scaled(24)),
      // IntrinsicHeight + stretch: all three cards share one height.
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _SummaryCard(
              value: '$streakDays일',
              highlighted: true,
              label: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AppIcon('fire', size: scaled(10), color: streakLabelColor),
                  SizedBox(width: scaled(4)),
                  Text(
                    '연속',
                    style: _summaryLabelStyle(context, highlighted: true),
                  ),
                ],
              ),
            ),
            SizedBox(width: scaled(10)),
            _SummaryCard(
              value: formatMs(weekTotalMs),
              label: Text('이번 주', style: _summaryLabelStyle(context)),
            ),
            SizedBox(width: scaled(10)),
            _SummaryCard(
              value: formatMs(allTimeMs),
              label: Text('누적 시간', style: _summaryLabelStyle(context)),
            ),
          ],
        ),
      ),
    );
  }
}

TextStyle _summaryLabelStyle(BuildContext context, {bool highlighted = false}) {
  final scaled = ScreenScale.of(context);
  final colors = context.colors;
  return TextStyle(
    fontSize: scaled(10),
    color: highlighted
        ? colors.onSecondary.withValues(alpha: 0.7)
        : colors.textFaint,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.4,
  );
}

/// One of the three summary cards. The [highlighted] one is yellow.
class _SummaryCard extends StatelessWidget {
  final String value;
  final Widget label;
  final bool highlighted;
  const _SummaryCard({
    required this.value,
    required this.label,
    this.highlighted = false,
  });

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final colors = context.colors;
    return Expanded(
      child: Container(
        padding: EdgeInsets.symmetric(
          vertical: scaled(14),
          horizontal: scaled(12),
        ),
        decoration: BoxDecoration(
          color: highlighted ? colors.secondary : colors.surface,
          borderRadius: BorderRadius.circular(kSharp),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            OneLineText(
              value,
              style: TextStyle(
                fontSize: scaled(18),
                fontWeight: FontWeight.w800,
                color: highlighted ? colors.onSecondary : colors.text,
              ),
            ),
            SizedBox(height: scaled(4)),
            FittedBox(fit: BoxFit.scaleDown, child: label),
          ],
        ),
      ),
    );
  }
}

// ─── 3. Leaderboard preview ──────────────────────────────────────────────

/// The top 3 people, plus my own row if I'm not in the top 3.
class _LeaderboardPreview extends StatelessWidget {
  final _LeaderboardMode mode;
  final List<LeaderboardEntry> entries;
  final String? myUid;
  const _LeaderboardPreview({
    required this.mode,
    required this.entries,
    required this.myUid,
  });

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final colors = context.colors;

    final myIndex = entries.indexWhere((entry) => entry.uid == myUid);
    final topCount = math.min(3, entries.length);
    final showMyRowSeparately = myIndex >= 3;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            AppIcon('trophy', size: scaled(16), color: colors.primary),
            SizedBox(width: scaled(8)),
            Expanded(
              child: _CardTitle(
                title: '리더보드',
                subtitle: _leaderboardModeLabel(mode),
              ),
            ),
            AppIcon('chevron-forward', size: scaled(16), color: colors.border),
          ],
        ),
        SizedBox(height: scaled(16)),
        if (entries.isEmpty)
          Text(
            _emptyLeaderboardMessage(mode),
            style: TextStyle(fontSize: scaled(12), color: colors.textFaint),
          )
        else ...[
          for (var index = 0; index < topCount; index++)
            _LeaderboardRow(
              rank: index + 1,
              entry: entries[index],
              value: _leaderboardValue(mode, entries[index]),
              isMe: entries[index].uid == myUid,
            ),
          if (showMyRowSeparately)
            _LeaderboardRow(
              rank: myIndex + 1,
              entry: entries[myIndex],
              value: _leaderboardValue(mode, entries[myIndex]),
              isMe: true,
              nameOverride: '나',
            ),
        ],
      ],
    );
  }
}

/// The full leaderboard, shown in a bottom sheet.
class _LeaderboardSheet extends StatelessWidget {
  final _LeaderboardMode mode;
  final _LeaderboardLists lists;
  final String? myUid;
  final ValueChanged<_LeaderboardMode> onModeChanged;
  const _LeaderboardSheet({
    required this.mode,
    required this.lists,
    required this.myUid,
    required this.onModeChanged,
  });

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final colors = context.colors;
    final entries = lists.forMode(mode);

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
                  fontSize: scaled(18),
                  fontWeight: FontWeight.w800,
                  color: colors.text,
                ),
              ),
            ),
            Tap(
              onTap: () => Navigator.of(context).pop(),
              child: AppIcon(
                'close',
                size: scaled(20),
                color: colors.textFaint,
              ),
            ),
          ],
        ),
        SizedBox(height: scaled(16)),
        _LeaderboardModeTabs(selected: mode, onChanged: onModeChanged),
        SizedBox(height: scaled(16)),
        ConstrainedBox(
          constraints: BoxConstraints(maxHeight: scaled(420)),
          child: entries.isEmpty
              ? Padding(
                  padding: EdgeInsets.symmetric(vertical: scaled(24)),
                  child: Text(
                    _emptyLeaderboardMessage(mode),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: scaled(13),
                      color: colors.textFaint,
                    ),
                  ),
                )
              : ListView.builder(
                  shrinkWrap: true,
                  itemCount: entries.length,
                  itemBuilder: (_, index) {
                    final entry = entries[index];
                    return _LeaderboardRow(
                      rank: index + 1,
                      entry: entry,
                      value: _leaderboardValue(mode, entry),
                      isMe: entry.uid == myUid,
                      full: true,
                    );
                  },
                ),
        ),
      ],
    );
  }
}

/// The three tabs at the top of the leaderboard sheet.
class _LeaderboardModeTabs extends StatelessWidget {
  final _LeaderboardMode selected;
  final ValueChanged<_LeaderboardMode> onChanged;
  const _LeaderboardModeTabs({required this.selected, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final colors = context.colors;
    return Container(
      padding: EdgeInsets.all(scaled(4)),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(kSharp),
      ),
      child: Row(
        children: [
          for (final mode in _LeaderboardMode.values)
            Expanded(
              child: Tap(
                activeOpacity: 0.85,
                onTap: () => onChanged(mode),
                child: Container(
                  padding: EdgeInsets.symmetric(vertical: scaled(9)),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: mode == selected ? colors.bg : Colors.transparent,
                    borderRadius: BorderRadius.circular(scaled(11)),
                  ),
                  child: Text(
                    _leaderboardModeLabel(mode),
                    style: TextStyle(
                      fontSize: scaled(12),
                      fontWeight: FontWeight.w700,
                      color: mode == selected ? colors.text : colors.textFaint,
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

/// One person on the leaderboard: rank, initials, name and value.
/// [full] is the bigger style used in the sheet.
class _LeaderboardRow extends StatelessWidget {
  final int rank;
  final LeaderboardEntry entry;
  final String value;
  final bool isMe;
  final bool full;
  final String? nameOverride;
  const _LeaderboardRow({
    required this.rank,
    required this.entry,
    required this.value,
    required this.isMe,
    this.full = false,
    this.nameOverride,
  });

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final colors = context.colors;
    final highlightRank = full && rank <= 3;
    final gap = scaled(full ? 12 : 10);

    var name = entry.displayName;
    if (isMe) name = '$name (나)';
    if (nameOverride != null) name = nameOverride!;

    EdgeInsets padding;
    if (full) {
      padding = EdgeInsets.symmetric(
        vertical: scaled(10),
        horizontal: scaled(10),
      );
    } else {
      padding = EdgeInsets.symmetric(vertical: scaled(8));
    }

    // In the full sheet, my own row gets a light blue background.
    BoxDecoration? background;
    if (full && isMe) {
      background = BoxDecoration(
        color: colors.primarySoft,
        borderRadius: BorderRadius.circular(kSharp),
      );
    }

    return Container(
      padding: padding,
      decoration: background,
      child: Row(
        children: [
          SizedBox(
            width: scaled(18),
            child: Text(
              '$rank',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: scaled(12),
                fontWeight: FontWeight.w800,
                color: highlightRank ? colors.primary : colors.textFaint,
              ),
            ),
          ),
          SizedBox(width: gap),
          Container(
            width: scaled(28),
            height: scaled(28),
            decoration: BoxDecoration(
              color: colors.primarySoft,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Text(
              initialsOf(entry.displayName),
              style: TextStyle(
                fontSize: scaled(11),
                fontWeight: FontWeight.w800,
                color: colors.primary,
              ),
            ),
          ),
          SizedBox(width: gap),
          Expanded(
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: scaled(13),
                fontWeight: FontWeight.w600,
                color: isMe && !full ? colors.primary : colors.text,
              ),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: scaled(13),
              fontWeight: FontWeight.w800,
              color: colors.text,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── 4. Weekly bar chart ─────────────────────────────────────────────────

class _WeeklyBarsContent extends StatelessWidget {
  final List<_DayBar> week;
  final int weekOffset;
  final int weekTotalMs;
  final int todayStartMs;
  final _DayBar? selectedDay;
  final VoidCallback onPreviousWeek;
  final VoidCallback onNextWeek;
  final ValueChanged<_DayBar> onDayTap;
  final VoidCallback onClearSelection;
  const _WeeklyBarsContent({
    required this.week,
    required this.weekOffset,
    required this.weekTotalMs,
    required this.todayStartMs,
    required this.selectedDay,
    required this.onPreviousWeek,
    required this.onNextWeek,
    required this.onDayTap,
    required this.onClearSelection,
  });

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final colors = context.colors;
    final chartHeight = scaled(140);

    // The longest day gets the tallest bar; the others are in proportion.
    var longestDayMs = 1;
    for (final bar in week) {
      longestDayMs = math.max(longestDayMs, bar.studiedMs);
    }
    final tallestBarHeight = chartHeight - scaled(20);

    double barHeight(_DayBar bar) {
      if (bar.studiedMs == 0) return 0;
      final height = bar.studiedMs / longestDayMs * tallestBarHeight;
      return math.max(height, 4.0); // keep tiny days visible
    }

    final selected = selectedDay;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: _CardTitle(
                title: '주간 공부 시간',
                subtitle: '${formatMs(weekTotalMs)} 합계',
              ),
            ),
            _WeekNavButton(
              icon: 'chevron-back',
              disabled: false,
              onTap: onPreviousWeek,
            ),
            SizedBox(width: scaled(8)),
            SizedBox(
              width: scaled(48),
              child: OneLineText(
                _weekLabel(weekOffset),
                style: TextStyle(
                  fontSize: scaled(12),
                  color: colors.textMuted,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            SizedBox(width: scaled(8)),
            _WeekNavButton(
              icon: 'chevron-forward',
              disabled: weekOffset == 0, // can't go past this week
              onTap: onNextWeek,
            ),
          ],
        ),
        SizedBox(height: scaled(16)),
        SizedBox(
          height: chartHeight,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var dayIndex = 0; dayIndex < 7; dayIndex++) ...[
                if (dayIndex > 0) SizedBox(width: scaled(6)),
                Expanded(
                  child: _DayBarColumn(
                    // A new key restarts the grow animation when the week changes.
                    key: ValueKey('$weekOffset-$dayIndex'),
                    bar: week[dayIndex],
                    height: barHeight(week[dayIndex]),
                    isToday: week[dayIndex].dayStartMs == todayStartMs,
                    animationDelayMs: dayIndex * 40,
                    onTap: () => onDayTap(week[dayIndex]),
                  ),
                ),
              ],
            ],
          ),
        ),
        if (selected != null)
          _SelectedDayInfo(day: selected, onClose: onClearSelection),
      ],
    );
  }
}

/// A round "<" or ">" button for moving between weeks.
class _WeekNavButton extends StatelessWidget {
  final String icon;
  final bool disabled;
  final VoidCallback onTap;
  const _WeekNavButton({
    required this.icon,
    required this.disabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final colors = context.colors;
    return Opacity(
      opacity: disabled ? 0.35 : 1,
      child: Tap(
        onTap: disabled ? null : onTap,
        child: Container(
          width: scaled(28),
          height: scaled(28),
          decoration: BoxDecoration(color: colors.bg, shape: BoxShape.circle),
          alignment: Alignment.center,
          child: AppIcon(icon, size: scaled(14), color: colors.textMuted),
        ),
      ),
    );
  }
}

/// One tappable column of the chart: the bar with the weekday under it.
class _DayBarColumn extends StatelessWidget {
  final _DayBar bar;
  final double height;
  final bool isToday;
  final int animationDelayMs;
  final VoidCallback onTap;
  const _DayBarColumn({
    super.key,
    required this.bar,
    required this.height,
    required this.isToday,
    required this.animationDelayMs,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final colors = context.colors;
    return Tap(
      activeOpacity: 0.75,
      onTap: onTap,
      child: Column(
        children: [
          Expanded(
            child: Align(
              alignment: Alignment.bottomCenter,
              child: _AnimatedBar(
                height: height,
                isToday: isToday,
                delayMs: animationDelayMs,
              ),
            ),
          ),
          SizedBox(height: scaled(6)),
          Text(
            bar.label,
            style: TextStyle(
              fontSize: scaled(11),
              color: isToday ? colors.primary : colors.textFaint,
              fontWeight: isToday ? FontWeight.w800 : FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// A bar that waits [delayMs], then grows up to [height] with a small bounce.
class _AnimatedBar extends StatelessWidget {
  final double height;
  final bool isToday;
  final int delayMs;
  const _AnimatedBar({
    required this.height,
    required this.isToday,
    required this.delayMs,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return FutureBuilder(
      future: Future.delayed(Duration(milliseconds: delayMs)),
      builder: (_, snapshot) {
        final delayIsOver = snapshot.connectionState == ConnectionState.done;
        return TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: delayIsOver ? height : 0),
          duration: const Duration(milliseconds: 600),
          curve: Curves.easeOutBack,
          builder: (_, animatedHeight, _) => Container(
            // easeOutBack can dip just below 0, so stop it at 0.
            height: animatedHeight < 0 ? 0 : animatedHeight,
            width: double.infinity,
            decoration: BoxDecoration(
              color: isToday ? colors.primary : colors.heat[2],
              borderRadius: BorderRadius.circular(6),
              boxShadow: isToday
                  ? primaryShadow(colors.primary, opacity: 0.35, blur: 6, dy: 2)
                  : null,
            ),
          ),
        );
      },
    );
  }
}

/// The line under the chart after tapping a bar: "월 — 1h 5m 공부".
class _SelectedDayInfo extends StatelessWidget {
  final _DayBar day;
  final VoidCallback onClose;
  const _SelectedDayInfo({required this.day, required this.onClose});

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final colors = context.colors;
    return Container(
      margin: EdgeInsets.only(top: scaled(14)),
      padding: EdgeInsets.only(top: scaled(14)),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: colors.borderSoft)),
      ),
      child: Row(
        children: [
          Container(
            width: scaled(8),
            height: scaled(8),
            decoration: BoxDecoration(
              color: colors.primary,
              shape: BoxShape.circle,
            ),
          ),
          SizedBox(width: scaled(8)),
          Expanded(
            child: Text(
              '${day.label} — ${formatMs(day.studiedMs)} 공부',
              style: TextStyle(fontSize: scaled(13), color: colors.textMuted),
            ),
          ),
          Tap(
            onTap: onClose,
            child: AppIcon(
              'close-circle',
              size: scaled(16),
              color: colors.border,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── 5. Quiz score trend ─────────────────────────────────────────────────

class _QuizTrendContent extends StatelessWidget {
  final List<QuizAttempt> attempts;
  final int rangeDays;
  final List<int?> dailyAverages;
  final ValueChanged<int> onRangeChanged;
  const _QuizTrendContent({
    required this.attempts,
    required this.rangeDays,
    required this.dailyAverages,
    required this.onRangeChanged,
  });

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final colors = context.colors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(
              child: _CardTitle(title: '퀴즈 점수 추이', subtitle: '일별 평균 정답률'),
            ),
            _QuizRangeToggle(
              selectedDays: rangeDays,
              onChanged: onRangeChanged,
            ),
          ],
        ),
        SizedBox(height: scaled(16)),
        Row(
          children: [
            _QuizStatBox(value: '${attempts.length}회', label: '총 횟수'),
            SizedBox(width: scaled(10)),
            _QuizStatBox(value: '${_averagePercent(attempts)}%', label: '평균'),
            SizedBox(width: scaled(10)),
            _QuizStatBox(value: '${_bestPercent(attempts)}%', label: '최고'),
          ],
        ),
        SizedBox(height: scaled(16)),
        if (attempts.isEmpty)
          const _NoQuizzesYet()
        else ...[
          SizedBox(
            height: scaled(160),
            child: CustomPaint(
              size: Size.infinite,
              painter: _QuizChartPainter(
                points: dailyAverages,
                colors: colors,
                labelSize: scaled(9),
              ),
            ),
          ),
          SizedBox(height: scaled(4)),
          Text(
            '지난 $rangeDays일',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: scaled(10), color: colors.textFaint),
          ),
        ],
      ],
    );
  }
}

/// The small "7일 | 30일" switch.
class _QuizRangeToggle extends StatelessWidget {
  final int selectedDays;
  final ValueChanged<int> onChanged;
  const _QuizRangeToggle({required this.selectedDays, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final colors = context.colors;
    return Container(
      padding: EdgeInsets.all(scaled(2)),
      decoration: BoxDecoration(
        color: colors.bg,
        borderRadius: BorderRadius.circular(kSharp),
      ),
      child: Row(
        children: [
          for (final days in [7, 30])
            Tap(
              activeOpacity: 0.8,
              onTap: () => onChanged(days),
              child: Container(
                padding: EdgeInsets.symmetric(
                  vertical: scaled(5),
                  horizontal: scaled(10),
                ),
                decoration: BoxDecoration(
                  color: days == selectedDays
                      ? colors.surface
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(scaled(8)),
                ),
                child: Text(
                  '$days일',
                  style: TextStyle(
                    fontSize: scaled(11),
                    fontWeight: FontWeight.w700,
                    color: days == selectedDays
                        ? colors.text
                        : colors.textFaint,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// One of the three small boxes: 총 횟수, 평균, 최고.
class _QuizStatBox extends StatelessWidget {
  final String value;
  final String label;
  const _QuizStatBox({required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final colors = context.colors;
    return Expanded(
      child: Container(
        padding: EdgeInsets.symmetric(vertical: scaled(10)),
        decoration: BoxDecoration(
          color: colors.bg,
          borderRadius: BorderRadius.circular(kSharp),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: TextStyle(
                fontSize: scaled(16),
                fontWeight: FontWeight.w800,
                color: colors.text,
              ),
            ),
            SizedBox(height: scaled(2)),
            Text(
              label,
              style: TextStyle(
                fontSize: scaled(10),
                color: colors.textFaint,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.4,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NoQuizzesYet extends StatelessWidget {
  const _NoQuizzesYet();

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final colors = context.colors;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: scaled(24)),
      child: Column(
        children: [
          AppIcon(
            'help-circle-outline',
            size: scaled(28),
            color: colors.border,
          ),
          SizedBox(height: scaled(6)),
          Text(
            '아직 퀴즈 기록이 없어요',
            style: TextStyle(
              fontSize: scaled(13),
              color: colors.textMuted,
              fontWeight: FontWeight.w700,
            ),
          ),
          SizedBox(height: scaled(6)),
          Text(
            '기록에서 세션을 열어 객관식 퀴즈를 풀어보세요',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: scaled(11), color: colors.textFaint),
          ),
        ],
      ),
    );
  }
}

/// Draws the quiz line chart: grid lines at 0/50/100%, a line through each
/// day's average, and a dot on each day. Days with no quiz are skipped.
class _QuizChartPainter extends CustomPainter {
  /// One value per day (0 to 100), or null for a day with no quiz.
  final List<int?> points;
  final ThemePalette colors;
  final double labelSize;
  _QuizChartPainter({
    required this.points,
    required this.colors,
    required this.labelSize,
  });

  // Empty space around the chart, leaving room for the % labels on the left.
  static const paddingTop = 12.0;
  static const paddingBottom = 24.0;
  static const paddingLeft = 28.0;
  static const paddingRight = 8.0;

  @override
  void paint(Canvas canvas, Size size) {
    final chartWidth = size.width - paddingLeft - paddingRight;
    final chartHeight = size.height - paddingTop - paddingBottom;

    // Day number -> x position. A single point goes in the middle.
    double xForDay(int dayIndex) {
      if (points.length <= 1) return paddingLeft + chartWidth / 2;
      return paddingLeft + dayIndex / (points.length - 1) * chartWidth;
    }

    // Percent -> y position. 100% is at the top.
    double yForPercent(num percent) {
      return paddingTop + (1 - percent / 100) * chartHeight;
    }

    _drawGrid(canvas, size, yForPercent);

    final dots = <Offset>[];
    for (var dayIndex = 0; dayIndex < points.length; dayIndex++) {
      final percent = points[dayIndex];
      if (percent != null) {
        dots.add(Offset(xForDay(dayIndex), yForPercent(percent)));
      }
    }

    _drawLine(canvas, dots);
    _drawDots(canvas, dots);
  }

  void _drawGrid(
    Canvas canvas,
    Size size,
    double Function(num percent) yForPercent,
  ) {
    final gridPaint = Paint();
    gridPaint.color = colors.borderSoft;
    gridPaint.strokeWidth = 1;

    for (final percent in [0, 50, 100]) {
      final y = yForPercent(percent);
      canvas.drawLine(
        Offset(paddingLeft, y),
        Offset(size.width - paddingRight, y),
        gridPaint,
      );

      final label = TextPainter(
        text: TextSpan(
          text: '$percent%',
          style: TextStyle(
            fontSize: labelSize,
            color: colors.textFaint,
            fontWeight: FontWeight.w600,
          ),
        ),
        textDirection: TextDirection.ltr,
      );
      label.layout();
      label.paint(canvas, Offset(0, y - label.height / 2));
    }
  }

  void _drawLine(Canvas canvas, List<Offset> dots) {
    if (dots.length < 2) return;

    final path = Path();
    path.moveTo(dots.first.dx, dots.first.dy);
    for (final dot in dots.skip(1)) {
      path.lineTo(dot.dx, dot.dy);
    }

    final linePaint = Paint();
    linePaint.color = colors.primary;
    linePaint.strokeWidth = 2.5;
    linePaint.style = PaintingStyle.stroke;
    linePaint.strokeJoin = StrokeJoin.round;
    linePaint.strokeCap = StrokeCap.round;
    canvas.drawPath(path, linePaint);
  }

  void _drawDots(Canvas canvas, List<Offset> dots) {
    final fillPaint = Paint();
    fillPaint.color = colors.bg;

    final ringPaint = Paint();
    ringPaint.color = colors.primary;
    ringPaint.style = PaintingStyle.stroke;
    ringPaint.strokeWidth = 2;

    for (final dot in dots) {
      canvas.drawCircle(dot, 4, fillPaint);
      canvas.drawCircle(dot, 4, ringPaint);
    }
  }

  @override
  bool shouldRepaint(_QuizChartPainter old) =>
      old.points != points || old.colors != colors;
}
