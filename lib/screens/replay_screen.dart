// 스터디 리플레이: a chronological, visual look back at your studying, like a
// fitness activity report. Day timeline plus weekly / monthly / yearly recaps
// with highlights, subjects and milestones, and a shareable summary card.
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:share_plus/share_plus.dart';

import '../services/insights.dart';
import '../services/storage.dart';
import '../theme/themes.dart';
import '../utils/format.dart';
import '../widgets/app_icon.dart';
import '../widgets/common.dart';
import '../widgets/motion.dart';
import '../widgets/orbi.dart';
import 'ghost_screen.dart';

String _hm(DateTime d) => '${two(d.hour)}:${two(d.minute)}';

String _hourLabel(int h) {
  if (h == 0) return '자정';
  if (h < 12) return '오전 $h시';
  if (h == 12) return '정오';
  return '오후 ${h - 12}시';
}

class ReplayScreen extends StatefulWidget {
  const ReplayScreen({super.key});
  @override
  State<ReplayScreen> createState() => _ReplayScreenState();
}

class _ReplayScreenState extends State<ReplayScreen> {
  List<Session> _sessions = const [];
  bool _loading = true;
  ReplayPeriod _period = ReplayPeriod.day;
  int _offset = 0;
  final _shareKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    getSessions().then((s) {
      if (mounted) {
        setState(() {
          _sessions = s;
          _loading = false;
        });
      }
    });
  }

  Future<void> _share(StudyRecap recap, String title) async {
    await showCardDialog(
      context,
      maxWidth: 380,
      builder: (ctx) {
        final colors = ctx.colors;
        return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          RepaintBoundary(key: _shareKey, child: _ShareCard(recap: recap, title: title, period: _period)),
          const SizedBox(height: 16),
          Row(children: [
            Expanded(
              child: DialogButton(
                label: '닫기',
                onTap: () => Navigator.of(ctx).pop(),
                background: colors.primarySoft,
                foreground: colors.primaryDark,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: DialogButton(
                label: '공유하기',
                onTap: () => _sendShare(title),
                background: colors.primary,
                foreground: colors.onPrimary,
              ),
            ),
          ]),
        ]);
      },
    );
  }

  Future<void> _sendShare(String title) async {
    try {
      final boundary = _shareKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return;
      final image = await boundary.toImage(pixelRatio: 3);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      if (bytes == null) return;
      await SharePlus.instance.share(ShareParams(
        files: [XFile.fromData(bytes.buffer.asUint8List(), mimeType: 'image/png', name: 'study-replay.png')],
        text: '$title 스터디 리플레이',
      ));
    } catch (e) {
      debugPrint('share failed: $e');
      if (mounted) showAlert(context, '공유할 수 없어요', '잠시 후 다시 시도해주세요.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    final colors = context.colors;
    final recap = studyRecap(_sessions, _period, _offset);
    final title = replayTitle(_period, _offset, recap.from);

    return Scaffold(
      backgroundColor: colors.pageBg,
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.fromLTRB(rs(20), 0, rs(20), rs(48)),
          children: [
            SizedBox(height: rs(8)),
            ScreenTopBar(title: '스터디 리플레이', subtitle: '나의 공부 여정을 다시 보기', rs: rs),
            SizedBox(height: rs(18)),
            FadeSlideIn(
              child: SegmentedControl<ReplayPeriod>(
                values: ReplayPeriod.values,
                selected: _period,
                label: (p) => p.label,
                onChanged: (p) => setState(() {
                  _period = p;
                  _offset = 0;
                }),
              ),
            ),
            SizedBox(height: rs(14)),
            FadeSlideIn(
              index: 1,
              child: Row(children: [
                _NavBtn(icon: 'chevron-back', onTap: () => setState(() => _offset++)),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    child: Text(title,
                        key: ValueKey(title),
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: rs(16), fontWeight: FontWeight.w800, color: colors.text)),
                  ),
                ),
                _NavBtn(icon: 'chevron-forward', onTap: _offset == 0 ? null : () => setState(() => _offset--)),
              ]),
            ),
            SizedBox(height: rs(14)),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 380),
              switchInCurve: kMotionCurve,
              transitionBuilder: (child, a) => FadeTransition(
                opacity: a,
                child: SlideTransition(
                  position: Tween(begin: const Offset(0, 0.03), end: Offset.zero).animate(a),
                  child: child,
                ),
              ),
              child: _loading
                  ? SizedBox(height: rs(300))
                  : Column(
                      key: ValueKey('${_period.name}-$_offset'),
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        FadeSlideIn(
                          index: 1,
                          child: _RecapHero(
                            recap: recap,
                            period: _period,
                            onShare: recap.isEmpty ? null : () => _share(recap, title),
                          ),
                        ),
                        SizedBox(height: rs(14)),
                        if (recap.isEmpty)
                          FadeSlideIn(index: 2, child: _Empty(period: _period))
                        else if (_period == ReplayPeriod.day)
                          FadeSlideIn(index: 2, child: _Timeline(sessions: recap.sessions))
                        else ...[
                          FadeSlideIn(index: 2, child: _BucketsCard(recap: recap, period: _period)),
                          SizedBox(height: rs(14)),
                          FadeSlideIn(index: 3, child: _Highlights(recap: recap)),
                          SizedBox(height: rs(14)),
                          FadeSlideIn(index: 4, child: _Subjects(recap: recap)),
                        ],
                        if (recap.milestones.isNotEmpty) ...[
                          SizedBox(height: rs(14)),
                          FadeSlideIn(index: 5, child: _Milestones(items: recap.milestones)),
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

class _NavBtn extends StatelessWidget {
  final String icon;
  final VoidCallback? onTap;
  const _NavBtn({required this.icon, this.onTap});
  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    final colors = context.colors;
    return Tap(
      onTap: onTap,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 160),
        opacity: onTap == null ? 0.3 : 1,
        child: Container(
          width: rs(36),
          height: rs(36),
          decoration: BoxDecoration(color: colors.surface, shape: BoxShape.circle),
          alignment: Alignment.center,
          child: AppIcon(icon, size: rs(20), color: colors.text),
        ),
      ),
    );
  }
}

class _RecapHero extends StatelessWidget {
  final StudyRecap recap;
  final ReplayPeriod period;
  final VoidCallback? onShare;
  const _RecapHero({required this.recap, required this.period, this.onShare});

  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    final colors = context.colors;
    final on = colors.onPrimary;
    final diff = recap.totalMs - recap.previousTotalMs;
    final prevName = switch (period) {
      ReplayPeriod.day => '전날',
      ReplayPeriod.week => '지난주',
      ReplayPeriod.month => '지난달',
      ReplayPeriod.year => '작년',
    };

    Widget stat(String label, String value) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: TextStyle(fontSize: rs(11), color: onPrimaryAlpha(0.6), fontWeight: FontWeight.w600)),
            SizedBox(height: rs(3)),
            Text(value, style: TextStyle(fontSize: rs(16), color: on, fontWeight: FontWeight.w800)),
          ]),
        );

    final s = recap.sessions;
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
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          AppIcon('replay', size: rs(16), color: onPrimaryAlpha(0.7)),
          SizedBox(width: rs(6)),
          Text('총 공부 시간',
              style: TextStyle(fontSize: rs(12), fontWeight: FontWeight.w700, color: onPrimaryAlpha(0.7))),
          const Spacer(),
          if (onShare != null)
            Tap(
              onTap: onShare,
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: rs(10), vertical: rs(6)),
                decoration: BoxDecoration(color: onPrimaryAlpha(0.14), borderRadius: BorderRadius.circular(999)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.ios_share_rounded, size: rs(14), color: on),
                  SizedBox(width: rs(4)),
                  Text('공유', style: TextStyle(fontSize: rs(12), fontWeight: FontWeight.w700, color: on)),
                ]),
              ),
            ),
        ]),
        SizedBox(height: rs(6)),
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              CountUp(
                value: recap.totalMs,
                format: (v) => formatHmCoarse(v.round()),
                style: TextStyle(fontSize: rs(40).clamp(0, 48), fontWeight: FontWeight.w800, color: on),
              ),
              if (recap.previousTotalMs > 0 || recap.totalMs > 0)
                Text(
                  recap.previousTotalMs == 0
                      ? '$prevName엔 기록이 없었어요'
                      : diff.abs() < 60000
                          ? '$prevName와 비슷해요'
                          : '$prevName보다 ${diff > 0 ? '+' : '−'}${formatHmCoarse(diff.abs())}',
                  style: TextStyle(fontSize: rs(13), color: onPrimaryAlpha(0.8), fontWeight: FontWeight.w600),
                ),
            ]),
          ),
          if (!recap.isEmpty)
            Transform.translate(
              offset: Offset(rs(6), 0),
              child: Orbi(
                size: rs(92),
                mood: _replayMood(recap),
                activity: recap.milestones.isNotEmpty ? OrbiActivity.achieving : OrbiActivity.reviewing,
                onDark: true,
                delay: const Duration(milliseconds: 180),
              ),
            ),
        ]),
        SizedBox(height: rs(16)),
        Container(height: 1, color: onPrimaryAlpha(0.12)),
        SizedBox(height: rs(14)),
        Row(children: [
          stat('세션', '${s.length}회'),
          if (period == ReplayPeriod.day) ...[
            stat('시작', s.isEmpty ? '—' : _hm(s.first.start)),
            stat('마무리', s.isEmpty ? '—' : _hm(DateTime.fromMillisecondsSinceEpoch(s.last.endTime))),
          ] else ...[
            stat('공부한 날', '${recap.activeDays}일'),
            stat('학습 계약', recap.contracts == 0 ? '—' : '${recap.contractsDone}/${recap.contracts}'),
          ],
        ]),
      ]),
    );
  }
}

/// Proud on milestones, happy when up on the previous period, tired when
/// well down, focused otherwise.
OrbiMood _replayMood(StudyRecap r) {
  if (r.milestones.isNotEmpty) return OrbiMood.proud;
  final prev = r.previousTotalMs;
  if (prev == 0 || r.totalMs - prev >= 60000) return OrbiMood.happy;
  if (r.totalMs < prev * 0.6) return OrbiMood.tired;
  return OrbiMood.focused;
}

class _Empty extends StatelessWidget {
  final ReplayPeriod period;
  const _Empty({required this.period});
  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    final colors = context.colors;
    return Container(
      padding: EdgeInsets.symmetric(vertical: rs(28), horizontal: rs(20)),
      decoration: BoxDecoration(color: colors.surface, borderRadius: BorderRadius.circular(rs(20))),
      child: const OrbiEmpty(
        mood: OrbiMood.normal,
        activity: OrbiActivity.resting,
        title: '리플레이할 기록이 없어요',
        subtitle: '집중 세션을 끝내면 여기에 하루가 펼쳐져요',
      ),
    );
  }
}

class _Timeline extends StatelessWidget {
  final List<Session> sessions;
  const _Timeline({required this.sessions});

  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    final colors = context.colors;
    final items = <Widget>[];
    for (var i = 0; i < sessions.length; i++) {
      final s = sessions[i];
      if (i > 0) {
        final gap = s.startTime - sessions[i - 1].endTime;
        if (gap >= 5 * 60000) {
          items.add(FadeSlideIn(index: i * 2, child: _BreakRow(ms: gap)));
        }
      }
      items.add(FadeSlideIn(
        index: i * 2 + 1,
        child: _TimelineRow(index: i + 1, session: s, last: i == sessions.length - 1),
      ));
    }
    return Container(
      padding: EdgeInsets.fromLTRB(rs(16), rs(18), rs(16), rs(8)),
      decoration: BoxDecoration(color: colors.surface, borderRadius: BorderRadius.circular(rs(20))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: EdgeInsets.only(left: rs(4), bottom: rs(14)),
          child: Text('타임라인', style: TextStyle(fontSize: rs(15), fontWeight: FontWeight.w800, color: colors.text)),
        ),
        ...items,
      ]),
    );
  }
}

class _TimelineRow extends StatelessWidget {
  final int index;
  final Session session;
  final bool last;
  const _TimelineRow({required this.index, required this.session, required this.last});

  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    final colors = context.colors;
    final s = session;
    final c = s.contract;
    final note = (s.noteText ?? '').trim().replaceAll('\n', ' ');
    final details = <String>[formatHmCoarse(s.durationMs)];
    if (c != null && c.targetCount != null && c.completedCount != null) {
      details.add('${c.completedCount}/${c.targetCount} ${c.unit ?? ''}'.trim());
    }

    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          width: rs(48),
          child: Padding(
            padding: EdgeInsets.only(top: rs(2)),
            child: Text(_hm(s.start),
                style: TextStyle(
                    fontSize: rs(12),
                    fontWeight: FontWeight.w700,
                    color: colors.textMuted,
                    fontFeatures: const [FontFeature.tabularFigures()])),
          ),
        ),
        SizedBox(
          width: rs(24),
          child: Column(children: [
            Container(
              width: rs(22),
              height: rs(22),
              decoration: BoxDecoration(color: colors.primary, shape: BoxShape.circle),
              alignment: Alignment.center,
              child: Text('$index',
                  style: TextStyle(fontSize: rs(11), fontWeight: FontWeight.w800, color: colors.onPrimary)),
            ),
            if (!last)
              Expanded(
                child: GrowIn(
                  value: 1,
                  duration: const Duration(milliseconds: 700),
                  builder: (_, t) => Align(
                    alignment: Alignment.topCenter,
                    child: FractionallySizedBox(
                      heightFactor: t,
                      child: Container(width: 2, color: colors.primary.withValues(alpha: 0.25)),
                    ),
                  ),
                ),
              ),
          ]),
        ),
        SizedBox(width: rs(12)),
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(bottom: rs(18)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(subjectOf(s), style: TextStyle(fontSize: rs(15), fontWeight: FontWeight.w800, color: colors.text)),
              SizedBox(height: rs(3)),
              Text(details.join(' · '), style: TextStyle(fontSize: rs(12), color: colors.textMuted)),
              if (c != null) ...[
                SizedBox(height: rs(8)),
                Container(
                  padding: EdgeInsets.symmetric(horizontal: rs(10), vertical: rs(8)),
                  decoration: BoxDecoration(color: colors.bg, borderRadius: BorderRadius.circular(rs(12))),
                  child: Row(children: [
                    AppIcon('contract', size: rs(14), color: c.fulfilled ? colors.primary : colors.textFaint),
                    SizedBox(width: rs(6)),
                    Expanded(
                      child: Text(c.objective,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: rs(12), color: colors.text, fontWeight: FontWeight.w600)),
                    ),
                    SizedBox(width: rs(6)),
                    Text(c.evaluated ? '${c.fulfillment}%' : '평가 전',
                        style: TextStyle(
                            fontSize: rs(12),
                            fontWeight: FontWeight.w800,
                            color: c.fulfilled ? colors.primary : colors.textFaint)),
                  ]),
                ),
              ] else if (note.isNotEmpty) ...[
                SizedBox(height: rs(4)),
                Text(note,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: rs(12), color: colors.textFaint, height: 1.4)),
              ],
            ]),
          ),
        ),
      ]),
    );
  }
}

class _BreakRow extends StatelessWidget {
  final int ms;
  const _BreakRow({required this.ms});
  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    final colors = context.colors;
    return Padding(
      padding: EdgeInsets.only(left: rs(48) + rs(36), bottom: rs(16)),
      child: Row(children: [
        Container(
          padding: EdgeInsets.symmetric(horizontal: rs(10), vertical: rs(5)),
          decoration: BoxDecoration(color: colors.bg, borderRadius: BorderRadius.circular(999)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            AppIcon('coffee', size: rs(13), color: colors.textFaint),
            SizedBox(width: rs(5)),
            Text('휴식 ${formatHmCoarse(ms)}',
                style: TextStyle(fontSize: rs(11), color: colors.textFaint, fontWeight: FontWeight.w600)),
          ]),
        ),
      ]),
    );
  }
}

/// Per-day (week/month) or per-month (year) bars, best one highlighted.
class _BucketsCard extends StatelessWidget {
  final StudyRecap recap;
  final ReplayPeriod period;
  const _BucketsCard({required this.recap, required this.period});

  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    final colors = context.colors;
    final b = recap.buckets;
    final maxV = b.fold<int>(1, (a, v) => v > a ? v : a);
    final best = b.indexOf(maxV);
    String label(int i) {
      if (period == ReplayPeriod.week) return const ['월', '화', '수', '목', '금', '토', '일'][i];
      if (period == ReplayPeriod.year) return '${i + 1}';
      return (i == 0 || (i + 1) % 5 == 0) ? '${i + 1}' : '';
    }

    return Container(
      padding: EdgeInsets.fromLTRB(rs(18), rs(18), rs(18), rs(14)),
      decoration: BoxDecoration(color: colors.surface, borderRadius: BorderRadius.circular(rs(20))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(period == ReplayPeriod.year ? '월별 공부 시간' : '일별 공부 시간',
            style: TextStyle(fontSize: rs(15), fontWeight: FontWeight.w800, color: colors.text)),
        SizedBox(height: rs(14)),
        SizedBox(
          height: rs(120),
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (var i = 0; i < b.length; i++)
              Expanded(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: b.length > 14 ? 1.5 : rs(4)),
                  child: GrowIn(
                    value: b[i] / maxV,
                    duration: Duration(milliseconds: 700 + i * 25),
                    builder: (_, t) => FractionallySizedBox(
                      heightFactor: t.clamp(0.03, 1.0),
                      alignment: Alignment.bottomCenter,
                      child: Container(
                        decoration: BoxDecoration(
                          color: b[i] == 0
                              ? colors.border
                              : i == best
                                  ? colors.primary
                                  : colors.primary.withValues(alpha: 0.35),
                          borderRadius: BorderRadius.circular(rs(4)),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ]),
        ),
        SizedBox(height: rs(6)),
        Row(children: [
          for (var i = 0; i < b.length; i++)
            Expanded(
              child: Text(label(i),
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.visible,
                  softWrap: false,
                  style: TextStyle(
                      fontSize: rs(10),
                      color: i == best ? colors.primary : colors.textFaint,
                      fontWeight: i == best ? FontWeight.w800 : FontWeight.w500)),
            ),
        ]),
      ]),
    );
  }
}

class _Highlights extends StatelessWidget {
  final StudyRecap recap;
  const _Highlights({required this.recap});

  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    final colors = context.colors;
    final r = recap;
    Widget tile(String icon, String label, String value, String sub) => Expanded(
          child: Container(
            padding: EdgeInsets.all(rs(14)),
            decoration: BoxDecoration(color: colors.surface, borderRadius: BorderRadius.circular(rs(18))),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                AppIcon(icon, size: rs(15), color: colors.primary),
                SizedBox(width: rs(5)),
                Text(label, style: TextStyle(fontSize: rs(11), color: colors.textFaint, fontWeight: FontWeight.w700)),
              ]),
              SizedBox(height: rs(8)),
              Text(value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: rs(17), fontWeight: FontWeight.w800, color: colors.text)),
              SizedBox(height: rs(2)),
              Text(sub,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: rs(11), color: colors.textFaint)),
            ]),
          ),
        );
    final bd = r.bestDay;
    return Column(children: [
      Row(children: [
        tile('sunny', '최고의 날', bd == null ? '—' : '${bd.month}/${bd.day} (${weekdayShort(bd)})',
            formatHmCoarse(r.bestDayMs)),
        SizedBox(width: rs(10)),
        tile('bolt', '골든 타임', r.goldenHour == null ? '—' : _hourLabel(r.goldenHour!), '가장 많이 집중한 시간대'),
      ]),
      SizedBox(height: rs(10)),
      Row(children: [
        tile('time', '최장 세션', formatHmCoarse(r.longest?.durationMs ?? 0),
            r.longest == null ? '—' : subjectOf(r.longest!)),
        SizedBox(width: rs(10)),
        tile('contract', '학습 계약', r.contracts == 0 ? '—' : '${r.contractsDone}/${r.contracts} 완수',
            r.contracts == 0 ? '계약을 맺고 시작해보세요' : '평균 달성률 ${r.avgFulfillment}%'),
      ]),
    ]);
  }
}

class _Subjects extends StatelessWidget {
  final StudyRecap recap;
  const _Subjects({required this.recap});

  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    final colors = context.colors;
    final list = recap.subjects.take(5).toList();
    final total = recap.totalMs == 0 ? 1 : recap.totalMs;
    return Container(
      padding: EdgeInsets.all(rs(18)),
      decoration: BoxDecoration(color: colors.surface, borderRadius: BorderRadius.circular(rs(20))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('과목별 시간', style: TextStyle(fontSize: rs(15), fontWeight: FontWeight.w800, color: colors.text)),
        SizedBox(height: rs(12)),
        for (var i = 0; i < list.length; i++)
          Padding(
            padding: EdgeInsets.only(bottom: rs(12)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Expanded(
                  child: Text(list[i].$1,
                      style: TextStyle(fontSize: rs(13), fontWeight: FontWeight.w700, color: colors.text)),
                ),
                Text('${formatHmCoarse(list[i].$2)} · ${(list[i].$2 * 100 / total).round()}%',
                    style: TextStyle(fontSize: rs(12), color: colors.textMuted, fontWeight: FontWeight.w600)),
              ]),
              SizedBox(height: rs(6)),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: GrowIn(
                  value: list[i].$2 / total,
                  duration: Duration(milliseconds: 800 + i * 120),
                  builder: (_, t) => LinearProgressIndicator(
                    value: t,
                    minHeight: rs(8),
                    backgroundColor: colors.bg,
                    color: colors.primary.withValues(alpha: 1 - i * 0.16),
                  ),
                ),
              ),
            ]),
          ),
      ]),
    );
  }
}

class _Milestones extends StatelessWidget {
  final List<Milestone> items;
  const _Milestones({required this.items});

  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    final colors = context.colors;
    return Container(
      padding: EdgeInsets.all(rs(18)),
      decoration: BoxDecoration(color: colors.surface, borderRadius: BorderRadius.circular(rs(20))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          AppIcon('trophy', size: rs(18), color: colors.warning),
          SizedBox(width: rs(8)),
          Text('달성한 마일스톤', style: TextStyle(fontSize: rs(15), fontWeight: FontWeight.w800, color: colors.text)),
        ]),
        SizedBox(height: rs(12)),
        for (var i = 0; i < items.length; i++)
          FadeSlideIn(
            index: i,
            child: Padding(
              padding: EdgeInsets.only(bottom: rs(10)),
              child: Row(children: [
                Container(
                  width: rs(38),
                  height: rs(38),
                  decoration: BoxDecoration(color: colors.primarySoft, borderRadius: BorderRadius.circular(rs(12))),
                  alignment: Alignment.center,
                  child: AppIcon(items[i].icon, size: rs(19), color: colors.primary),
                ),
                SizedBox(width: rs(12)),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(items[i].title,
                        style: TextStyle(fontSize: rs(14), fontWeight: FontWeight.w800, color: colors.text)),
                    Text(items[i].detail,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: rs(12), color: colors.textFaint)),
                  ]),
                ),
                Text('${items[i].at.month}/${items[i].at.day}',
                    style: TextStyle(fontSize: rs(12), color: colors.textMuted, fontWeight: FontWeight.w600)),
              ]),
            ),
          ),
      ]),
    );
  }
}

/// The image that gets shared: a compact navy recap card.
class _ShareCard extends StatelessWidget {
  final StudyRecap recap;
  final String title;
  final ReplayPeriod period;
  const _ShareCard({required this.recap, required this.title, required this.period});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final on = colors.onPrimary;
    final top = recap.subjects.isEmpty ? '—' : recap.subjects.first.$1;
    Widget row(String k, String v) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(children: [
            Text(k, style: TextStyle(fontSize: 13, color: onPrimaryAlpha(0.65))),
            const Spacer(),
            Text(v, style: TextStyle(fontSize: 14, color: on, fontWeight: FontWeight.w800)),
          ]),
        );
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [colors.primary, const Color(0xFF0C1C45)],
        ),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text('STUDY REPLAY',
            style: TextStyle(fontSize: 11, letterSpacing: 2, fontWeight: FontWeight.w700, color: onPrimaryAlpha(0.6))),
        const SizedBox(height: 4),
        Text(title, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: on)),
        const SizedBox(height: 18),
        Text(formatHmCoarse(recap.totalMs), style: TextStyle(fontSize: 44, fontWeight: FontWeight.w800, color: on)),
        Text('집중한 시간', style: TextStyle(fontSize: 13, color: onPrimaryAlpha(0.7))),
        const SizedBox(height: 18),
        row('세션', '${recap.sessions.length}회'),
        if (period != ReplayPeriod.day) row('공부한 날', '${recap.activeDays}일'),
        row('가장 많이 공부한 과목', top),
        if (recap.contracts > 0) row('지킨 학습 계약', '${recap.contractsDone}/${recap.contracts}'),
        const SizedBox(height: 6),
        Text('Track your growth, not just your hours.',
            style: TextStyle(fontSize: 11, color: onPrimaryAlpha(0.5), fontStyle: FontStyle.italic)),
      ]),
    );
  }
}
