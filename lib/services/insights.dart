// Phase 2 maths: Ghost Mode (you vs past you), personal records, and the
// Study Replay timelines/recaps. Everything is derived from the sessions the
// app already stores, so there is nothing extra to sync.
import 'package:shared_preferences/shared_preferences.dart';

import 'stats.dart';
import 'storage.dart';

// ─── Shared helpers ──────────────────────────────────────────────────────

/// Milliseconds of study that fall inside [from, to).
int studiedBetween(List<Session> sessions, int from, int to) {
  if (to <= from) return 0;
  var total = 0;
  for (final s in sessions) {
    final a = s.startTime < from ? from : s.startTime;
    final b = s.endTime > to ? to : s.endTime;
    if (b > a) total += b - a;
  }
  return total;
}

List<Session> sessionsStartedIn(List<Session> sessions, int from, int to) =>
    sessions.where((s) => s.startTime >= from && s.startTime < to).toList()
      ..sort((a, b) => a.startTime.compareTo(b.startTime));

String subjectOf(Session s) {
  final sub = (s.subject ?? '').trim();
  if (sub.isNotEmpty && sub != '기타') return sub;
  final c = (s.contract?.subject ?? '').trim();
  if (c.isNotEmpty) return c;
  return sub.isEmpty ? '기타' : sub;
}

const _weekdayShort = ['월', '화', '수', '목', '금', '토', '일'];
String weekdayShort(DateTime d) => _weekdayShort[d.weekday - 1];

// ─── Ghost Mode ──────────────────────────────────────────────────────────

enum GhostPeriod { day, week, month }

extension GhostPeriodX on GhostPeriod {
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
  final int youMs; // you, so far
  final int ghostByNowMs; // past you at the same point in the period
  final int ghostTotalMs; // past you over the whole period
  final int youSessions;
  final int ghostSessions; // by the same point
  final int youContracts;
  final int youContractsDone;
  final int ghostContracts;
  final int ghostContractsDone;
  final List<double> youCurve; // cumulative ms, up to "now"
  final List<double> ghostCurve; // cumulative ms, whole period
  final List<String> axisLabels; // 3-5 labels spread under the chart
  final double nowFraction; // where now sits in the period (0..1)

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

  int get diffMs => youMs - ghostByNowMs;
  bool get ahead => diffMs >= 0;
  bool get ghostEmpty => ghostTotalMs == 0;
}

/// Races the current day/week/month against the previous one, comparing at
/// the same point in time ("by now"), the way a racing game's ghost does.
/// [liveExtraMs] adds a session that is still running (focus screen).
GhostRace ghostRace(
  List<Session> sessions,
  GhostPeriod period, {
  DateTime? now,
  int liveExtraMs = 0,
  double boost = 1.0,
}) {
  final n = now ?? DateTime.now();
  final nowMs = n.millisecondsSinceEpoch;
  late int youStart, youEnd, ghostStart, ghostEnd;
  late String youLabel, ghostLabel;
  late List<String> axis;
  late int points;

  switch (period) {
    case GhostPeriod.day:
      youStart = startOfDay(nowMs);
      youEnd = addDays(youStart, 1);
      ghostStart = addDays(youStart, -7);
      ghostEnd = addDays(ghostStart, 1);
      youLabel = '오늘';
      ghostLabel = '지난주 ${weekdayShort(n)}요일';
      axis = ['0시', '6시', '12시', '18시', '24시'];
      points = 48;
    case GhostPeriod.week:
      youStart = weekMonday(n).millisecondsSinceEpoch;
      youEnd = addDays(youStart, 7);
      ghostStart = addDays(youStart, -7);
      ghostEnd = youStart;
      youLabel = '이번 주';
      ghostLabel = '지난주';
      axis = ['월', '화', '수', '목', '금', '토', '일'];
      points = 28;
    case GhostPeriod.month:
      final first = DateTime(n.year, n.month, 1);
      final prev = DateTime(n.year, n.month - 1, 1);
      youStart = first.millisecondsSinceEpoch;
      youEnd = DateTime(n.year, n.month + 1, 1).millisecondsSinceEpoch;
      ghostStart = prev.millisecondsSinceEpoch;
      ghostEnd = youStart;
      youLabel = '${n.month}월';
      ghostLabel = '${prev.month}월';
      final days = DateTime(n.year, n.month + 1, 0).day;
      axis = ['1일', '${(days / 2).round()}일', '$days일'];
      points = days;
  }

  final youLen = youEnd - youStart;
  final ghostLen = ghostEnd - ghostStart;
  final elapsed = (nowMs - youStart).clamp(0, youLen);
  final frac = youLen == 0 ? 0.0 : elapsed / youLen;
  // Same fraction of the ghost's period (months differ in length).
  final ghostCut = ghostStart + (ghostLen * frac).round();

  final youMs = studiedBetween(sessions, youStart, nowMs) + liveExtraMs;
  final ghostByNow = (studiedBetween(sessions, ghostStart, ghostCut) * boost).round();
  final ghostTotal = (studiedBetween(sessions, ghostStart, ghostEnd) * boost).round();

  final youList = sessionsStartedIn(sessions, youStart, nowMs);
  final ghostList = sessionsStartedIn(sessions, ghostStart, ghostCut);
  int contracts(List<Session> l) => l.where((s) => s.contract != null).length;
  int done(List<Session> l) => l.where((s) => s.contract?.fulfilled ?? false).length;

  final ghostCurve = <double>[];
  final youCurve = <double>[];
  for (var i = 0; i <= points; i++) {
    final f = i / points;
    ghostCurve.add(studiedBetween(sessions, ghostStart, ghostStart + (ghostLen * f).round()) * boost);
    if (f <= frac) {
      youCurve.add(studiedBetween(sessions, youStart, youStart + (youLen * f).round()).toDouble());
    }
  }
  youCurve.add(youMs.toDouble()); // end the line exactly at "now"

  return GhostRace(
    period: period,
    youLabel: youLabel,
    ghostLabel: ghostLabel,
    youMs: youMs,
    ghostByNowMs: ghostByNow,
    ghostTotalMs: ghostTotal,
    youSessions: youList.length + (liveExtraMs > 0 ? 1 : 0),
    ghostSessions: ghostList.length,
    youContracts: contracts(youList),
    youContractsDone: done(youList),
    ghostContracts: contracts(ghostList),
    ghostContractsDone: done(ghostList),
    youCurve: youCurve,
    ghostCurve: ghostCurve,
    axisLabels: axis,
    nowFraction: frac,
  );
}

/// Personal challenge: race a ghost that is X% stronger than past you.
const _challengeKey = 'monotask_ghost_challenge_pct';
const challengeOptions = [0, 10, 20, 30];

Future<int> readGhostChallenge() async {
  final prefs = await SharedPreferences.getInstance();
  final v = prefs.getInt(_challengeKey) ?? 0;
  return challengeOptions.contains(v) ? v : 0;
}

Future<void> writeGhostChallenge(int pct) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setInt(_challengeKey, pct);
}

// ─── Personal records ────────────────────────────────────────────────────

class PersonalRecords {
  final int bestDayMs;
  final DateTime? bestDay;
  final int bestWeekMs;
  final DateTime? bestWeek; // Monday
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

PersonalRecords personalRecords(List<Session> sessions, {DateTime? now}) {
  final n = now ?? DateTime.now();
  final daily = dailyTotals(sessions);
  var bestDayMs = 0;
  int? bestDayKey;
  daily.forEach((k, v) {
    if (v > bestDayMs) {
      bestDayMs = v;
      bestDayKey = k;
    }
  });

  final weekly = <int, int>{};
  for (final s in sessions) {
    final k = weekMonday(s.start).millisecondsSinceEpoch;
    weekly[k] = (weekly[k] ?? 0) + s.durationMs;
  }
  var bestWeekMs = 0;
  int? bestWeekKey;
  weekly.forEach((k, v) {
    if (v > bestWeekMs) {
      bestWeekMs = v;
      bestWeekKey = k;
    }
  });

  Session? longest;
  for (final s in sessions) {
    if (longest == null || s.durationMs > longest.durationMs) longest = s;
  }

  final days = daily.keys.toList()..sort();
  var best = 0, run = 0;
  int? prev;
  for (final d in days) {
    run = (prev != null && addDays(prev, 1) == d) ? run + 1 : 1;
    if (run > best) best = run;
    prev = d;
  }

  final todayKey = startOfDay(n.millisecondsSinceEpoch);
  final weekKey = weekMonday(n).millisecondsSinceEpoch;
  return PersonalRecords(
    bestDayMs: bestDayMs,
    bestDay: bestDayKey == null ? null : DateTime.fromMillisecondsSinceEpoch(bestDayKey!),
    bestWeekMs: bestWeekMs,
    bestWeek: bestWeekKey == null ? null : DateTime.fromMillisecondsSinceEpoch(bestWeekKey!),
    longestSessionMs: longest?.durationMs ?? 0,
    longestSession: longest,
    longestStreak: best,
    currentStreak: streakFrom(daily),
    todayMs: daily[todayKey] ?? 0,
    thisWeekMs: weekly[weekKey] ?? 0,
  );
}

// ─── Study Replay ────────────────────────────────────────────────────────

enum ReplayPeriod { day, week, month, year }

extension ReplayPeriodX on ReplayPeriod {
  String get label => switch (this) {
    ReplayPeriod.day => '하루',
    ReplayPeriod.week => '주간',
    ReplayPeriod.month => '월간',
    ReplayPeriod.year => '연간',
  };
}

/// The [from, to) window of [period] that is [offset] steps before now.
(DateTime, DateTime) replayWindow(ReplayPeriod period, int offset, {DateTime? now}) {
  final n = now ?? DateTime.now();
  switch (period) {
    case ReplayPeriod.day:
      final d = DateTime(n.year, n.month, n.day - offset);
      return (d, DateTime(d.year, d.month, d.day + 1));
    case ReplayPeriod.week:
      final m = weekMonday(n);
      final s = DateTime(m.year, m.month, m.day - 7 * offset);
      return (s, DateTime(s.year, s.month, s.day + 7));
    case ReplayPeriod.month:
      final s = DateTime(n.year, n.month - offset, 1);
      return (s, DateTime(s.year, s.month + 1, 1));
    case ReplayPeriod.year:
      final s = DateTime(n.year - offset, 1, 1);
      return (s, DateTime(s.year + 1, 1, 1));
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
      final end = DateTime(from.year, from.month, from.day + 6);
      return '${from.month}.${from.day} – ${end.month}.${end.day}';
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

class StudyRecap {
  final DateTime from;
  final DateTime to;
  final List<Session> sessions; // chronological
  final int totalMs;
  final int activeDays;
  final List<(String, int)> subjects; // by time, desc
  final DateTime? bestDay;
  final int bestDayMs;
  final Session? longest;
  final int? goldenHour; // hour of day with the most study
  final List<int> hourly; // 24 buckets, ms
  final List<int> buckets; // per day (week/month) or per month (year)
  final int contracts;
  final int contractsDone;
  final int avgFulfillment;
  final List<Milestone> milestones;
  final int previousTotalMs; // same-length window just before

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

StudyRecap studyRecap(List<Session> all, ReplayPeriod period, int offset, {DateTime? now}) {
  final (from, to) = replayWindow(period, offset, now: now);
  final (pFrom, pTo) = replayWindow(period, offset + 1, now: now);
  final f = from.millisecondsSinceEpoch, t = to.millisecondsSinceEpoch;
  final list = sessionsStartedIn(all, f, t);

  final daily = dailyTotals(list);
  var bestDayMs = 0;
  int? bestKey;
  daily.forEach((k, v) {
    if (v > bestDayMs) {
      bestDayMs = v;
      bestKey = k;
    }
  });

  final bySubject = <String, int>{};
  final hourly = List<int>.filled(24, 0);
  Session? longest;
  var total = 0;
  for (final s in list) {
    total += s.durationMs;
    final sub = subjectOf(s);
    bySubject[sub] = (bySubject[sub] ?? 0) + s.durationMs;
    // Spread each session over the hours it covered.
    var cur = s.startTime;
    while (cur < s.endTime) {
      final d = DateTime.fromMillisecondsSinceEpoch(cur);
      final nextHour = DateTime(d.year, d.month, d.day, d.hour + 1).millisecondsSinceEpoch;
      final end = nextHour < s.endTime ? nextHour : s.endTime;
      hourly[d.hour] += end - cur;
      cur = end;
    }
    if (longest == null || s.durationMs > longest.durationMs) longest = s;
  }
  int? golden;
  for (var h = 0; h < 24; h++) {
    if (hourly[h] > 0 && (golden == null || hourly[h] > hourly[golden])) golden = h;
  }

  final buckets = <int>[];
  if (period == ReplayPeriod.year) {
    for (var m = 0; m < 12; m++) {
      final a = DateTime(from.year, m + 1, 1).millisecondsSinceEpoch;
      final b = DateTime(from.year, m + 2, 1).millisecondsSinceEpoch;
      buckets.add(list.where((s) => s.startTime >= a && s.startTime < b).fold(0, (x, s) => x + s.durationMs));
    }
  } else if (period != ReplayPeriod.day) {
    var d = f;
    while (d < t) {
      buckets.add(daily[d] ?? 0);
      d = addDays(d, 1);
    }
  }

  final withContract = list.where((s) => s.contract != null).toList();
  final evaluated = withContract.where((s) => s.contract!.evaluated).toList();
  final avgFulfil = evaluated.isEmpty
      ? 0
      : (evaluated.fold<int>(0, (a, s) => a + s.contract!.fulfillment!) / evaluated.length).round();

  return StudyRecap(
    from: from,
    to: to,
    sessions: list,
    totalMs: total,
    activeDays: daily.length,
    subjects: bySubject.entries.map((e) => (e.key, e.value)).toList()..sort((a, b) => b.$2.compareTo(a.$2)),
    bestDay: bestKey == null ? null : DateTime.fromMillisecondsSinceEpoch(bestKey!),
    bestDayMs: bestDayMs,
    longest: longest,
    goldenHour: golden,
    hourly: hourly,
    buckets: buckets,
    contracts: withContract.length,
    contractsDone: withContract.where((s) => s.contract!.fulfilled).length,
    avgFulfillment: avgFulfil,
    milestones: milestonesIn(all, f, t),
    previousTotalMs: sessionsStartedIn(all, pFrom.millisecondsSinceEpoch, pTo.millisecondsSinceEpoch)
        .fold(0, (a, s) => a + s.durationMs),
  );
}

const _hourMarks = [1, 5, 10, 25, 50, 100, 200, 300, 500, 1000];
const _sessionMarks = [1, 10, 25, 50, 100, 200, 500, 1000];
const _streakMarks = [3, 7, 14, 30, 50, 100];

/// Milestones whose moment fell inside [from, to): cumulative hours, session
/// counts, study streaks and the first kept learning contract.
List<Milestone> milestonesIn(List<Session> all, int from, int to) {
  final chrono = [...all]..sort((a, b) => a.startTime.compareTo(b.startTime));
  final out = <Milestone>[];
  var cum = 0, count = 0, hourIdx = 0, sessIdx = 0, streakIdx = 0, run = 0;
  int? lastDay;
  var firstContract = false;
  for (final s in chrono) {
    final at = s.start;
    final inside = s.startTime >= from && s.startTime < to;
    cum += s.durationMs;
    count++;
    while (hourIdx < _hourMarks.length && cum >= _hourMarks[hourIdx] * 3600000) {
      if (inside) out.add(Milestone('time', '누적 ${_hourMarks[hourIdx]}시간 돌파', '지금까지 쌓은 집중 시간', at));
      hourIdx++;
    }
    while (sessIdx < _sessionMarks.length && count >= _sessionMarks[sessIdx]) {
      if (inside) {
        out.add(Milestone(
          'flag',
          _sessionMarks[sessIdx] == 1 ? '첫 집중 세션' : '${_sessionMarks[sessIdx]}번째 세션',
          _sessionMarks[sessIdx] == 1 ? '모든 건 여기서 시작됐어요' : '꾸준함이 쌓이고 있어요',
          at,
        ));
      }
      sessIdx++;
    }
    final day = startOfDay(s.startTime);
    if (day != lastDay) {
      run = (lastDay != null && addDays(lastDay, 1) == day) ? run + 1 : 1;
      lastDay = day;
      // Re-arm streak milestones after a broken streak only once they're beaten.
      while (streakIdx < _streakMarks.length && run >= _streakMarks[streakIdx]) {
        if (inside) out.add(Milestone('flame', '${_streakMarks[streakIdx]}일 연속 공부', '하루도 빠짐없이 해냈어요', at));
        streakIdx++;
      }
    }
    if (!firstContract && (s.contract?.fulfilled ?? false)) {
      firstContract = true;
      if (inside) out.add(Milestone('contract', '첫 학습 계약 달성', s.contract!.objective, at));
    }
  }
  return out;
}

/// Recent distinct subjects, most recent first (for quick-pick chips).
List<String> recentSubjects(List<Session> sessions, {int max = 6}) {
  final sorted = [...sessions]..sort((a, b) => b.startTime.compareTo(a.startTime));
  final out = <String>[];
  for (final s in sorted) {
    final sub = subjectOf(s);
    if (sub == '기타' || out.contains(sub)) continue;
    out.add(sub);
    if (out.length >= max) break;
  }
  return out;
}

/// Cheap "by now" ghost check for the running focus screen (no curves).
/// Returns (you so far incl. the live session, past you by this time).
(int, int) ghostDayNow(List<Session> sessions, int liveExtraMs, {DateTime? now}) {
  final n = now ?? DateTime.now();
  final nowMs = n.millisecondsSinceEpoch;
  final today = startOfDay(nowMs);
  final ghostStart = addDays(today, -7);
  final you = studiedBetween(sessions, today, nowMs) + liveExtraMs;
  final ghost = studiedBetween(sessions, ghostStart, ghostStart + (nowMs - today));
  return (you, ghost);
}
