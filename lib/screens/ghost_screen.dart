// 고스트 모드: race against your past self (same weekday last week, last
// week, last month) instead of a public ranking. Compares at the same point
// in time, shows a cumulative race chart, personal records and a challenge.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../services/insights.dart';
import '../services/storage.dart';
import '../theme/themes.dart';
import '../utils/format.dart';
import '../widgets/app_icon.dart';
import '../widgets/common.dart';
import '../widgets/motion.dart';
import '../widgets/orbi.dart';

String _signed(int ms) {
  if (ms.abs() < 60000) return '±0m';
  return '${ms >= 0 ? '+' : '−'}${formatHmCoarse(ms.abs())}';
}

String _verdict(GhostRace r) {
  if (r.ghostEmpty && r.youMs == 0) return '첫 기록을 세워볼까요?';
  if (r.ghostEmpty) return '과거의 나는 아직 출발 전이에요';
  if (r.diffMs.abs() < 60000) return '과거의 나와 나란히 달리는 중';
  return r.ahead ? '과거의 나보다 앞서는 중' : '과거의 나를 쫓는 중';
}

/// How Orbi reacts to the race: proud on records, happy when ahead,
/// focused while chasing, tired late at night.
(OrbiMood, OrbiActivity) ghostOrbi(GhostRace r, PersonalRecords rec, {DateTime? now}) {
  final h = (now ?? DateTime.now()).hour;
  final late = h >= 23 || h < 5;
  if (!r.ghostEmpty && r.ghostTotalMs > 0 && r.youMs >= r.ghostTotalMs) {
    return (OrbiMood.proud, OrbiActivity.achieving);
  }
  if (rec.todayMs >= 30 * 60000 && rec.todayMs >= rec.bestDayMs) {
    return (OrbiMood.proud, OrbiActivity.none);
  }
  if (late && !r.ahead) return (OrbiMood.tired, OrbiActivity.none);
  if (r.ghostEmpty) {
    return r.youMs == 0 ? (OrbiMood.normal, OrbiActivity.planning) : (OrbiMood.happy, OrbiActivity.studying);
  }
  if (r.diffMs.abs() < 60000) return (OrbiMood.focused, OrbiActivity.studying);
  if (r.ahead) return (OrbiMood.happy, OrbiActivity.none);
  if (r.youMs == 0) return (OrbiMood.surprised, OrbiActivity.none);
  return (OrbiMood.focused, OrbiActivity.studying);
}

class GhostScreen extends StatefulWidget {
  const GhostScreen({super.key});
  @override
  State<GhostScreen> createState() => _GhostScreenState();
}

class _GhostScreenState extends State<GhostScreen> {
  List<Session> _sessions = const [];
  bool _loading = true;
  GhostPeriod _period = GhostPeriod.day;
  int _challenge = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final results = await Future.wait([getSessions(), readGhostChallenge()]);
    if (!mounted) return;
    setState(() {
      _sessions = results[0] as List<Session>;
      _challenge = results[1] as int;
      _loading = false;
    });
  }

  void _setChallenge(int pct) {
    setState(() => _challenge = pct);
    writeGhostChallenge(pct);
  }

  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    final colors = context.colors;
    final race = ghostRace(_sessions, _period, boost: 1 + _challenge / 100);
    final records = personalRecords(_sessions);

    return Scaffold(
      backgroundColor: colors.pageBg,
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.fromLTRB(rs(20), 0, rs(20), rs(48)),
          children: [
            SizedBox(height: rs(8)),
            ScreenTopBar(title: '고스트 모드', subtitle: '어제의 나보다 한 걸음 더', rs: rs),
            SizedBox(height: rs(18)),
            FadeSlideIn(
              child: SegmentedControl<GhostPeriod>(
                values: GhostPeriod.values,
                selected: _period,
                label: (p) => p.label,
                onChanged: (p) => setState(() => _period = p),
              ),
            ),
            SizedBox(height: rs(16)),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 380),
              switchInCurve: kMotionCurve,
              switchOutCurve: Curves.easeIn,
              transitionBuilder: (child, a) => FadeTransition(
                opacity: a,
                child: SlideTransition(
                  position: Tween(begin: const Offset(0, 0.03), end: Offset.zero).animate(a),
                  child: child,
                ),
              ),
              child: _loading
                  ? SizedBox(height: rs(260))
                  : Column(
                      key: ValueKey('${_period.name}-$_challenge'),
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        FadeSlideIn(
                          index: 1,
                          child: _RaceHero(race: race, challenge: _challenge, orbi: ghostOrbi(race, records)),
                        ),
                        SizedBox(height: rs(14)),
                        FadeSlideIn(index: 2, child: _RaceChartCard(race: race)),
                        SizedBox(height: rs(14)),
                        FadeSlideIn(index: 3, child: _CompareCard(race: race)),
                      ],
                    ),
            ),
            SizedBox(height: rs(14)),
            FadeSlideIn(index: 4, child: _ChallengeCard(value: _challenge, onChanged: _setChallenge)),
            SizedBox(height: rs(14)),
            if (!_loading) FadeSlideIn(index: 5, child: _RecordsCard(records: records)),
          ],
        ),
      ),
    );
  }
}

// ─── Pieces ───────────────────────────────────────────────────────────────

class ScreenTopBar extends StatelessWidget {
  final String title;
  final String subtitle;
  final Rs rs;
  const ScreenTopBar({super.key, required this.title, required this.subtitle, required this.rs});
  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Row(
      children: [
        Tap(
          onTap: () => context.pop(),
          child: Container(
            width: rs(40),
            height: rs(40),
            decoration: BoxDecoration(color: colors.surface, shape: BoxShape.circle),
            alignment: Alignment.center,
            child: AppIcon('chevron-back', size: rs(22), color: colors.text),
          ),
        ),
        SizedBox(width: rs(12)),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: TextStyle(fontSize: rs(22).clamp(0, 28), fontWeight: FontWeight.w800, color: colors.text)),
              Text(subtitle, style: TextStyle(fontSize: rs(12), color: colors.textFaint)),
            ],
          ),
        ),
      ],
    );
  }
}

/// Pill segmented control with a sliding indicator.
class SegmentedControl<T> extends StatelessWidget {
  final List<T> values;
  final T selected;
  final String Function(T) label;
  final ValueChanged<T> onChanged;
  const SegmentedControl({super.key, required this.values, required this.selected, required this.label, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    final colors = context.colors;
    final idx = values.indexOf(selected);
    return Container(
      height: rs(44),
      padding: EdgeInsets.all(rs(4)),
      decoration: BoxDecoration(color: colors.surface, borderRadius: BorderRadius.circular(rs(14))),
      child: LayoutBuilder(builder: (context, box) {
        final w = box.maxWidth / values.length;
        return Stack(children: [
          AnimatedPositioned(
            duration: const Duration(milliseconds: 320),
            curve: Curves.easeOutBack,
            left: w * idx,
            top: 0,
            bottom: 0,
            width: w,
            child: Container(
              decoration: BoxDecoration(
                color: colors.primary,
                borderRadius: BorderRadius.circular(rs(11)),
                boxShadow: primaryShadow(colors.primary, opacity: 0.25, blur: 8, dy: 3),
              ),
            ),
          ),
          Row(children: [
            for (final v in values)
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onChanged(v),
                  child: Center(
                    child: AnimatedDefaultTextStyle(
                      duration: const Duration(milliseconds: 220),
                      style: TextStyle(
                        fontSize: rs(13),
                        fontWeight: FontWeight.w700,
                        color: v == selected ? colors.onPrimary : colors.textMuted,
                        fontFamily: DefaultTextStyle.of(context).style.fontFamily,
                      ),
                      child: Text(label(v)),
                    ),
                  ),
                ),
              ),
          ]),
        ]);
      }),
    );
  }
}

/// Navy hero: the two racing lanes and the gap between you and past you.
class _RaceHero extends StatelessWidget {
  final GhostRace race;
  final int challenge;
  final (OrbiMood, OrbiActivity) orbi;
  const _RaceHero({required this.race, required this.challenge, required this.orbi});

  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    final colors = context.colors;
    final on = colors.onPrimary;
    final maxV = math.max(1, [race.youMs, race.ghostByNowMs, race.ghostTotalMs].reduce(math.max));
    final ghostName = challenge > 0 ? '과거의 나 +$challenge%' : '과거의 나';

    return Container(
      padding: EdgeInsets.all(rs(20)),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [colors.primary, colors.primaryDark],
        ),
        borderRadius: BorderRadius.circular(rs(24)),
        boxShadow: primaryShadow(colors.primary, opacity: 0.3, blur: 18, dy: 8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  AppIcon('ghost', size: rs(16), color: onPrimaryAlpha(0.7)),
                  SizedBox(width: rs(6)),
                  Text('YOU vs. PAST YOU',
                      style: TextStyle(
                          fontSize: rs(11), fontWeight: FontWeight.w700, letterSpacing: 1.2, color: onPrimaryAlpha(0.7))),
                ]),
                SizedBox(height: rs(10)),
                Text(_verdict(race), style: TextStyle(fontSize: rs(14), color: onPrimaryAlpha(0.8))),
                SizedBox(height: rs(2)),
                if (race.ghostEmpty)
                  Text(formatHmCoarse(race.youMs),
                      style: TextStyle(fontSize: rs(36).clamp(0, 44), fontWeight: FontWeight.w800, color: on))
                else
                  CountUp(
                    value: race.diffMs,
                    format: (v) => _signed(v.round()),
                    style: TextStyle(fontSize: rs(36).clamp(0, 44), fontWeight: FontWeight.w800, color: on),
                  ),
              ]),
            ),
            Transform.translate(
              offset: Offset(rs(6), -rs(4)),
              child: Orbi(size: rs(104), mood: orbi.$1, activity: orbi.$2, onDark: true, delay: const Duration(milliseconds: 180)),
            ),
          ]),
          SizedBox(height: rs(18)),
          _Lane(
            name: '나 · ${race.youLabel}',
            value: race.youMs,
            max: maxV,
            color: on,
            trackColor: onPrimaryAlpha(0.12),
            leader: race.ahead,
          ),
          SizedBox(height: rs(14)),
          _Lane(
            name: '$ghostName · ${race.ghostLabel}',
            value: race.ghostByNowMs,
            max: maxV,
            finish: race.ghostTotalMs,
            color: onPrimaryAlpha(0.45),
            trackColor: onPrimaryAlpha(0.12),
            ghost: true,
            leader: !race.ahead,
          ),
          SizedBox(height: rs(16)),
          Container(
            padding: EdgeInsets.symmetric(horizontal: rs(12), vertical: rs(10)),
            decoration: BoxDecoration(color: onPrimaryAlpha(0.1), borderRadius: BorderRadius.circular(rs(12))),
            child: Row(children: [
              AppIcon('flag', size: rs(16), color: on),
              SizedBox(width: rs(8)),
              Expanded(
                child: Text(
                  race.ghostEmpty
                      ? '${race.ghostLabel}엔 기록이 없어요. 오늘이 새 기준이 돼요'
                      : race.youMs >= race.ghostTotalMs
                          ? '${race.ghostLabel} 전체 기록(${formatHmCoarse(race.ghostTotalMs)})을 넘어섰어요!'
                          : '${race.ghostLabel} 전체 기록까지 ${formatHmCoarse(race.ghostTotalMs - race.youMs)} 남았어요',
                  style: TextStyle(fontSize: rs(12), fontWeight: FontWeight.w600, color: on),
                ),
              ),
            ]),
          ),
        ],
      ),
    );
  }
}

class _Lane extends StatelessWidget {
  final String name;
  final int value;
  final num max;
  final int? finish;
  final Color color;
  final Color trackColor;
  final bool ghost;
  final bool leader;
  const _Lane({
    required this.name,
    required this.value,
    required this.max,
    this.finish,
    required this.color,
    required this.trackColor,
    this.ghost = false,
    this.leader = false,
  });

  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    final on = context.colors.onPrimary;
    final runner = rs(22);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(children: [
          Expanded(
            child: Text(name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: rs(12), fontWeight: FontWeight.w600, color: onPrimaryAlpha(ghost ? 0.6 : 0.9))),
          ),
          Text(formatHmCoarse(value),
              style: TextStyle(fontSize: rs(13), fontWeight: FontWeight.w800, color: ghost ? onPrimaryAlpha(0.7) : on)),
        ]),
        SizedBox(height: rs(6)),
        SizedBox(
          height: runner,
          child: LayoutBuilder(builder: (context, box) {
            final w = box.maxWidth - runner;
            return GrowIn(
              value: (value / max).clamp(0.0, 1.0),
              duration: const Duration(milliseconds: 1100),
              builder: (context, t) => Stack(clipBehavior: Clip.none, children: [
                Positioned(
                  left: 0,
                  right: 0,
                  top: runner / 2 - rs(4),
                  height: rs(8),
                  child: Container(
                    decoration: BoxDecoration(color: trackColor, borderRadius: BorderRadius.circular(999)),
                  ),
                ),
                if (finish != null && finish! > 0)
                  Positioned(
                    left: (finish! / max).clamp(0.0, 1.0) * w + runner / 2 - 1,
                    top: 0,
                    bottom: 0,
                    width: 2,
                    child: Container(color: onPrimaryAlpha(0.35)),
                  ),
                Positioned(
                  left: 0,
                  top: runner / 2 - rs(4),
                  height: rs(8),
                  width: t * w + runner / 2,
                  child: Container(
                    decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(999)),
                  ),
                ),
                Positioned(
                  left: t * w,
                  top: 0,
                  width: runner,
                  height: runner,
                  child: Container(
                    decoration: BoxDecoration(
                      color: ghost ? context.colors.primaryDark : on,
                      shape: BoxShape.circle,
                      border: Border.all(color: ghost ? onPrimaryAlpha(0.5) : on, width: 1.5),
                    ),
                    alignment: Alignment.center,
                    child: AppIcon('ghost',
                        size: rs(14), color: ghost ? onPrimaryAlpha(0.7) : context.colors.primary),
                  ),
                ),
              ]),
            );
          }),
        ),
      ],
    );
  }
}

/// Cumulative race chart: you (solid) vs past you (dashed), drawn in.
class _RaceChartCard extends StatelessWidget {
  final GhostRace race;
  const _RaceChartCard({required this.race});

  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    final colors = context.colors;
    return Container(
      padding: EdgeInsets.fromLTRB(rs(18), rs(18), rs(18), rs(14)),
      decoration: BoxDecoration(color: colors.surface, borderRadius: BorderRadius.circular(rs(20))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Text('누적 레이스', style: TextStyle(fontSize: rs(15), fontWeight: FontWeight.w800, color: colors.text)),
            const Spacer(),
            _Legend(color: colors.primary, label: '나'),
            SizedBox(width: rs(10)),
            _Legend(color: colors.textFaint, label: '과거의 나', dashed: true),
          ]),
          SizedBox(height: rs(14)),
          SizedBox(
            height: rs(150),
            child: GrowIn(
              value: 1,
              duration: const Duration(milliseconds: 1200),
              builder: (context, t) => CustomPaint(
                size: Size.infinite,
                painter: _RacePainter(
                  you: race.youCurve,
                  ghost: race.ghostCurve,
                  nowFraction: race.nowFraction,
                  progress: t,
                  youColor: colors.primary,
                  ghostColor: colors.textFaint,
                  grid: colors.border,
                  fill: colors.primarySoft,
                ),
              ),
            ),
          ),
          SizedBox(height: rs(8)),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final l in race.axisLabels)
                Text(l, style: TextStyle(fontSize: rs(10), color: colors.textFaint)),
            ],
          ),
        ],
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  final Color color;
  final String label;
  final bool dashed;
  const _Legend({required this.color, required this.label, this.dashed = false});
  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      SizedBox(
        width: rs(16),
        height: rs(3),
        child: dashed
            ? Row(children: [
                Expanded(child: Container(color: color)),
                SizedBox(width: rs(3)),
                Expanded(child: Container(color: color)),
              ])
            : Container(decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2))),
      ),
      SizedBox(width: rs(5)),
      Text(label, style: TextStyle(fontSize: rs(11), color: context.colors.textMuted, fontWeight: FontWeight.w600)),
    ]);
  }
}

class _RacePainter extends CustomPainter {
  final List<double> you;
  final List<double> ghost;
  final double nowFraction;
  final double progress;
  final Color youColor;
  final Color ghostColor;
  final Color grid;
  final Color fill;
  _RacePainter({
    required this.you,
    required this.ghost,
    required this.nowFraction,
    required this.progress,
    required this.youColor,
    required this.ghostColor,
    required this.grid,
    required this.fill,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final maxV = math.max(1.0, [...you, ...ghost].fold<double>(0, math.max)) * 1.12;
    final n = ghost.length - 1;
    final gridPaint = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (var i = 0; i <= 3; i++) {
      final y = size.height * i / 3;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    Offset pt(int i, double v) => Offset(size.width * i / n, size.height - size.height * v / maxV);

    // Ghost: dashed, the whole period.
    final g = Path();
    for (var i = 0; i < ghost.length; i++) {
      final p = pt(i, ghost[i]);
      i == 0 ? g.moveTo(p.dx, p.dy) : g.lineTo(p.dx, p.dy);
    }
    final gPaint = Paint()
      ..color = ghostColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeJoin = StrokeJoin.round;
    for (final m in g.computeMetrics()) {
      final len = m.length * progress;
      var d = 0.0;
      while (d < len) {
        canvas.drawPath(m.extractPath(d, math.min(d + 6, len)), gPaint);
        d += 10;
      }
    }

    // You: solid, up to now, with a soft fill underneath.
    if (you.length >= 2) {
      final y = Path();
      final pts = <Offset>[];
      for (var i = 0; i < you.length - 1; i++) {
        pts.add(pt(i, you[i]));
      }
      pts.add(Offset(size.width * nowFraction, size.height - size.height * you.last / maxV));
      for (var i = 0; i < pts.length; i++) {
        i == 0 ? y.moveTo(pts[i].dx, pts[i].dy) : y.lineTo(pts[i].dx, pts[i].dy);
      }
      final metric = y.computeMetrics().toList();
      if (metric.isNotEmpty) {
        final m = metric.first;
        final part = m.extractPath(0, m.length * progress);
        final tan = m.getTangentForOffset(m.length * progress);
        if (tan != null) {
          final area = Path.from(part)
            ..lineTo(tan.position.dx, size.height)
            ..lineTo(0, size.height)
            ..close();
          canvas.drawPath(
            area,
            Paint()
              ..shader = ui.Gradient.linear(
                Offset.zero,
                Offset(0, size.height),
                [youColor.withValues(alpha: 0.22), youColor.withValues(alpha: 0)],
              ),
          );
        }
        canvas.drawPath(
          part,
          Paint()
            ..color = youColor
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round,
        );
        if (tan != null && progress > 0.98) {
          canvas.drawCircle(tan.position, 7, Paint()..color = youColor.withValues(alpha: 0.2));
          canvas.drawCircle(tan.position, 4, Paint()..color = youColor);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_RacePainter old) => old.progress != progress || old.you != you || old.ghost != ghost;
}

/// Side-by-side numbers: time, sessions, contracts, average session.
class _CompareCard extends StatelessWidget {
  final GhostRace race;
  const _CompareCard({required this.race});

  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    final colors = context.colors;
    int avg(int ms, int n) => n == 0 ? 0 : ms ~/ n;
    final youAvg = avg(race.youMs, race.youSessions);
    final ghostAvg = avg(race.ghostByNowMs, race.ghostSessions);

    Widget row(String label, String you, String ghost, int delta, {bool last = false}) {
      final up = delta > 0, down = delta < 0;
      return Container(
        padding: EdgeInsets.symmetric(vertical: rs(12)),
        decoration: BoxDecoration(border: last ? null : Border(bottom: BorderSide(color: colors.border))),
        child: Row(children: [
          Expanded(
            flex: 5,
            child: Text(label, style: TextStyle(fontSize: rs(13), color: colors.textMuted, fontWeight: FontWeight.w600)),
          ),
          Expanded(
            flex: 4,
            child: Text(you,
                textAlign: TextAlign.right,
                style: TextStyle(fontSize: rs(14), fontWeight: FontWeight.w800, color: colors.text)),
          ),
          Expanded(
            flex: 4,
            child: Text(ghost,
                textAlign: TextAlign.right, style: TextStyle(fontSize: rs(13), color: colors.textFaint)),
          ),
          SizedBox(width: rs(10)),
          Container(
            width: rs(26),
            height: rs(26),
            decoration: BoxDecoration(
              color: up ? colors.primarySoft : down ? colors.danger.withValues(alpha: 0.12) : colors.bg,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: AppIcon(
              up ? 'trending-up' : down ? 'trending-down' : 'remove',
              size: rs(14),
              color: up ? colors.primary : down ? colors.danger : colors.textFaint,
            ),
          ),
        ]),
      );
    }

    return Container(
      padding: EdgeInsets.fromLTRB(rs(18), rs(16), rs(18), rs(6)),
      decoration: BoxDecoration(color: colors.surface, borderRadius: BorderRadius.circular(rs(20))),
      child: Column(children: [
        Row(children: [
          Expanded(
            flex: 5,
            child: Text('같은 시점 비교',
                style: TextStyle(fontSize: rs(15), fontWeight: FontWeight.w800, color: colors.text)),
          ),
          Expanded(
            flex: 4,
            child: Text('나', textAlign: TextAlign.right, style: TextStyle(fontSize: rs(11), color: colors.textFaint)),
          ),
          Expanded(
            flex: 4,
            child: Text('과거', textAlign: TextAlign.right, style: TextStyle(fontSize: rs(11), color: colors.textFaint)),
          ),
          SizedBox(width: rs(36)),
        ]),
        SizedBox(height: rs(4)),
        row('공부 시간', formatHmCoarse(race.youMs), formatHmCoarse(race.ghostByNowMs), race.diffMs ~/ 60000),
        row('세션 수', '${race.youSessions}회', '${race.ghostSessions}회', race.youSessions - race.ghostSessions),
        row(
          '학습 계약 달성',
          '${race.youContractsDone}/${race.youContracts}',
          '${race.ghostContractsDone}/${race.ghostContracts}',
          race.youContractsDone - race.ghostContractsDone,
        ),
        row('평균 세션', formatHmCoarse(youAvg), formatHmCoarse(ghostAvg), (youAvg - ghostAvg) ~/ 60000, last: true),
      ]),
    );
  }
}

class _ChallengeCard extends StatelessWidget {
  final int value;
  final ValueChanged<int> onChanged;
  const _ChallengeCard({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    final colors = context.colors;
    return Container(
      padding: EdgeInsets.all(rs(18)),
      decoration: BoxDecoration(color: colors.surface, borderRadius: BorderRadius.circular(rs(20))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          AppIcon('speed', size: rs(18), color: colors.primary),
          SizedBox(width: rs(8)),
          Text('나만의 도전', style: TextStyle(fontSize: rs(15), fontWeight: FontWeight.w800, color: colors.text)),
        ]),
        SizedBox(height: rs(4)),
        Text('고스트를 더 강하게 만들어 스스로 기준을 높여요',
            style: TextStyle(fontSize: rs(12), color: colors.textFaint)),
        SizedBox(height: rs(12)),
        Row(children: [
          for (final pct in challengeOptions)
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(right: pct == challengeOptions.last ? 0 : rs(6)),
                child: Tap(
                  activeOpacity: 0.85,
                  onTap: () => onChanged(pct),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    curve: kMotionCurve,
                    padding: EdgeInsets.symmetric(vertical: rs(11)),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: value == pct ? colors.primary : colors.bg,
                      borderRadius: BorderRadius.circular(rs(12)),
                    ),
                    child: Text(pct == 0 ? '그대로' : '+$pct%',
                        style: TextStyle(
                            fontSize: rs(13),
                            fontWeight: FontWeight.w800,
                            color: value == pct ? colors.onPrimary : colors.textMuted)),
                  ),
                ),
              ),
            ),
        ]),
      ]),
    );
  }
}

class _RecordsCard extends StatelessWidget {
  final PersonalRecords records;
  const _RecordsCard({required this.records});

  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    final colors = context.colors;
    final r = records;

    Widget tile(String icon, String label, String value, String sub, {double? progress}) => Container(
          padding: EdgeInsets.all(rs(14)),
          decoration: BoxDecoration(color: colors.bg, borderRadius: BorderRadius.circular(rs(16))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              AppIcon(icon, size: rs(15), color: colors.primary),
              SizedBox(width: rs(5)),
              Flexible(
                child: Text(label,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: rs(11), color: colors.textFaint, fontWeight: FontWeight.w700)),
              ),
            ]),
            SizedBox(height: rs(8)),
            Text(value, style: TextStyle(fontSize: rs(18), fontWeight: FontWeight.w800, color: colors.text)),
            SizedBox(height: rs(2)),
            Text(sub,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: rs(11), color: colors.textFaint)),
            if (progress != null) ...[
              SizedBox(height: rs(8)),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: GrowIn(
                  value: progress.clamp(0.0, 1.0),
                  builder: (_, v) => LinearProgressIndicator(
                    value: v,
                    minHeight: rs(5),
                    backgroundColor: colors.border,
                    color: colors.primary,
                  ),
                ),
              ),
            ],
          ]),
        );

    String dayLabel(DateTime? d) => d == null ? '아직 없음' : '${d.month}월 ${d.day}일';
    final todayGap = r.bestDayMs - r.todayMs;
    final weekGap = r.bestWeekMs - r.thisWeekMs;

    return Container(
      padding: EdgeInsets.all(rs(18)),
      decoration: BoxDecoration(color: colors.surface, borderRadius: BorderRadius.circular(rs(20))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          AppIcon('trophy', size: rs(18), color: colors.warning),
          SizedBox(width: rs(8)),
          Text('개인 기록', style: TextStyle(fontSize: rs(15), fontWeight: FontWeight.w800, color: colors.text)),
        ]),
        SizedBox(height: rs(12)),
        Row(children: [
          Expanded(
            child: tile(
              'sunny',
              '최고의 하루',
              formatHmCoarse(r.bestDayMs),
              r.bestDayMs == 0
                  ? dayLabel(null)
                  : todayGap <= 0
                      ? '오늘 신기록!'
                      : '오늘 ${formatHmCoarse(todayGap)} 더 하면 신기록',
              progress: r.bestDayMs == 0 ? null : r.todayMs / r.bestDayMs,
            ),
          ),
          SizedBox(width: rs(10)),
          Expanded(
            child: tile(
              'calendar',
              '최고의 한 주',
              formatHmCoarse(r.bestWeekMs),
              r.bestWeekMs == 0
                  ? dayLabel(null)
                  : weekGap <= 0
                      ? '이번 주 신기록!'
                      : '이번 주 ${formatHmCoarse(weekGap)} 남음',
              progress: r.bestWeekMs == 0 ? null : r.thisWeekMs / r.bestWeekMs,
            ),
          ),
        ]),
        SizedBox(height: rs(10)),
        Row(children: [
          Expanded(
            child: tile(
              'time',
              '최장 세션',
              formatHmCoarse(r.longestSessionMs),
              r.longestSession == null ? dayLabel(null) : '${dayLabel(r.longestSession!.start)} · ${subjectOf(r.longestSession!)}',
            ),
          ),
          SizedBox(width: rs(10)),
          Expanded(
            child: tile(
              'flame',
              '최장 연속',
              '${r.longestStreak}일',
              r.currentStreak > 0 ? '지금 ${r.currentStreak}일째 이어가는 중' : '오늘 공부하면 다시 시작',
            ),
          ),
        ]),
      ]),
    );
  }
}

// ─── Home card ────────────────────────────────────────────────────────────

/// Compact "you vs past you" card for the home screen.
class GhostMiniCard extends StatelessWidget {
  final List<Session> sessions;
  final bool loading;
  final VoidCallback onTap;
  const GhostMiniCard({super.key, required this.sessions, required this.loading, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    final colors = context.colors;
    final race = ghostRace(sessions, GhostPeriod.day);
    final maxV = math.max(1, math.max(race.youMs, race.ghostByNowMs));

    final String headline;
    if (loading) {
      headline = '...';
    } else if (race.ghostEmpty) {
      headline = '${race.ghostLabel} 기록이 없어요';
    } else if (race.diffMs.abs() < 60000) {
      headline = '${race.ghostLabel}와 동률';
    } else {
      headline = race.ahead
          ? '${race.ghostLabel}보다 ${formatHmCoarse(race.diffMs)} 앞서요'
          : '${race.ghostLabel}보다 ${formatHmCoarse(-race.diffMs)} 뒤져요';
    }

    Widget bar(String label, int v, Color c) => Row(children: [
          SizedBox(
            width: rs(44),
            child: Text(label, style: TextStyle(fontSize: rs(11), color: colors.textFaint, fontWeight: FontWeight.w600)),
          ),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: GrowIn(
                value: loading ? 0 : (v / maxV).clamp(0.0, 1.0),
                builder: (_, t) => LinearProgressIndicator(
                  value: t,
                  minHeight: rs(6),
                  backgroundColor: colors.border,
                  color: c,
                ),
              ),
            ),
          ),
          SizedBox(width: rs(8)),
          SizedBox(
            width: rs(48),
            child: Text(formatHmCoarse(v),
                textAlign: TextAlign.right,
                style: TextStyle(fontSize: rs(11), color: colors.textMuted, fontWeight: FontWeight.w700)),
          ),
        ]);

    return Tap(
      activeOpacity: 0.9,
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.all(rs(18)),
        decoration: BoxDecoration(color: colors.surface, borderRadius: BorderRadius.circular(rs(20))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Container(
              width: rs(34),
              height: rs(34),
              decoration: BoxDecoration(color: colors.primarySoft, borderRadius: BorderRadius.circular(rs(10))),
              alignment: Alignment.center,
              child: AppIcon('ghost', size: rs(18), color: colors.primary),
            ),
            SizedBox(width: rs(10)),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('고스트 모드',
                    style: TextStyle(fontSize: rs(11), color: colors.textFaint, fontWeight: FontWeight.w700, letterSpacing: 0.5)),
                SizedBox(height: rs(2)),
                Text(headline,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: rs(14), fontWeight: FontWeight.w800, color: colors.text)),
              ]),
            ),
            AppIcon('chevron-forward', size: rs(20), color: colors.textFaint),
          ]),
          SizedBox(height: rs(14)),
          bar('나', race.youMs, colors.primary),
          SizedBox(height: rs(8)),
          bar('과거', race.ghostByNowMs, colors.textFaint),
        ]),
      ),
    );
  }
}
