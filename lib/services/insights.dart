// The maths behind Ghost Mode (you vs. past you), personal records, and
// Study Replay. Everything is worked out from the sessions the app already
// stores, so there is nothing extra to save or sync.
import 'package:shared_preferences/shared_preferences.dart';

import 'stats.dart';
import 'storage.dart';

// ─── Shared helpers ──────────────────────────────────────────────────────

/// Milliseconds of study that fall inside [from, to).
/// A session that only partly overlaps counts only the overlapping part.
int studiedBetween(List<Session> sessions, int from, int to) {
  if (to <= from) return 0;
  var total = 0;
  for (final session in sessions) {
    final overlapStart = session.startTime < from ? from : session.startTime;
    final overlapEnd = session.endTime > to ? to : session.endTime;
    if (overlapEnd > overlapStart) total += overlapEnd - overlapStart;
  }
  return total;
}

/// Sessions that started inside [from, to), oldest first.
List<Session> sessionsStartedIn(List<Session> sessions, int from, int to) {
  final found = sessions.where((session) {
    return session.startTime >= from && session.startTime < to;
  }).toList();
  found.sort((a, b) => a.startTime.compareTo(b.startTime));
  return found;
}

/// The session's subject. If it's empty or '기타', the learning contract's
/// subject is used instead, if there is one.
String subjectOf(Session session) {
  final subject = (session.subject ?? '').trim();
  if (subject.isNotEmpty && subject != '기타') return subject;
  final contractSubject = (session.contract?.subject ?? '').trim();
  if (contractSubject.isNotEmpty) return contractSubject;
  if (subject.isEmpty) return '기타';
  return subject;
}

const _weekdayShort = ['월', '화', '수', '목', '금', '토', '일'];

/// '월', '화', ... for the given date.
String weekdayShort(DateTime date) => _weekdayShort[date.weekday - 1];

int _totalMs(Iterable<Session> sessions) {
  var total = 0;
  for (final session in sessions) {
    total += session.durationMs;
  }
  return total;
}

/// Finds the biggest value in [msByKey]. Returns null if every value is 0.
/// When two are equal, the one that came first wins.
int? _keyWithMostMs(Map<int, int> msByKey) {
  int? bestKey;
  var bestMs = 0;
  msByKey.forEach((key, ms) {
    if (ms > bestMs) {
      bestMs = ms;
      bestKey = key;
    }
  });
  return bestKey;
}

/// The longest run of days in a row, given day start times.
int _longestRunOfDays(Iterable<int> dayStarts) {
  final sortedDays = dayStarts.toList();
  sortedDays.sort();

  var longest = 0;
  var currentRun = 0;
  int? previousDay;
  for (final day in sortedDays) {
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

// ─── Ghost Mode ──────────────────────────────────────────────────────────

enum GhostPeriod { day, week, month }

extension GhostPeriodLabel on GhostPeriod {
  String get label => switch (this) {
    GhostPeriod.day => '오늘',
    GhostPeriod.week => '이번 주',
    GhostPeriod.month => '이번 달',
  };
}

class GhostRace {
  final GhostPeriod period;
  final String youLabel;
  final String ghostLabel;

  /// You, so far.
  final int youMs;

  /// Past you, at the same point in the period.
  final int ghostByNowMs;

  /// Past you, over the whole period.
  final int ghostTotalMs;
  final int youSessions;

  /// Past you's sessions, up to the same point.
  final int ghostSessions;
  final int youContracts;
  final int youContractsDone;
  final int ghostContracts;
  final int ghostContractsDone;

  /// Running total (ms) at each chart point, up to now.
  final List<double> youCurve;

  /// Running total (ms) at each chart point, for the whole period.
  final List<double> ghostCurve;

  /// 3 to 7 labels spread under the chart.
  final List<String> axisLabels;

  /// Where "now" is in the period, from 0 (start) to 1 (end).
  final double nowFraction;

  const GhostRace({
    required this.period,
    required this.youLabel,
    required this.ghostLabel,
    required this.youMs,
    required this.ghostByNowMs,
    required this.ghostTotalMs,
    required this.youSessions,
    required this.ghostSessions,
    required this.youContracts,
    required this.youContractsDone,
    required this.ghostContracts,
    required this.ghostContractsDone,
    required this.youCurve,
    required this.ghostCurve,
    required this.axisLabels,
    required this.nowFraction,
  });

  /// How far ahead (positive) or behind (negative) you are.
  int get diffMs => youMs - ghostByNowMs;
  bool get ahead => diffMs >= 0;
  bool get ghostEmpty => ghostTotalMs == 0;
}

int _countContracts(List<Session> sessions) {
  return sessions.where((session) => session.contract != null).length;
}

int _countContractsDone(List<Session> sessions) {
  return sessions
      .where((session) => session.contract?.fulfilled ?? false)
      .length;
}

/// Races the current day/week/month against the previous one, comparing at
/// the same point in time ("by now"), like the ghost in a racing game.
/// [liveExtraMs] adds a session that is still running (focus screen).
/// [boost] makes the ghost stronger, e.g. 1.2 = 20% stronger.
GhostRace ghostRace(
  List<Session> sessions,
  GhostPeriod period, {
  DateTime? now,
  int liveExtraMs = 0,
  double boost = 1.0,
}) {
  final currentTime = now ?? DateTime.now();
  final nowMs = currentTime.millisecondsSinceEpoch;

  // Pick the two periods to compare, the labels, and how many chart points.
  int youStart;
  int youEnd;
  int ghostStart;
  int ghostEnd;
  String youLabel;
  String ghostLabel;
  List<String> axisLabels;
  int chartPoints;

  switch (period) {
    case GhostPeriod.day:
      // Today vs. the same weekday last week.
      youStart = startOfDay(nowMs);
      youEnd = addDays(youStart, 1);
      ghostStart = addDays(youStart, -7);
      ghostEnd = addDays(ghostStart, 1);
      youLabel = '오늘';
      ghostLabel = '지난주 ${weekdayShort(currentTime)}요일';
      axisLabels = ['0시', '6시', '12시', '18시', '24시'];
      chartPoints = 48;
    case GhostPeriod.week:
      // This week vs. last week.
      youStart = weekMonday(currentTime).millisecondsSinceEpoch;
      youEnd = addDays(youStart, 7);
      ghostStart = addDays(youStart, -7);
      ghostEnd = youStart;
      youLabel = '이번 주';
      ghostLabel = '지난주';
      axisLabels = ['월', '화', '수', '목', '금', '토', '일'];
      chartPoints = 28;
    case GhostPeriod.month:
      // This month vs. last month.
      final thisMonth = DateTime(currentTime.year, currentTime.month, 1);
      final lastMonth = DateTime(currentTime.year, currentTime.month - 1, 1);
      final nextMonth = DateTime(currentTime.year, currentTime.month + 1, 1);
      youStart = thisMonth.millisecondsSinceEpoch;
      youEnd = nextMonth.millisecondsSinceEpoch;
      ghostStart = lastMonth.millisecondsSinceEpoch;
      ghostEnd = youStart;
      youLabel = '${currentTime.month}월';
      ghostLabel = '${lastMonth.month}월';
      // Day 0 of next month = the last day of this month.
      final daysInMonth = DateTime(
        currentTime.year,
        currentTime.month + 1,
        0,
      ).day;
      axisLabels = ['1일', '${(daysInMonth / 2).round()}일', '$daysInMonth일'];
      chartPoints = daysInMonth;
  }

  final youLength = youEnd - youStart;
  final ghostLength = ghostEnd - ghostStart;
  final elapsed = (nowMs - youStart).clamp(0, youLength);
  final nowFraction = youLength == 0 ? 0.0 : elapsed / youLength;
  // Cut the ghost's period at the same fraction (months differ in length).
  final ghostNow = ghostStart + (ghostLength * nowFraction).round();

  final youMs = studiedBetween(sessions, youStart, nowMs) + liveExtraMs;
  final ghostByNowMs = (studiedBetween(sessions, ghostStart, ghostNow) * boost)
      .round();
  final ghostTotalMs = (studiedBetween(sessions, ghostStart, ghostEnd) * boost)
      .round();

  final youSessions = sessionsStartedIn(sessions, youStart, nowMs);
  final ghostSessions = sessionsStartedIn(sessions, ghostStart, ghostNow);

  // The two chart lines: running totals at evenly spaced points.
  final ghostCurve = <double>[];
  final youCurve = <double>[];
  for (var point = 0; point <= chartPoints; point++) {
    final fraction = point / chartPoints;
    final ghostPointEnd = ghostStart + (ghostLength * fraction).round();
    ghostCurve.add(studiedBetween(sessions, ghostStart, ghostPointEnd) * boost);
    if (fraction <= nowFraction) {
      final youPointEnd = youStart + (youLength * fraction).round();
      youCurve.add(studiedBetween(sessions, youStart, youPointEnd).toDouble());
    }
  }
  youCurve.add(youMs.toDouble()); // end the line exactly at "now"

  // A session that is still running counts as one more session.
  final liveSession = liveExtraMs > 0 ? 1 : 0;

  return GhostRace(
    period: period,
    youLabel: youLabel,
    ghostLabel: ghostLabel,
    youMs: youMs,
    ghostByNowMs: ghostByNowMs,
    ghostTotalMs: ghostTotalMs,
    youSessions: youSessions.length + liveSession,
    ghostSessions: ghostSessions.length,
    youContracts: _countContracts(youSessions),
    youContractsDone: _countContractsDone(youSessions),
    ghostContracts: _countContracts(ghostSessions),
    ghostContractsDone: _countContractsDone(ghostSessions),
    youCurve: youCurve,
    ghostCurve: ghostCurve,
    axisLabels: axisLabels,
    nowFraction: nowFraction,
  );
}

/// Personal challenge: race a ghost that is X% stronger than past you.
const _challengeKey = 'monotask_ghost_challenge_pct';
const challengeOptions = [0, 10, 20, 30];

Future<int> readGhostChallenge() async {
  final prefs = await SharedPreferences.getInstance();
  final savedPercent = prefs.getInt(_challengeKey) ?? 0;
  if (challengeOptions.contains(savedPercent)) return savedPercent;
  return 0;
}

Future<void> writeGhostChallenge(int percent) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setInt(_challengeKey, percent);
}

/// Quick ghost check for the focus screen while a session is running.
/// Returns (you so far today including the live session,
///          past you by this time on the same weekday last week).
(int, int) ghostDayNow(
  List<Session> sessions,
  int liveExtraMs, {
  DateTime? now,
}) {
  final nowMs = (now ?? DateTime.now()).millisecondsSinceEpoch;
  final todayStart = startOfDay(nowMs);
  final ghostDayStart = addDays(todayStart, -7);
  final timeIntoDay = nowMs - todayStart;
  final youMs = studiedBetween(sessions, todayStart, nowMs) + liveExtraMs;
  final ghostMs = studiedBetween(
    sessions,
    ghostDayStart,
    ghostDayStart + timeIntoDay,
  );
  return (youMs, ghostMs);
}

// ─── Personal records ────────────────────────────────────────────────────

class PersonalRecords {
  final int bestDayMs;
  final DateTime? bestDay;
  final int bestWeekMs;

  /// The Monday of the best week.
  final DateTime? bestWeek;
  final int longestSessionMs;
  final Session? longestSession;
  final int longestStreak;
  final int currentStreak;
  final int todayMs;
  final int thisWeekMs;
  const PersonalRecords({
    required this.bestDayMs,
    required this.bestDay,
    required this.bestWeekMs,
    required this.bestWeek,
    required this.longestSessionMs,
    required this.longestSession,
    required this.longestStreak,
    required this.currentStreak,
    required this.todayMs,
    required this.thisWeekMs,
  });
}

DateTime? _dateOrNull(int? ms) {
  if (ms == null) return null;
  return DateTime.fromMillisecondsSinceEpoch(ms);
}

PersonalRecords personalRecords(List<Session> sessions, {DateTime? now}) {
  final currentTime = now ?? DateTime.now();
  final msByDay = dailyTotals(sessions);

  final msByWeek = <int, int>{}; // key = that week's Monday
  for (final session in sessions) {
    final monday = weekMonday(session.start).millisecondsSinceEpoch;
    msByWeek[monday] = (msByWeek[monday] ?? 0) + session.durationMs;
  }

  Session? longest;
  for (final session in sessions) {
    if (longest == null || session.durationMs > longest.durationMs) {
      longest = session;
    }
  }

  final bestDayKey = _keyWithMostMs(msByDay);
  final bestWeekKey = _keyWithMostMs(msByWeek);
  final todayKey = startOfDay(currentTime.millisecondsSinceEpoch);
  final thisWeekKey = weekMonday(currentTime).millisecondsSinceEpoch;

  return PersonalRecords(
    bestDayMs: bestDayKey == null ? 0 : msByDay[bestDayKey]!,
    bestDay: _dateOrNull(bestDayKey),
    bestWeekMs: bestWeekKey == null ? 0 : msByWeek[bestWeekKey]!,
    bestWeek: _dateOrNull(bestWeekKey),
    longestSessionMs: longest?.durationMs ?? 0,
    longestSession: longest,
    longestStreak: _longestRunOfDays(msByDay.keys),
    currentStreak: streakFrom(msByDay),
    todayMs: msByDay[todayKey] ?? 0,
    thisWeekMs: msByWeek[thisWeekKey] ?? 0,
  );
}

// ─── Study Replay ────────────────────────────────────────────────────────

enum ReplayPeriod { day, week, month, year }

extension ReplayPeriodLabel on ReplayPeriod {
  String get label => switch (this) {
    ReplayPeriod.day => '하루',
    ReplayPeriod.week => '주간',
    ReplayPeriod.month => '월간',
    ReplayPeriod.year => '연간',
  };
}

/// The [from, to) window of [period] that is [offset] steps before now.
/// For example: week, offset 1 = last week, Monday to the next Monday.
(DateTime, DateTime) replayWindow(
  ReplayPeriod period,
  int offset, {
  DateTime? now,
}) {
  final currentTime = now ?? DateTime.now();
  switch (period) {
    case ReplayPeriod.day:
      final day = DateTime(
        currentTime.year,
        currentTime.month,
        currentTime.day - offset,
      );
      return (day, DateTime(day.year, day.month, day.day + 1));
    case ReplayPeriod.week:
      final thisMonday = weekMonday(currentTime);
      final monday = DateTime(
        thisMonday.year,
        thisMonday.month,
        thisMonday.day - 7 * offset,
      );
      return (monday, DateTime(monday.year, monday.month, monday.day + 7));
    case ReplayPeriod.month:
      final firstDay = DateTime(
        currentTime.year,
        currentTime.month - offset,
        1,
      );
      return (firstDay, DateTime(firstDay.year, firstDay.month + 1, 1));
    case ReplayPeriod.year:
      final firstDay = DateTime(currentTime.year - offset, 1, 1);
      return (firstDay, DateTime(firstDay.year + 1, 1, 1));
  }
}

String replayTitle(ReplayPeriod period, int offset, DateTime from) {
  switch (period) {
    case ReplayPeriod.day:
      if (offset == 0) return '오늘';
      if (offset == 1) return '어제';
      return '${from.month}월 ${from.day}일 (${weekdayShort(from)})';
    case ReplayPeriod.week:
      if (offset == 0) return '이번 주';
      if (offset == 1) return '지난주';
      final sunday = DateTime(from.year, from.month, from.day + 6);
      return '${from.month}.${from.day} – ${sunday.month}.${sunday.day}';
    case ReplayPeriod.month:
      if (offset == 0) return '이번 달';
      return '${from.year}년 ${from.month}월';
    case ReplayPeriod.year:
      return '${from.year}년';
  }
}

class Milestone {
  final String icon;
  final String title;
  final String detail;
  final DateTime at;
  const Milestone(this.icon, this.title, this.detail, this.at);
}

/// How long you studied one subject.
class SubjectTime {
  final String subject;
  final int ms;
  const SubjectTime(this.subject, this.ms);
}

class StudyRecap {
  final DateTime from;
  final DateTime to;

  /// Oldest first.
  final List<Session> sessions;
  final int totalMs;
  final int activeDays;

  /// Biggest first.
  final List<SubjectTime> subjects;
  final DateTime? bestDay;
  final int bestDayMs;
  final Session? longest;

  /// The hour of the day (0-23) with the most study.
  final int? goldenHour;

  /// 24 values: ms studied in each hour of the day.
  final List<int> hourly;

  /// ms per day (week/month view) or per month (year view).
  final List<int> buckets;
  final int contracts;
  final int contractsDone;
  final int avgFulfillment;
  final List<Milestone> milestones;

  /// Total for the period just before, for comparison.
  final int previousTotalMs;

  const StudyRecap({
    required this.from,
    required this.to,
    required this.sessions,
    required this.totalMs,
    required this.activeDays,
    required this.subjects,
    required this.bestDay,
    required this.bestDayMs,
    required this.longest,
    required this.goldenHour,
    required this.hourly,
    required this.buckets,
    required this.contracts,
    required this.contractsDone,
    required this.avgFulfillment,
    required this.milestones,
    required this.previousTotalMs,
  });

  bool get isEmpty => sessions.isEmpty;
}

/// Adds [session] to [msByHour], split over each hour it covered.
/// For example, 9:40 to 10:20 adds 20 minutes to 9 and 20 minutes to 10.
void _addToHours(Session session, List<int> msByHour) {
  var position = session.startTime;
  while (position < session.endTime) {
    final time = DateTime.fromMillisecondsSinceEpoch(position);
    final nextHourStart = DateTime(
      time.year,
      time.month,
      time.day,
      time.hour + 1,
    ).millisecondsSinceEpoch;
    final pieceEnd = nextHourStart < session.endTime
        ? nextHourStart
        : session.endTime;
    msByHour[time.hour] += pieceEnd - position;
    position = pieceEnd;
  }
}

StudyRecap studyRecap(
  List<Session> allSessions,
  ReplayPeriod period,
  int offset, {
  DateTime? now,
}) {
  final (from, to) = replayWindow(period, offset, now: now);
  final (previousFrom, previousTo) = replayWindow(period, offset + 1, now: now);
  final fromMs = from.millisecondsSinceEpoch;
  final toMs = to.millisecondsSinceEpoch;
  final sessions = sessionsStartedIn(allSessions, fromMs, toMs);

  final msByDay = dailyTotals(sessions);
  final bestDayKey = _keyWithMostMs(msByDay);

  // Subjects, hours of the day, and the longest session.
  final msBySubject = <String, int>{};
  final msByHour = List<int>.filled(24, 0);
  Session? longest;
  for (final session in sessions) {
    final subject = subjectOf(session);
    msBySubject[subject] = (msBySubject[subject] ?? 0) + session.durationMs;
    _addToHours(session, msByHour);
    if (longest == null || session.durationMs > longest.durationMs) {
      longest = session;
    }
  }
  final subjects = <SubjectTime>[];
  msBySubject.forEach((subject, ms) => subjects.add(SubjectTime(subject, ms)));
  subjects.sort((a, b) => b.ms.compareTo(a.ms));

  int? goldenHour;
  for (var hour = 0; hour < 24; hour++) {
    if (msByHour[hour] == 0) continue;
    if (goldenHour == null || msByHour[hour] > msByHour[goldenHour]) {
      goldenHour = hour;
    }
  }

  // Bars for the chart: one per month for a year, one per day otherwise.
  // (The day view has no bars.)
  final buckets = <int>[];
  if (period == ReplayPeriod.year) {
    for (var monthIndex = 0; monthIndex < 12; monthIndex++) {
      final monthStart = DateTime(from.year, monthIndex + 1, 1);
      final monthEnd = DateTime(from.year, monthIndex + 2, 1);
      final inMonth = sessions.where((session) {
        return session.startTime >= monthStart.millisecondsSinceEpoch &&
            session.startTime < monthEnd.millisecondsSinceEpoch;
      });
      buckets.add(_totalMs(inMonth));
    }
  } else if (period != ReplayPeriod.day) {
    var day = fromMs;
    while (day < toMs) {
      buckets.add(msByDay[day] ?? 0);
      day = addDays(day, 1);
    }
  }

  // Learning contracts.
  final withContract = sessions.where((s) => s.contract != null).toList();
  final contractsDone = withContract.where((s) => s.contract!.fulfilled);
  final evaluated = withContract.where((s) => s.contract!.evaluated).toList();
  var averageFulfillment = 0;
  if (evaluated.isNotEmpty) {
    var fulfillmentSum = 0;
    for (final session in evaluated) {
      fulfillmentSum += session.contract!.fulfillment!;
    }
    averageFulfillment = (fulfillmentSum / evaluated.length).round();
  }

  final previousSessions = sessionsStartedIn(
    allSessions,
    previousFrom.millisecondsSinceEpoch,
    previousTo.millisecondsSinceEpoch,
  );

  return StudyRecap(
    from: from,
    to: to,
    sessions: sessions,
    totalMs: _totalMs(sessions),
    activeDays: msByDay.length,
    subjects: subjects,
    bestDay: _dateOrNull(bestDayKey),
    bestDayMs: bestDayKey == null ? 0 : msByDay[bestDayKey]!,
    longest: longest,
    goldenHour: goldenHour,
    hourly: msByHour,
    buckets: buckets,
    contracts: withContract.length,
    contractsDone: contractsDone.length,
    avgFulfillment: averageFulfillment,
    milestones: milestonesIn(allSessions, fromMs, toMs),
    previousTotalMs: _totalMs(previousSessions),
  );
}

// Milestone targets.
const _hourMarks = [1, 5, 10, 25, 50, 100, 200, 300, 500, 1000];
const _sessionMarks = [1, 10, 25, 50, 100, 200, 500, 1000];
const _streakMarks = [3, 7, 14, 30, 50, 100];

/// Milestones whose moment fell inside [from, to): total hours, session
/// counts, study streaks, and the first kept learning contract.
///
/// It replays every session from the very first one, so it knows exactly
/// which session crossed each mark.
List<Milestone> milestonesIn(List<Session> allSessions, int from, int to) {
  final oldestFirst = [...allSessions];
  oldestFirst.sort((a, b) => a.startTime.compareTo(b.startTime));

  final milestones = <Milestone>[];
  var totalMs = 0;
  var sessionCount = 0;
  var nextHourMark = 0; // index into _hourMarks
  var nextSessionMark = 0; // index into _sessionMarks
  var nextStreakMark = 0; // index into _streakMarks
  var streakDays = 0;
  int? lastStudyDay;
  var firstContractDone = false;

  for (final session in oldestFirst) {
    final at = session.start;
    final isInside = session.startTime >= from && session.startTime < to;
    totalMs += session.durationMs;
    sessionCount++;

    // Total hours
    while (nextHourMark < _hourMarks.length &&
        totalMs >= _hourMarks[nextHourMark] * 3600000) {
      if (isInside) {
        milestones.add(
          Milestone(
            'time',
            '누적 ${_hourMarks[nextHourMark]}시간 돌파',
            '지금까지 쌓은 집중 시간',
            at,
          ),
        );
      }
      nextHourMark++;
    }

    // Number of sessions
    while (nextSessionMark < _sessionMarks.length &&
        sessionCount >= _sessionMarks[nextSessionMark]) {
      if (isInside) {
        final mark = _sessionMarks[nextSessionMark];
        if (mark == 1) {
          milestones.add(Milestone('flag', '첫 집중 세션', '모든 건 여기서 시작됐어요', at));
        } else {
          milestones.add(Milestone('flag', '$mark번째 세션', '꾸준함이 쌓이고 있어요', at));
        }
      }
      nextSessionMark++;
    }

    // Days in a row (only checked on the first session of each day)
    final day = startOfDay(session.startTime);
    if (day != lastStudyDay) {
      final continuesStreak =
          lastStudyDay != null && addDays(lastStudyDay, 1) == day;
      streakDays = continuesStreak ? streakDays + 1 : 1;
      lastStudyDay = day;
      // After a broken streak, a mark only counts again once it is beaten.
      while (nextStreakMark < _streakMarks.length &&
          streakDays >= _streakMarks[nextStreakMark]) {
        if (isInside) {
          milestones.add(
            Milestone(
              'flame',
              '${_streakMarks[nextStreakMark]}일 연속 공부',
              '하루도 빠짐없이 해냈어요',
              at,
            ),
          );
        }
        nextStreakMark++;
      }
    }

    // First kept learning contract
    if (!firstContractDone && (session.contract?.fulfilled ?? false)) {
      firstContractDone = true;
      if (isInside) {
        milestones.add(
          Milestone('contract', '첫 학습 계약 달성', session.contract!.objective, at),
        );
      }
    }
  }
  return milestones;
}

/// Recent different subjects, newest first (for the quick-pick chips).
List<String> recentSubjects(List<Session> sessions, {int max = 6}) {
  final newestFirst = [...sessions];
  newestFirst.sort((a, b) => b.startTime.compareTo(a.startTime));

  final subjects = <String>[];
  for (final session in newestFirst) {
    final subject = subjectOf(session);
    if (subject == '기타' || subjects.contains(subject)) continue;
    subjects.add(subject);
    if (subjects.length >= max) break;
  }
  return subjects;
}
