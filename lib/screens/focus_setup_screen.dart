// 집중 준비: full-page setup before a focus session (replaces the old start
// sheet). Mode, time, subject, and two option rows — 학습 계약 and 집중
// 타임랩스 — that each open their own page, with 시작하기 pinned at the
// bottom. Pops with the [FocusArgs] to start, or null if closed.
import 'package:flutter/material.dart';

import '../services/active_session.dart';
import '../services/storage.dart';
import '../services/timelapse.dart';
import '../theme/themes.dart';
import '../utils/format.dart';
import '../widgets/app_icon.dart';
import '../widgets/common.dart';
import '../widgets/duration_picker.dart';
import 'focus_screen.dart';

Future<FocusArgs?> openFocusSetup(
  BuildContext context, {
  List<String> recentSubjects = const [],
}) => Navigator.of(context, rootNavigator: true).push<FocusArgs>(
  MaterialPageRoute(
    builder: (_) => FocusSetupScreen(recentSubjects: recentSubjects),
  ),
);

const _units = ['문제', '페이지', '개념', '강의'];
const _estimates = [30, 45, 60, 90, 120];
const _quickMinutes = [25, 50, 60, 120];
const _minTimerMs = 60 * 1000;

String _minLabel(int m) =>
    m < 60 ? '$m분' : (m % 60 == 0 ? '${m ~/ 60}시간' : '${m ~/ 60}시간 ${m % 60}분');

/// Contract fields, edited on their own page.
class _ContractDraft {
  bool on = false;
  String objective = '';
  int count = 0;
  String unit = _units.first;
  int estMin = 60;
}

class FocusSetupScreen extends StatefulWidget {
  final List<String> recentSubjects;
  const FocusSetupScreen({super.key, this.recentSubjects = const []});

  @override
  State<FocusSetupScreen> createState() => _FocusSetupScreenState();
}

class _FocusSetupScreenState extends State<FocusSetupScreen> {
  FocusMode _mode = FocusMode.stopwatch;
  int _timerMs = 50 * 60000;
  final _subject = TextEditingController();
  final _draft = _ContractDraft();
  FaceMask _mask = FaceMask.none;

  @override
  void initState() {
    super.initState();
    _subject.addListener(() => setState(() {}));
    if (timelapseSupported) {
      faceMaskPreferred().then((v) {
        if (mounted) setState(() => _mask = v);
      });
    }
  }

  @override
  void dispose() {
    _subject.dispose();
    super.dispose();
  }

  bool get _canStart =>
      (_mode == FocusMode.stopwatch || _timerMs >= _minTimerMs) &&
      (!_draft.on || _draft.objective.trim().isNotEmpty);

  void _start() {
    final sub = _subject.text.trim();
    final contract = _draft.on
        ? LearningContract(
            objective: _draft.objective.trim(),
            subject: sub.isEmpty ? null : sub,
            targetCount: _draft.count > 0 ? _draft.count : null,
            unit: _draft.count > 0 ? _draft.unit : null,
            estimatedMs: _mode == FocusMode.timer
                ? _timerMs
                : _draft.estMin * 60000,
          )
        : null;
    Navigator.of(context).pop(
      FocusArgs(
        sessionId: DateTime.now().millisecondsSinceEpoch.toString(),
        mode: _mode,
        targetMs: _mode == FocusMode.timer ? _timerMs : null,
        contract: contract,
        faceMask: _mask,
        subject: sub.isEmpty ? null : sub,
      ),
    );
  }

  Future<void> _pickExactTime() async {
    // Split the timer into hours, minutes and seconds for the wheels.
    var hours = _timerMs ~/ 3600000;
    var minutes = (_timerMs % 3600000) ~/ 60000;
    var seconds = (_timerMs % 60000) ~/ 1000;
    final confirmed = await showAppSheet<bool>(
      context,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          final colors = sheetContext.colors;
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '시간 설정',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: colors.text,
                ),
              ),
              const SizedBox(height: 16),
              TimeWheelPicker(
                hours: hours,
                minutes: minutes,
                seconds: seconds,
                scaled: ScreenScale.of(sheetContext),
                onChanged: (newHours, newMinutes, newSeconds) =>
                    setSheetState(() {
                      hours = newHours;
                      minutes = newMinutes;
                      seconds = newSeconds;
                    }),
              ),
              const SizedBox(height: 20),
              _PrimaryButton(
                label: '확인',
                onTap: () => Navigator.of(sheetContext).pop(true),
              ),
            ],
          );
        },
      ),
    );
    if (confirmed == true && mounted) {
      setState(() => _timerMs = (hours * 3600 + minutes * 60 + seconds) * 1000);
    }
  }

  Future<void> _openContract() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _ContractPage(
          draft: _draft,
          timerMs: _mode == FocusMode.timer ? _timerMs : null,
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> _openTimelapse() async {
    final chosenMask = await Navigator.of(context).push<FaceMask>(
      MaterialPageRoute(builder: (_) => _TimelapsePage(mask: _mask)),
    );
    if (chosenMask != null && mounted) {
      setState(() => _mask = chosenMask);
      setFaceMaskPreferred(chosenMask);
    }
  }

  /// "1:05:00", or "25:00" when it's under an hour.
  String _clock(int ms) {
    final totalSeconds = ms ~/ 1000;
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;
    if (hours > 0) return '$hours:${two(minutes)}:${two(seconds)}';
    return '${two(minutes)}:${two(seconds)}';
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isTimer = _mode == FocusMode.timer;
    final sectionLabel = TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.w800,
      color: colors.textFaint,
    );

    return Scaffold(
      backgroundColor: colors.bg,
      body: SafeArea(
        child: Column(
          children: [
            _TopBar(
              title: '집중 준비',
              icon: Icons.close_rounded,
              onBack: () => Navigator.of(context).pop(),
            ),
            Expanded(
              child: ListView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(22, 12, 22, 24),
                children: [
                  _Segmented(
                    left: '스톱워치',
                    right: '타이머',
                    rightOn: isTimer,
                    onChanged: (r) => setState(
                      () => _mode = r ? FocusMode.timer : FocusMode.stopwatch,
                    ),
                  ),
                  const SizedBox(height: 30),
                  Tap(
                    onTap: isTimer ? _pickExactTime : null,
                    child: Column(
                      children: [
                        FittedBox(
                          child: Text(
                            isTimer ? _clock(_timerMs) : '00:00',
                            style: TextStyle(
                              fontSize: 72,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -3,
                              height: 1,
                              color: colors.text,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          isTimer
                              ? (_timerMs < _minTimerMs
                                    ? '최소 1분 이상 설정해주세요'
                                    : '탭해서 직접 정하기')
                              : '시간 제한 없이 재요',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: isTimer && _timerMs < _minTimerMs
                                ? colors.danger
                                : colors.textFaint,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  AnimatedOpacity(
                    duration: const Duration(milliseconds: 200),
                    opacity: isTimer ? 1 : 0,
                    child: IgnorePointer(
                      ignoring: !isTimer,
                      child: Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final m in _quickMinutes)
                            _Pill(
                              label: _minLabel(m),
                              selected: _timerMs == m * 60000,
                              onTap: () => setState(() => _timerMs = m * 60000),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 30),
                  Text('무엇을 공부하나요', style: sectionLabel),
                  const SizedBox(height: 8),
                  _Field(
                    controller: _subject,
                    hint: '과목 (예: 수학)',
                    icon: Icons.edit_rounded,
                    max: 20,
                  ),
                  if (widget.recentSubjects.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final s in widget.recentSubjects)
                          _Pill(
                            label: s,
                            small: true,
                            selected: _subject.text.trim() == s,
                            onTap: () => setState(() => _subject.text = s),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 28),
                  Text('옵션', style: sectionLabel),
                  const SizedBox(height: 4),
                  _OptionRow(
                    icon: 'contract',
                    iconBg: colors.tint,
                    iconColor: colors.primary,
                    title: '학습 계약',
                    sub: _draft.on && _draft.objective.trim().isNotEmpty
                        ? _draft.objective.trim()
                        : '무엇을 해낼지 먼저 약속해요',
                    value: _draft.on ? '켜짐' : '꺼짐',
                    onTap: _openContract,
                  ),
                  if (timelapseSupported) ...[
                    Divider(height: 1, color: colors.border),
                    _OptionRow(
                      icon: 'timelapse',
                      iconBg: colors.secondary.withValues(alpha: 0.35),
                      iconColor: colors.text,
                      title: '집중 타임랩스',
                      sub: '15초 영상 · ${_mask.label}',
                      value: '켜짐',
                      onTap: _openTimelapse,
                    ),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 8, 22, 16),
              child: _PrimaryButton(
                label: _draft.on ? '계약하고 시작하기' : '시작하기',
                icon: Icons.play_arrow_rounded,
                onTap: _canStart ? _start : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── 학습 계약 page ──────────────────────────────────────────────────────────

class _ContractPage extends StatefulWidget {
  final _ContractDraft draft;
  final int? timerMs;
  const _ContractPage({required this.draft, this.timerMs});
  @override
  State<_ContractPage> createState() => _ContractPageState();
}

class _ContractPageState extends State<_ContractPage> {
  late final _objective = TextEditingController(text: widget.draft.objective);
  late int _count = widget.draft.count;
  late String _unit = widget.draft.unit;
  late int _estMin = widget.draft.estMin;

  @override
  void initState() {
    super.initState();
    _objective.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _objective.dispose();
    super.dispose();
  }

  void _save(bool on) {
    widget.draft
      ..on = on
      ..objective = _objective.text
      ..count = _count
      ..unit = _unit
      ..estMin = _estMin;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final label = TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.w800,
      color: colors.textFaint,
    );
    final ok = _objective.text.trim().isNotEmpty;

    return Scaffold(
      backgroundColor: colors.bg,
      body: SafeArea(
        child: Column(
          children: [
            _TopBar(
              title: '학습 계약',
              icon: Icons.arrow_back_rounded,
              onBack: () => Navigator.of(context).pop(),
            ),
            Expanded(
              child: ListView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(22, 16, 22, 24),
                children: [
                  Text(
                    '시간보다 무엇을\n해낼지 먼저 약속해요',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.6,
                      height: 1.35,
                      color: colors.text,
                    ),
                  ),
                  const SizedBox(height: 30),
                  Text('목표', style: label),
                  const SizedBox(height: 8),
                  _Field(
                    controller: _objective,
                    hint: '예: 확률 문제 20개 풀기',
                    max: 40,
                  ),
                  const SizedBox(height: 26),
                  Text('목표량 (선택)', style: label),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      _RoundBtn(
                        icon: Icons.remove_rounded,
                        onTap: _count == 0
                            ? null
                            : () => setState(
                                () => _count = (_count - (_count > 10 ? 5 : 1))
                                    .clamp(0, 999),
                              ),
                      ),
                      SizedBox(
                        width: 60,
                        child: Text(
                          _count == 0 ? '—' : '$_count',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            color: colors.text,
                          ),
                        ),
                      ),
                      _RoundBtn(
                        icon: Icons.add_rounded,
                        onTap: () => setState(
                          () => _count = (_count + (_count >= 10 ? 5 : 1))
                              .clamp(0, 999),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final u in _units)
                        _Pill(
                          label: u,
                          selected: _unit == u && _count > 0,
                          onTap: () => setState(() {
                            _unit = u;
                            if (_count == 0) _count = 10;
                          }),
                        ),
                    ],
                  ),
                  const SizedBox(height: 26),
                  Text('예상 시간', style: label),
                  const SizedBox(height: 8),
                  if (widget.timerMs != null)
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: colors.surface,
                        borderRadius: BorderRadius.circular(kSharp),
                      ),
                      child: Text(
                        '타이머 시간(${formatMs(widget.timerMs!)})으로 약속해요',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: colors.text,
                        ),
                      ),
                    )
                  else
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final e in _estimates)
                          _Pill(
                            label: _minLabel(e),
                            selected: _estMin == e,
                            onTap: () => setState(() => _estMin = e),
                          ),
                      ],
                    ),
                  if (widget.draft.on) ...[
                    const SizedBox(height: 28),
                    Center(
                      child: TextButton(
                        onPressed: () => _save(false),
                        child: Text(
                          '계약 없이 시작하기',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: colors.textFaint,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 8, 22, 16),
              child: _PrimaryButton(
                label: '계약하기',
                onTap: ok ? () => _save(true) : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── 집중 타임랩스 page ──────────────────────────────────────────────────────

class _TimelapsePage extends StatelessWidget {
  final FaceMask mask;
  const _TimelapsePage({required this.mask});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    Widget option(FaceMask m, Widget icon, String desc) {
      final sel = m == mask;
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Tap(
          onTap: () => Navigator.of(context).pop(m),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: sel ? colors.primary : colors.surface,
              borderRadius: BorderRadius.circular(kSharp),
            ),
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: sel ? Colors.white : colors.bg,
                    borderRadius: BorderRadius.circular(kSharp),
                  ),
                  alignment: Alignment.center,
                  child: icon,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        m.label,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: sel ? Colors.white : colors.text,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        desc,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: sel
                              ? Colors.white.withValues(alpha: 0.75)
                              : colors.textFaint,
                        ),
                      ),
                    ],
                  ),
                ),
                if (sel)
                  Icon(Icons.check_circle_rounded, color: colors.secondary),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: colors.bg,
      body: SafeArea(
        child: Column(
          children: [
            _TopBar(
              title: '집중 타임랩스',
              icon: Icons.arrow_back_rounded,
              onBack: () => Navigator.of(context).pop(),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(22, 16, 22, 24),
                children: [
                  Text(
                    '공부하는 모습을\n15초 영상으로 남겨요',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.6,
                      height: 1.35,
                      color: colors.text,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '세션이 시작되면 바꿀 수 없어요',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: colors.textFaint,
                    ),
                  ),
                  const SizedBox(height: 26),
                  Text(
                    '얼굴 가리기',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: colors.textFaint,
                    ),
                  ),
                  const SizedBox(height: 10),
                  option(
                    FaceMask.none,
                    Icon(Icons.face_rounded, color: colors.primary, size: 26),
                    '얼굴이 그대로 보여요',
                  ),
                  option(
                    FaceMask.blur,
                    Icon(
                      Icons.blur_on_rounded,
                      color: colors.primary,
                      size: 28,
                    ),
                    '얼굴을 흐리게 가려요',
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Small building blocks ──────────────────────────────────────────────────

class _TopBar extends StatelessWidget {
  final String title;
  final IconData icon;
  final VoidCallback onBack;
  const _TopBar({
    required this.title,
    required this.icon,
    required this.onBack,
  });
  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
      child: Row(
        children: [
          IconButton(
            onPressed: onBack,
            icon: Icon(icon, color: colors.text),
          ),
          Expanded(
            child: Text(
              title,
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
    );
  }
}

class _Segmented extends StatelessWidget {
  final String left, right;
  final bool rightOn;
  final ValueChanged<bool> onChanged;
  const _Segmented({
    required this.left,
    required this.right,
    required this.rightOn,
    required this.onChanged,
  });
  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    Widget seg(String t, bool on, bool value) => Expanded(
      child: Tap(
        activeOpacity: 0.85,
        onTap: () => onChanged(value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 12),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: on ? colors.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(kSharp - 3),
          ),
          child: Text(
            t,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: on ? Colors.white : colors.textFaint,
            ),
          ),
        ),
      ),
    );
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(kSharp),
      ),
      child: Row(
        children: [seg(left, !rightOn, false), seg(right, rightOn, true)],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  final String label;
  final bool selected, small;
  final VoidCallback onTap;
  const _Pill({
    required this.label,
    required this.selected,
    required this.onTap,
    this.small = false,
  });
  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Tap(
      activeOpacity: 0.85,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: EdgeInsets.symmetric(
          horizontal: small ? 12 : 16,
          vertical: small ? 8 : 11,
        ),
        decoration: BoxDecoration(
          color: selected ? colors.secondary : colors.surface,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: small ? 13 : 14,
            fontWeight: FontWeight.w800,
            color: selected ? colors.onSecondary : colors.text,
          ),
        ),
      ),
    );
  }
}

class _Field extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final IconData? icon;
  final int max;
  const _Field({
    required this.controller,
    required this.hint,
    required this.max,
    this.icon,
  });
  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(kSharp),
      ),
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(icon, size: 20, color: colors.textFaint),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: TextField(
              controller: controller,
              maxLength: max,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: colors.text,
              ),
              decoration: InputDecoration(
                isCollapsed: true,
                border: InputBorder.none,
                counterText: '',
                hintText: hint,
                hintStyle: TextStyle(
                  color: colors.textFaint,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OptionRow extends StatelessWidget {
  final String icon, title, sub, value;
  final Color iconBg, iconColor;
  final VoidCallback onTap;
  const _OptionRow({
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.title,
    required this.sub,
    required this.value,
    required this.onTap,
  });
  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Tap(
      activeOpacity: 0.7,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: iconBg,
                borderRadius: BorderRadius.circular(kSharp),
              ),
              alignment: Alignment.center,
              child: AppIcon(icon, size: 20, color: iconColor),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: colors.text,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    sub,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: colors.textFaint,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              value,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: colors.textFaint,
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: colors.textFaint),
          ],
        ),
      ),
    );
  }
}

class _RoundBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  const _RoundBtn({required this.icon, this.onTap});
  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Tap(
      activeOpacity: 0.8,
      onTap: onTap,
      child: Opacity(
        opacity: onTap == null ? 0.35 : 1,
        child: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: colors.surface,
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: colors.primary),
        ),
      ),
    );
  }
}

class _PrimaryButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  const _PrimaryButton({required this.label, this.icon, this.onTap});
  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 200),
      opacity: onTap == null ? 0.4 : 1,
      child: Tap(
        activeOpacity: 0.85,
        onTap: onTap,
        child: Container(
          height: 58,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: colors.primary,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, color: Colors.white),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
