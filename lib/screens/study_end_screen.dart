// app/study-end.tsx — "공부 완료!" with three sub-screens:
//   end   → choose 정리하기 (write note) or 나중에 하기 (later)
//   later → confirmation that the time was saved
//   note  → subject, note text, up to 6 photos, public/private, → AI summary
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../services/storage.dart';
import '../theme/themes.dart';
import '../utils/format.dart';
import '../widgets/app_icon.dart';
import '../widgets/common.dart';
import '../services/insights.dart';
import '../widgets/motion.dart';
import '../widgets/timelapse_widgets.dart';
import 'summary_screen.dart';

const maxPhotos = 6;

class StudyEndArgs {
  final String sessionId;
  final int durationMs;
  final int startTime;
  final LearningContract? contract;
  final String? subject;
  const StudyEndArgs({
    required this.sessionId,
    required this.durationMs,
    required this.startTime,
    this.contract,
    this.subject,
  });
}

enum _Stage { end, later, note }

class StudyEndScreen extends StatefulWidget {
  final StudyEndArgs args;
  const StudyEndScreen({super.key, required this.args});
  @override
  State<StudyEndScreen> createState() => _StudyEndScreenState();
}

class _StudyEndScreenState extends State<StudyEndScreen> {
  _Stage _stage = _Stage.end;
  final _note = TextEditingController();
  final _subject = TextEditingController();
  bool _isPublic = false;
  List<String> _photos = [];

  // Learning-contract self-check.
  LearningContract? get _contract => widget.args.contract;
  int _done = 0; // completed count (when the contract has a target)
  int _percent = 0; // fulfilment when there is no target
  int _focus = 0; // 1..5, 0 = not rated
  bool _evaluated = false;
  bool _contractSaved = false;

  int get _fulfilment {
    final contract = _contract;
    if (contract == null) return 0;
    final target = contract.targetCount;
    if (target != null && target > 0) {
      return (_done * 100 / target).round().clamp(0, 100);
    }
    return _percent;
  }

  Future<void> _saveContract() async {
    final contract = _contract;
    if (contract == null || !_evaluated || _contractSaved) return;
    _contractSaved = true;
    await saveContract(
      widget.args.sessionId,
      contract.evaluate(
        completedCount: contract.targetCount != null ? _done : null,
        fulfillment: _fulfilment,
        focusRating: _focus == 0 ? null : _focus,
      ),
    );
  }

  DateTime get _start =>
      DateTime.fromMillisecondsSinceEpoch(widget.args.startTime);

  /// A personal record this session just set, if any (e.g. "최장 세션 신기록!").
  String? _record;

  Future<void> _checkRecords() async {
    final all = await getSessions();
    final others = all.where((s) => s.id != widget.args.sessionId).toList();
    if (others.isEmpty || !mounted) return;
    final rec = personalRecords(others);
    final durationMs = widget.args.durationMs;
    String? r;
    if (durationMs >= 10 * 60000 && durationMs > rec.longestSessionMs) {
      r = '최장 세션 신기록이에요!';
    } else if (rec.bestDayMs > 0 &&
        rec.todayMs + durationMs > rec.bestDayMs &&
        rec.todayMs <= rec.bestDayMs) {
      r = '오늘이 최고의 하루가 됐어요!';
    }
    if (r != null) setState(() => _record = r);
  }

  /// The one-line cheer under the time: contract result first, then
  /// records, then how late / how long it was.
  String get _cheer {
    final durationMs = widget.args.durationMs;
    if (_contract != null && _evaluated) {
      final percent = _fulfilment;
      if (percent >= 100) return '약속을 지켰어요! 멋져요';
      if (percent >= 70) return '거의 다 왔어요!';
      if (percent > 0) return '다음엔 조금만 더 해봐요';
      return '괜찮아요, 다음엔 작게 시작해요';
    }
    final hour = DateTime.now().hour;
    if (hour >= 23 || hour < 5) return '늦게까지 고생했어요. 푹 쉬어요';
    if (durationMs < 5 * 60000) return '짧아도 시작이 반이에요!';
    if (durationMs >= 50 * 60000) {
      return '${formatHmCoarse(durationMs)} 집중, 대단해요!';
    }
    return '오늘도 한 걸음 나아갔어요';
  }

  @override
  void initState() {
    super.initState();
    _checkRecords();
    _note.addListener(() => setState(() {}));
    final sub = widget.args.contract?.subject ?? widget.args.subject;
    if (sub != null) _subject.text = sub;
  }

  @override
  void dispose() {
    _note.dispose();
    _subject.dispose();
    super.dispose();
  }

  /// Saves time + photos (no note yet) so "나중에" never loses the session.
  Future<void> _savePending() async {
    try {
      await saveSession(
        id: widget.args.sessionId,
        startTime: widget.args.startTime,
        durationMs: widget.args.durationMs,
        photoUris: _photos,
        subject: _contract?.subject ?? widget.args.subject,
      );
    } catch (e) {
      debugPrint('failed to save pending session: $e');
    }
  }

  Future<void> _openCamera() async {
    final result = await context.push<List<String>>('/camera', extra: _photos);
    if (result != null && mounted) {
      setState(() {
        _photos = result.take(maxPhotos).toList();
        _stage = _Stage.note;
      });
    }
  }

  void _toSummary() {
    context.go(
      '/summary',
      extra: SummaryArgs(
        sessionId: widget.args.sessionId,
        noteText: _note.text,
        durationMs: widget.args.durationMs,
        startTime: widget.args.startTime,
        photoUris: _photos,
        subject: _subject.text,
        isPublic: _isPublic,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_stage == _Stage.note) {
          setState(() => _stage = _Stage.end);
        } else {
          _saveContract();
          context.go('/');
        }
      },
      child: Scaffold(
        backgroundColor: colors.bg,
        body: SafeArea(
          child: switch (_stage) {
            _Stage.end => _buildEnd(context),
            _Stage.later => _buildLater(context),
            _Stage.note => _buildNote(context),
          },
        ),
      ),
    );
  }

  Widget _buildEnd(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final colors = context.colors;

    Widget choice({
      required bool primary,
      required String icon,
      required String label,
      required String desc,
      required VoidCallback onTap,
    }) => Expanded(
      child: Tap(
        activeOpacity: 0.85,
        onTap: onTap,
        child: Container(
          padding: EdgeInsets.symmetric(
            vertical: scaled(22),
            horizontal: scaled(12),
          ),
          decoration: BoxDecoration(
            color: primary ? colors.primary : colors.surface,
            borderRadius: BorderRadius.circular(kSharp),
          ),
          child: Column(
            children: [
              AppIcon(
                icon,
                size: scaled(26),
                color: primary ? colors.onPrimary : colors.textMuted,
              ),
              SizedBox(height: scaled(8)),
              Text(
                label,
                style: TextStyle(
                  fontSize: scaled(14),
                  fontWeight: FontWeight.bold,
                  color: primary ? colors.onPrimary : colors.text,
                ),
              ),
              SizedBox(height: scaled(8)),
              Text(
                desc,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: scaled(11),
                  height: 15 / 11,
                  color: primary ? onPrimaryAlpha(0.7) : colors.textFaint,
                ),
              ),
            ],
          ),
        ),
      ),
    );

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(scaled(24), 0, scaled(24), scaled(48)),
      child: Column(
        children: [
          SizedBox(height: scaled(16)),
          FadeSlideIn(child: _buildResultBlock(scaled, colors)),
          TimelapseResultCard(sessionId: widget.args.sessionId),
          if (_contract != null) ...[
            SizedBox(height: scaled(16)),
            FadeSlideIn(index: 1, child: _buildContractCheck(scaled, colors)),
          ],
          SizedBox(height: scaled(28)),
          Text(
            '지금 바로 정리하시겠어요?',
            style: TextStyle(
              fontSize: scaled(13),
              color: colors.textFaint,
              fontWeight: FontWeight.w500,
            ),
          ),
          SizedBox(height: scaled(14)),
          Row(
            children: [
              choice(
                primary: true,
                icon: 'book-outline',
                label: '정리하기',
                desc: '복습 노트 & AI 요약',
                onTap: () {
                  _saveContract();
                  setState(() => _stage = _Stage.note);
                },
              ),
              SizedBox(width: scaled(12)),
              choice(
                primary: false,
                icon: 'time-outline',
                label: '나중에 하기',
                desc: '알림으로 나중에 안내',
                onTap: () {
                  _savePending();
                  _saveContract();
                  setState(() => _stage = _Stage.later);
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// The big blue block at the top: "공부 완료" tag, the session time
  /// counting up, start–end clock times and a one-line cheer.
  Widget _buildResultBlock(ScreenScale scaled, ThemePalette colors) {
    final end = _start.add(Duration(milliseconds: widget.args.durationMs));
    final subject = _contract?.subject ?? widget.args.subject;
    final record = _record;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(
        scaled(22),
        scaled(22),
        scaled(22),
        scaled(24),
      ),
      decoration: BoxDecoration(
        color: colors.primary,
        borderRadius: BorderRadius.circular(scaled(20)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Yellow tag; swaps to the record text when a record was set.
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 300),
            child: _Tag(
              key: ValueKey(record),
              text: record ?? '공부 완료',
              color: colors.secondary,
              textColor: colors.onSecondary,
            ),
          ),
          SizedBox(height: scaled(18)),
          CountUp(
            value: widget.args.durationMs,
            duration: const Duration(milliseconds: 1100),
            format: (v) => formatMs(v.round()),
            style: TextStyle(
              fontSize: scaled(52).clamp(0, 64),
              fontWeight: FontWeight.w900,
              color: colors.onPrimary,
              height: 1,
              letterSpacing: -1,
            ),
          ),
          SizedBox(height: scaled(10)),
          // Yellow bar that grows in under the time.
          GrowIn(
            value: 1,
            duration: const Duration(milliseconds: 700),
            builder: (_, v) => Container(
              width: scaled(56) * v,
              height: scaled(6),
              color: colors.secondary,
            ),
          ),
          SizedBox(height: scaled(14)),
          Text(
            [
              '${formatClock(_start)} – ${formatClock(end)}',
              if (subject != null && subject.isNotEmpty) subject,
            ].join('  ·  '),
            style: TextStyle(
              fontSize: scaled(13),
              fontWeight: FontWeight.w600,
              color: onPrimaryAlpha(0.75),
            ),
          ),
          SizedBox(height: scaled(18)),
          Container(height: 1, color: onPrimaryAlpha(0.18)),
          SizedBox(height: scaled(16)),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            child: Text(
              _cheer,
              key: ValueKey(_cheer),
              style: TextStyle(
                fontSize: scaled(17),
                fontWeight: FontWeight.w800,
                color: colors.onPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildContractCheck(ScreenScale scaled, ThemePalette colors) {
    final contract = _contract!;
    final percent = _fulfilment;
    final hasTarget = (contract.targetCount ?? 0) > 0;
    final label = TextStyle(
      fontSize: scaled(11),
      color: colors.textFaint,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.5,
    );
    void touch(VoidCallback f) => setState(() {
      f();
      _evaluated = true;
      _contractSaved = false;
    });

    final String verdict;
    if (!_evaluated) {
      verdict = '얼마나 지켰는지 알려주세요';
    } else if (percent >= 100) {
      verdict = '계약 완수! 약속을 모두 지켰어요';
    } else if (percent >= 70) {
      verdict = '계약의 $percent%를 지켰어요. 거의 다 왔어요';
    } else if (percent > 0) {
      verdict = '계약의 $percent%를 지켰어요';
    } else {
      verdict = '이번엔 시작하지 못했어요. 다음엔 목표를 작게 잡아봐요';
    }

    return Container(
      padding: EdgeInsets.all(scaled(18)),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(kSharp),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              AppIcon('contract', size: scaled(16), color: colors.primary),
              SizedBox(width: scaled(6)),
              Text('학습 계약 평가', style: label),
              const Spacer(),
              if ((contract.subject ?? '').isNotEmpty)
                Text(
                  contract.subject!,
                  style: TextStyle(
                    fontSize: scaled(12),
                    fontWeight: FontWeight.w700,
                    color: colors.primary,
                  ),
                ),
            ],
          ),
          SizedBox(height: scaled(8)),
          Text(
            contract.objective,
            style: TextStyle(
              fontSize: scaled(17),
              fontWeight: FontWeight.w800,
              color: colors.text,
              height: 1.3,
            ),
          ),
          if (contract.estimatedMs != null) ...[
            SizedBox(height: scaled(4)),
            Text(
              '예상 ${formatHmCoarse(contract.estimatedMs!)} · 실제 ${formatHmCoarse(widget.args.durationMs)}',
              style: TextStyle(fontSize: scaled(12), color: colors.textFaint),
            ),
          ],
          SizedBox(height: scaled(16)),
          Row(
            children: [
              SizedBox(
                width: scaled(84),
                height: scaled(84),
                child: TweenAnimationBuilder<double>(
                  tween: Tween(end: percent / 100),
                  duration: const Duration(milliseconds: 500),
                  curve: Curves.easeOutCubic,
                  builder: (_, v, _) => CustomPaint(
                    painter: RingPainter(
                      progress: v,
                      track: colors.border,
                      color: percent >= 100
                          ? colors.primaryDark
                          : colors.primary,
                      strokeWidth: scaled(7),
                      radius: scaled(84) / 2 - scaled(5),
                    ),
                    child: Center(
                      child: Text(
                        '${(v * 100).round()}%',
                        style: TextStyle(
                          fontSize: scaled(17),
                          fontWeight: FontWeight.w800,
                          color: colors.text,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              SizedBox(width: scaled(16)),
              Expanded(
                child: hasTarget
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('완료한 ${contract.unit ?? '개수'}', style: label),
                          SizedBox(height: scaled(6)),
                          Row(
                            children: [
                              _RoundBtn(
                                icon: 'remove',
                                onTap: _done == 0
                                    ? null
                                    : () => touch(() => _done--),
                              ),
                              Expanded(
                                child: Text.rich(
                                  TextSpan(
                                    children: [
                                      TextSpan(
                                        text: '$_done',
                                        style: TextStyle(
                                          fontSize: scaled(24),
                                          fontWeight: FontWeight.w800,
                                          color: colors.text,
                                        ),
                                      ),
                                      TextSpan(
                                        text: ' / ${contract.targetCount}',
                                        style: TextStyle(
                                          fontSize: scaled(15),
                                          fontWeight: FontWeight.w600,
                                          color: colors.textFaint,
                                        ),
                                      ),
                                    ],
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                              ),
                              _RoundBtn(
                                icon: 'add',
                                onTap: () => touch(() => _done++),
                              ),
                            ],
                          ),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('달성도', style: label),
                          SizedBox(height: scaled(8)),
                          Wrap(
                            spacing: scaled(6),
                            runSpacing: scaled(6),
                            children: [
                              for (final v in const [0, 25, 50, 75, 100])
                                Tap(
                                  activeOpacity: 0.85,
                                  onTap: () => touch(() => _percent = v),
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 200),
                                    padding: EdgeInsets.symmetric(
                                      horizontal: scaled(10),
                                      vertical: scaled(7),
                                    ),
                                    decoration: BoxDecoration(
                                      color: _evaluated && _percent == v
                                          ? colors.primary
                                          : colors.bg,
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      '$v%',
                                      style: TextStyle(
                                        fontSize: scaled(12),
                                        fontWeight: FontWeight.w700,
                                        color: _evaluated && _percent == v
                                            ? colors.onPrimary
                                            : colors.textMuted,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
              ),
            ],
          ),
          SizedBox(height: scaled(14)),
          Row(
            children: [
              Text('집중도', style: label),
              SizedBox(width: scaled(10)),
              for (var i = 1; i <= 5; i++)
                GestureDetector(
                  onTap: () => touch(() => _focus = i),
                  child: Padding(
                    padding: EdgeInsets.only(right: scaled(2)),
                    child: AnimatedScale(
                      scale: _focus >= i ? 1.1 : 1,
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOutBack,
                      child: AppIcon(
                        _focus >= i ? 'star' : 'star-border',
                        size: scaled(24),
                        color: _focus >= i ? colors.warning : colors.textFaint,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          SizedBox(height: scaled(12)),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            child: Container(
              key: ValueKey(verdict),
              width: double.infinity,
              padding: EdgeInsets.symmetric(
                horizontal: scaled(12),
                vertical: scaled(10),
              ),
              decoration: BoxDecoration(
                color: percent >= 100 && _evaluated
                    ? colors.primary
                    : colors.primarySoft,
                borderRadius: BorderRadius.circular(kSharp),
              ),
              child: Text(
                verdict,
                style: TextStyle(
                  fontSize: scaled(13),
                  fontWeight: FontWeight.w700,
                  color: percent >= 100 && _evaluated
                      ? colors.onPrimary
                      : colors.primary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// "나중에 하기": big headline, the saved session as a blue block with a
  /// yellow "노트 미작성" tag, then 홈으로 / 지금 정리하기 at the bottom.
  Widget _buildLater(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final colors = context.colors;
    final end = _start.add(Duration(milliseconds: widget.args.durationMs));
    final subject = _contract?.subject ?? widget.args.subject;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        scaled(24),
        scaled(40),
        scaled(24),
        scaled(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FadeSlideIn(
            child: Text(
              '알겠어요,\n나중에 할게요',
              style: TextStyle(
                fontSize: scaled(32).clamp(0, 40),
                fontWeight: FontWeight.w900,
                color: colors.text,
                height: 1.2,
                letterSpacing: -0.5,
              ),
            ),
          ),
          SizedBox(height: scaled(12)),
          FadeSlideIn(
            index: 1,
            child: Text(
              '공부 기록은 저장했어요.\n노트는 기록 탭에서 언제든 쓸 수 있어요.',
              style: TextStyle(
                fontSize: scaled(15),
                color: colors.textMuted,
                height: 1.5,
              ),
            ),
          ),
          SizedBox(height: scaled(28)),
          FadeSlideIn(
            index: 2,
            child: Container(
              padding: EdgeInsets.all(scaled(22)),
              decoration: BoxDecoration(
                color: colors.primary,
                borderRadius: BorderRadius.circular(scaled(20)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        '오늘 공부',
                        style: TextStyle(
                          fontSize: scaled(14),
                          fontWeight: FontWeight.w700,
                          color: onPrimaryAlpha(0.75),
                        ),
                      ),
                      const Spacer(),
                      // The tag drops in a moment after the block.
                      GrowIn(
                        value: 1,
                        duration: const Duration(milliseconds: 600),
                        curve: Curves.easeOutBack,
                        builder: (_, v) => Transform.scale(
                          scale: v,
                          child: _Tag(
                            text: '노트 미작성',
                            color: colors.secondary,
                            textColor: colors.onSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: scaled(14)),
                  CountUp(
                    value: widget.args.durationMs,
                    format: (v) => formatMs(v.round()),
                    style: TextStyle(
                      fontSize: scaled(44).clamp(0, 56),
                      fontWeight: FontWeight.w900,
                      color: colors.onPrimary,
                      height: 1,
                      letterSpacing: -1,
                    ),
                  ),
                  SizedBox(height: scaled(12)),
                  Text(
                    [
                      '${formatClock(_start)} – ${formatClock(end)}',
                      if (subject != null && subject.isNotEmpty) subject,
                    ].join('  ·  '),
                    style: TextStyle(
                      fontSize: scaled(13),
                      fontWeight: FontWeight.w600,
                      color: onPrimaryAlpha(0.75),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const Spacer(),
          FadeSlideIn(
            index: 3,
            child: _PrimaryButton(label: '홈으로', onTap: () => context.go('/')),
          ),
          SizedBox(height: scaled(10)),
          FadeSlideIn(
            index: 4,
            child: Tap(
              activeOpacity: 0.85,
              onTap: () => setState(() => _stage = _Stage.note),
              child: Container(
                padding: EdgeInsets.all(scaled(18)),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: colors.surface,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '지금 정리하기',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: scaled(16).clamp(0, 20),
                    color: colors.text,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNote(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final colors = context.colors;
    final width = MediaQuery.sizeOf(context).width;
    final gap = scaled(10);
    final tile = ((width - scaled(24) * 2 - gap * 2) / 3).floorToDouble();
    final labelStyle = TextStyle(
      fontSize: scaled(11),
      color: colors.textFaint,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.5,
    );
    final hasNote = _note.text.trim().isNotEmpty;

    Widget visibility(bool value, String icon, String label) {
      final active = _isPublic == value;
      return Expanded(
        child: Tap(
          onTap: () => setState(() => _isPublic = value),
          child: Container(
            padding: EdgeInsets.symmetric(vertical: scaled(14)),
            decoration: BoxDecoration(
              color: active ? colors.primary : colors.surface,
              border: Border.all(
                color: active ? colors.primary : colors.border,
              ),
              borderRadius: BorderRadius.circular(kSharp),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AppIcon(
                  icon,
                  size: 18,
                  color: active ? colors.onPrimary : colors.text,
                ),
                SizedBox(width: scaled(8)),
                Text(
                  label,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: active ? colors.onPrimary : colors.text,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(scaled(24), 0, scaled(24), scaled(48)),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(height: scaled(16)),
          Align(
            alignment: Alignment.centerLeft,
            child: Tap(
              onTap: () => setState(() => _stage = _Stage.end),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppIcon(
                    'chevron-back',
                    size: scaled(16),
                    color: colors.primary,
                  ),
                  SizedBox(width: scaled(4)),
                  Text(
                    '뒤로',
                    style: TextStyle(
                      fontSize: scaled(14),
                      fontWeight: FontWeight.w600,
                      color: colors.primary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          SizedBox(height: scaled(24)),
          Text(
            '복습 노트 작성',
            style: TextStyle(
              fontSize: scaled(24).clamp(0, 30),
              fontWeight: FontWeight.bold,
              color: colors.text,
            ),
          ),
          SizedBox(height: scaled(4)),
          Text(
            '${formatKDate(_start)} · 오늘 공부',
            style: TextStyle(fontSize: scaled(13), color: colors.textFaint),
          ),
          SizedBox(height: scaled(20)),
          Text('과목', style: labelStyle),
          SizedBox(height: scaled(8)),
          Container(
            padding: EdgeInsets.symmetric(
              horizontal: scaled(16),
              vertical: scaled(4),
            ),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(kSharp),
            ),
            child: TextField(
              controller: _subject,
              maxLength: 20,
              style: TextStyle(
                fontSize: scaled(14),
                color: colors.text,
                fontWeight: FontWeight.w600,
              ),
              decoration: InputDecoration(
                border: InputBorder.none,
                counterText: '',
                hintText: '과목을 입력하세요',
                hintStyle: TextStyle(color: colors.textFaint),
              ),
            ),
          ),
          SizedBox(height: scaled(20)),
          Container(
            padding: EdgeInsets.all(scaled(16)),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(kSharp),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ConstrainedBox(
                  constraints: BoxConstraints(minHeight: scaled(200)),
                  child: TextField(
                    controller: _note,
                    maxLines: null,
                    minLines: 8,
                    style: TextStyle(
                      fontSize: scaled(15),
                      color: colors.text,
                      height: 24 / 15,
                    ),
                    decoration: InputDecoration(
                      isCollapsed: true,
                      border: InputBorder.none,
                      hintText: '오늘 공부한 내용을 자유롭게 입력하세요. AI가 핵심 내용을 요약해드려요.',
                      hintMaxLines: 3,
                      hintStyle: TextStyle(color: colors.textFaint),
                    ),
                  ),
                ),
                SizedBox(height: scaled(8)),
                Text(
                  '${_note.text.length}자',
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    fontSize: scaled(11),
                    color: colors.textFaint,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: scaled(16)),
          Text('사진 (${_photos.length} / $maxPhotos)', style: labelStyle),
          SizedBox(height: scaled(8)),
          Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              for (var i = 0; i < _photos.length; i++)
                SizedBox(
                  width: tile,
                  height: tile,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(kSharp),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        GestureDetector(
                          onTap: () => showPhotoPreview(context, _photos[i]),
                          child: PhotoImage(_photos[i]),
                        ),
                        Positioned(
                          top: scaled(6),
                          right: scaled(6),
                          child: GestureDetector(
                            onTap: () => setState(() => _photos.removeAt(i)),
                            child: Container(
                              width: scaled(24),
                              height: scaled(24),
                              decoration: const BoxDecoration(
                                color: Color.fromRGBO(0, 0, 0, 0.7),
                                shape: BoxShape.circle,
                              ),
                              alignment: Alignment.center,
                              child: AppIcon(
                                'close',
                                size: scaled(14),
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              if (_photos.length < maxPhotos)
                Tap(
                  activeOpacity: 0.75,
                  onTap: _openCamera,
                  child: _DashedTile(
                    size: tile,
                    radius: scaled(14),
                    color: colors.border,
                    fill: colors.surface,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        AppIcon(
                          'add',
                          size: scaled(28),
                          color: colors.textFaint,
                        ),
                        SizedBox(height: scaled(4)),
                        Text(
                          '사진 추가',
                          style: TextStyle(
                            fontSize: scaled(11),
                            color: colors.textFaint,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          SizedBox(height: scaled(16) + scaled(8)),
          Row(
            children: [
              visibility(false, 'lock', '비공개'),
              SizedBox(width: scaled(12)),
              visibility(true, 'globe', '공개'),
            ],
          ),
          SizedBox(height: scaled(12) + scaled(8)),
          Opacity(
            opacity: hasNote ? 1 : 0.4,
            child: _PrimaryButton(
              label: 'AI로 요약하기',
              onTap: hasNote ? _toSummary : null,
              shadow: hasNote,
            ),
          ),
        ],
      ),
    );
  }
}

class _RoundBtn extends StatelessWidget {
  final String icon;
  final VoidCallback? onTap;
  const _RoundBtn({required this.icon, this.onTap});
  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final colors = context.colors;
    return Tap(
      activeOpacity: 0.8,
      onTap: onTap,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 160),
        opacity: onTap == null ? 0.35 : 1,
        child: Container(
          width: scaled(34),
          height: scaled(34),
          decoration: BoxDecoration(color: colors.bg, shape: BoxShape.circle),
          alignment: Alignment.center,
          child: AppIcon(icon, size: scaled(18), color: colors.primary),
        ),
      ),
    );
  }
}

class _PrimaryButton extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final bool shadow;
  const _PrimaryButton({required this.label, this.onTap, this.shadow = false});
  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final colors = context.colors;
    return Tap(
      activeOpacity: 0.85,
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: EdgeInsets.all(scaled(18)),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: colors.primary,
          borderRadius: BorderRadius.circular(999),
          boxShadow: shadow ? primaryShadow(colors.primary) : null,
        ),
        child: Text(
          label,
          style: TextStyle(
            color: colors.onPrimary,
            fontWeight: FontWeight.bold,
            fontSize: scaled(16).clamp(0, 20),
          ),
        ),
      ),
    );
  }
}

/// Dashed-border "사진 추가" tile.
class _DashedTile extends StatelessWidget {
  final double size;
  final double radius;
  final Color color;
  final Color fill;
  final Widget child;
  const _DashedTile({
    required this.size,
    required this.radius,
    required this.color,
    required this.fill,
    required this.child,
  });
  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _DashPainter(radius: radius, color: color, fill: fill),
    child: SizedBox(width: size, height: size, child: child),
  );
}

class _DashPainter extends CustomPainter {
  final double radius;
  final Color color;
  final Color fill;
  _DashPainter({required this.radius, required this.color, required this.fill});
  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    );
    canvas.drawRRect(rrect, Paint()..color = fill);
    final path = Path()..addRRect(rrect.deflate(1));
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    for (final metric in path.computeMetrics()) {
      var d = 0.0;
      while (d < metric.length) {
        canvas.drawPath(metric.extractPath(d, d + 6), paint);
        d += 10;
      }
    }
  }

  @override
  bool shouldRepaint(_DashPainter old) =>
      old.color != color || old.fill != fill;
}

/// A small solid label, e.g. the yellow "공부 완료" tag.
class _Tag extends StatelessWidget {
  final String text;
  final Color color;
  final Color textColor;
  const _Tag({
    super.key,
    required this.text,
    required this.color,
    required this.textColor,
  });

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: scaled(12),
        vertical: scaled(6),
      ),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: scaled(13),
          fontWeight: FontWeight.w800,
          color: textColor,
        ),
      ),
    );
  }
}
