// 하루 기록: opened by tapping a date on the 통계 calendar. A date dial at the
// top (the yellow date is always the one in the middle, and it's the day the
// page shows), that day's total against the daily goal, then each focus
// session as a colour block on a timeline.
import 'package:flutter/material.dart';

import '../services/stats.dart';
import '../services/storage.dart';
import '../services/user_profile.dart';
import '../theme/themes.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import '../widgets/home_parts.dart';
import 'history_screen.dart';

Future<void> openDayScreen(BuildContext context, DateTime day) => Navigator.of(
  context,
  rootNavigator: true,
).push(MaterialPageRoute(builder: (_) => DayScreen(initialDay: day)));

class DayScreen extends StatefulWidget {
  final DateTime initialDay;
  const DayScreen({super.key, required this.initialDay});

  @override
  State<DayScreen> createState() => _DayScreenState();
}

class _DayScreenState extends State<DayScreen> {
  // The dial runs from a year before the first visible day up to today.
  static const _span = 400;
  late final DateTime _today = _dateOnly(DateTime.now());
  late final DateTime _first = DateTime(
    _today.year,
    _today.month,
    _today.day - _span,
  );
  late int _index = _indexOf(_dateOnly(widget.initialDay));
  late final PageController _dial = PageController(
    initialPage: _index,
    viewportFraction: 0.19,
  );

  List<Session> _sessions = [];
  bool _loading = true;

  static DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);
  DateTime _dayAt(int i) => DateTime(_first.year, _first.month, _first.day + i);
  // Count calendar days in UTC so daylight-saving shifts can't skew it.
  int _indexOf(DateTime d) => DateTime.utc(
    d.year,
    d.month,
    d.day,
  ).difference(DateTime.utc(_first.year, _first.month, _first.day)).inDays;
  late final int _todayIndex = _indexOf(_today);
  // A few future days after today keep today centred; they can't be picked.
  int get _count => _todayIndex + 4;

  @override
  void initState() {
    super.initState();
    _index = _index.clamp(0, _todayIndex);
    _load();
  }

  @override
  void dispose() {
    _dial.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final list = await getSessions();
    if (!mounted) return;
    setState(() {
      _sessions = list;
      _loading = false;
    });
  }

  void _select(int i) {
    _dial.animateToPage(
      i,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final day = _dayAt(_index);
    final key = day.millisecondsSinceEpoch;
    final daily = dailyTotals(_sessions);
    final list = _sessions.where((s) => startOfDay(s.startTime) == key).toList()
      ..sort((a, b) => a.startTime.compareTo(b.startTime));
    final total = daily[key] ?? 0;

    return Scaffold(
      backgroundColor: colors.bg,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(Icons.arrow_back_rounded, color: colors.text),
                  ),
                  Expanded(
                    child: Text(
                      '하루 기록',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: colors.text,
                      ),
                    ),
                  ),
                  const SizedBox(width: 48),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '${day.year}년 ${day.month}월',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.6,
                color: colors.text,
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              height: 104,
              child: PageView.builder(
                controller: _dial,
                itemCount: _count,
                onPageChanged: (i) {
                  if (i > _todayIndex) {
                    _select(_todayIndex);
                    return;
                  }
                  setState(() => _index = i);
                },
                // Dial: each date sits on an arc. The further it is from the
                // centre, the lower it drops, the more it tilts outward and
                // the smaller and fainter it gets. Follows the drag live.
                itemBuilder: (_, i) => AnimatedBuilder(
                  animation: _dial,
                  builder: (_, child) {
                    final page =
                        _dial.hasClients && _dial.position.haveDimensions
                        ? (_dial.page ?? _index.toDouble())
                        : _index.toDouble();
                    final offsetFromCenter = (i - page).clamp(-3.0, 3.0);
                    final distanceFromCenter = offsetFromCenter.abs();
                    return Align(
                      alignment: Alignment.topCenter,
                      child: Transform.translate(
                        offset: Offset(
                          0,
                          2 + 2.5 * offsetFromCenter * offsetFromCenter,
                        ),
                        child: Transform.rotate(
                          angle: offsetFromCenter * 0.06,
                          child: Transform.scale(
                            scale: 1 - 0.03 * distanceFromCenter,
                            child: Opacity(
                              opacity:
                                  (1 - 0.1 * distanceFromCenter).clamp(
                                    0.0,
                                    1.0,
                                  ) *
                                  (i > _todayIndex ? 0.35 : 1),
                              child: child,
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                  child: _DialDay(
                    day: _dayAt(i),
                    selected: i == _index,
                    studied: (daily[_dayAt(i).millisecondsSinceEpoch] ?? 0) > 0,
                    onTap: () => _select(i > _todayIndex ? _todayIndex : i),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
                children: [
                  _DaySummary(total: total, count: list.length),
                  const SizedBox(height: 18),
                  if (list.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(28),
                      decoration: BoxDecoration(
                        color: colors.surface,
                        borderRadius: BorderRadius.circular(kSharp),
                      ),
                      child: Text(
                        _loading ? '불러오는 중...' : '이날은 공부 기록이 없어요',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: colors.textFaint,
                        ),
                      ),
                    )
                  else
                    for (var i = 0; i < list.length; i++) ...[
                      if (i > 0)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(64, 14, 0, 14),
                          child: CustomPaint(
                            size: const Size(double.infinity, 2),
                            painter: DashedLine(color: colors.surfaceAlt),
                          ),
                        ),
                      _SessionBlock(
                        session: list[i],
                        index: i,
                        longest:
                            list.length > 1 &&
                            list[i].durationMs ==
                                list
                                    .map((s) => s.durationMs)
                                    .reduce((a, b) => a > b ? a : b),
                        onTap: () async {
                          await openSessionDetail(context, list[i], _load);
                          _load();
                        },
                      ),
                    ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DialDay extends StatelessWidget {
  final DateTime day;
  final bool selected, studied;
  final VoidCallback onTap;
  const _DialDay({
    required this.day,
    required this.selected,
    required this.studied,
    required this.onTap,
  });

  static const _wd = ['월', '화', '수', '목', '금', '토', '일'];

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final foreground = selected ? colors.onSecondary : colors.text;
    return Tap(
      onTap: onTap,
      child: SizedBox(
        height: 88,
        child: Center(
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
            width: selected ? 62 : 54,
            height: selected ? 88 : 74,
            decoration: BoxDecoration(
              color: selected ? colors.secondary : colors.surface,
              borderRadius: BorderRadius.circular(kSharp),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  '${day.day}',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: foreground,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _wd[day.weekday - 1],
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: selected ? foreground : colors.textFaint,
                  ),
                ),
                const SizedBox(height: 4),
                Container(
                  width: 5,
                  height: 5,
                  decoration: BoxDecoration(
                    color: studied && !selected
                        ? colors.primary
                        : Colors.transparent,
                    shape: BoxShape.circle,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DaySummary extends StatelessWidget {
  final int total, count;
  const _DaySummary({required this.total, required this.count});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final goal = dailyGoalMs.value;
    final met = total >= goal;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: colors.ink,
        borderRadius: BorderRadius.circular(kSharp),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '이날 집중',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Colors.white.withValues(alpha: 0.65),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  formatMs(total),
                  style: const TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.8,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: met ? colors.secondary : Colors.white12,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  met ? '목표 ${goalLabel(goal)} 달성' : '목표 ${goalLabel(goal)}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: met ? colors.onSecondary : Colors.white,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '세션 $count개',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Colors.white.withValues(alpha: 0.65),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SessionBlock extends StatelessWidget {
  final Session session;
  final int index;
  final bool longest;
  final VoidCallback onTap;
  const _SessionBlock({
    required this.session,
    required this.index,
    required this.longest,
    required this.onTap,
  });

  static String _hm(int ms) {
    final date = DateTime.fromMillisecondsSinceEpoch(ms);
    return '${date.hour}:${date.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final s = session;
    final contract = s.contract;
    final fulfil = contract?.fulfillment;
    final hasNote = s.noteText?.trim().isNotEmpty ?? false;

    // Card colour rotates through the blue family; text follows.
    final (bg, fg, iconFill, iconColor) = switch (index % 3) {
      0 => (colors.primary, Colors.white, colors.ink, colors.secondary),
      1 => (colors.tintStrong, colors.ink, colors.ink, Colors.white),
      _ => (colors.ink, Colors.white, colors.secondary, colors.ink),
    };

    final tab = fulfil != null && fulfil >= 100
        ? '목표 달성'
        : longest
        ? '가장 긴 집중'
        : hasNote
        ? '노트 있음'
        : '집중 세션';
    final title = (s.subject?.trim().isNotEmpty ?? false)
        ? s.subject!.trim()
        : '공부 세션';
    final sub = (contract?.objective.trim().isNotEmpty ?? false)
        ? contract!.objective.trim()
        : hasNote
        ? s.noteText!.trim().split('\n').first
        : '메모 없음';

    return Tap(
      onTap: onTap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 52,
            height: 112,
            child: Padding(
              padding: const EdgeInsets.only(top: 34, bottom: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _time(_hm(s.startTime), colors),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(left: 14),
                      child: VerticalDivider(
                        width: 2,
                        thickness: 2,
                        color: colors.surfaceAlt,
                      ),
                    ),
                  ),
                  _time(_hm(s.endTime), colors),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      height: 28,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: bg,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(kSharp),
                        ),
                      ),
                      child: Text(
                        tab,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: index % 3 == 2 ? colors.secondary : fg,
                        ),
                      ),
                    ),
                    const Spacer(),
                    if (fulfil != null) ...[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(3),
                        child: SizedBox(
                          width: 56,
                          height: 5,
                          child: LinearProgressIndicator(
                            value: (fulfil / 100).clamp(0.0, 1.0),
                            backgroundColor: colors.surfaceAlt,
                            color: colors.primary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '$fulfil%',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: colors.textFaint,
                        ),
                      ),
                    ],
                  ],
                ),
                Container(
                  height: 84,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: const BorderRadius.only(
                      topRight: Radius.circular(kSharp),
                      bottomLeft: Radius.circular(kSharp),
                      bottomRight: Radius.circular(kSharp),
                    ),
                  ),
                  child: Row(
                    children: [
                      DiamondIcon(
                        Icons.checklist_rounded,
                        fill: iconFill,
                        tile: iconColor,
                        iconColor: iconFill,
                        size: 54,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.3,
                                color: fg,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              sub,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: fg.withValues(alpha: 0.7),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        formatMs(s.durationMs),
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: fg,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _time(String t, ThemePalette c) => Text(
    t,
    style: TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.w700,
      color: c.textFaint,
    ),
  );
}
