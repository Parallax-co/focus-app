// app/focus.tsx — running stopwatch/timer on a dark background. Time is always
// derived from the saved start time, so it stays correct across app restarts
// and while the screen is off.
import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:vibration/vibration.dart';

import '../services/active_session.dart';
import '../services/insights.dart';
import '../services/storage.dart';
import '../theme/themes.dart';
import '../utils/format.dart';
import '../widgets/app_icon.dart';
import '../widgets/common.dart';
import 'study_end_screen.dart';

class FocusArgs {
  final String sessionId;
  final FocusMode mode;
  final int? targetMs;
  final LearningContract? contract;
  const FocusArgs({required this.sessionId, this.mode = FocusMode.stopwatch, this.targetMs, this.contract});
}

String _formatElapsed(int ms) {
  final total = (ms < 0 ? 0 : ms) ~/ 1000;
  final h = total ~/ 3600;
  final m = (total % 3600) ~/ 60;
  final s = total % 60;
  if (h > 0) return '$h:${two(m)}:${two(s)}';
  return '${two(m)}:${two(s)}';
}

class FocusScreen extends StatefulWidget {
  /// Null when restoring a saved session at app start.
  final FocusArgs? args;
  const FocusScreen({super.key, this.args});
  @override
  State<FocusScreen> createState() => _FocusScreenState();
}

class _FocusScreenState extends State<FocusScreen> with WidgetsBindingObserver {
  final _fallbackId = DateTime.now().millisecondsSinceEpoch.toString();
  late String _sessionId = widget.args?.sessionId ?? _fallbackId;
  int? _startTime;
  int _elapsedMs = 0;
  FocusMode _mode = FocusMode.stopwatch;
  int? _targetMs;
  LearningContract? _contract;
  List<Session> _past = const [];
  bool _ended = false;
  bool _firedComplete = false;
  bool _ready = false;
  Timer? _ticker;

  final _player = AudioPlayer();
  Timer? _alertLoop;
  bool _alertActive = false;
  bool _completeDialogOpen = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _setup();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker?.cancel();
    _stopAlert();
    _player.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) => _sync();

  Future<void> _setup() async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final saved = await readActiveSession();
    final savedValid = saved != null && saved.isValid;
    final args = widget.args;

    final nextId = args?.sessionId ?? (savedValid ? saved.sessionId : _fallbackId);
    final nextStart = savedValid && saved.sessionId == nextId ? saved.startTime : now;

    FocusMode nextMode;
    int? nextTarget;
    final LearningContract? nextContract =
        args?.contract ?? (savedValid && saved.sessionId == nextId ? saved.contract : null);
    if (args != null) {
      nextMode = args.mode;
      nextTarget = args.mode == FocusMode.timer && (args.targetMs ?? 0) > 0 ? args.targetMs : null;
    } else if (savedValid) {
      nextMode = saved.mode;
      nextTarget = saved.targetMs;
    } else {
      nextMode = FocusMode.stopwatch;
      nextTarget = null;
    }

    if (!mounted) return;
    setState(() {
      _sessionId = nextId;
      _startTime = nextStart;
      _mode = nextMode;
      _targetMs = nextMode == FocusMode.timer ? nextTarget : null;
      _contract = nextContract;
      _elapsedMs = DateTime.now().millisecondsSinceEpoch - nextStart;
      _ready = true;
    });

    await writeActiveSession(ActiveFocusSession(
      sessionId: nextId,
      startTime: nextStart,
      mode: nextMode,
      targetMs: _targetMs,
      contract: _contract,
    ));
    if (!mounted) return;
    // Past sessions for the live ghost race (this session excluded).
    getSessions().then((all) {
      if (mounted) setState(() => _past = all.where((x) => x.id != nextId).toList());
    });

    // Restored a timer that already ran out while the app was closed.
    if (_mode == FocusMode.timer && _targetMs != null && _elapsedMs >= _targetMs!) {
      _firedComplete = true;
      _onTimerComplete();
      return;
    }
    _startTicker();
  }

  void _startTicker() {
    _ticker?.cancel();
    _sync();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _sync());
  }

  void _sync() {
    final start = _startTime;
    if (start == null || !mounted) return;
    final elapsed = DateTime.now().millisecondsSinceEpoch - start;
    setState(() => _elapsedMs = elapsed < 0 ? 0 : elapsed);
    if (_mode == FocusMode.timer && _targetMs != null && elapsed >= _targetMs! && !_firedComplete) {
      _firedComplete = true;
      _ticker?.cancel();
      _onTimerComplete();
    }
  }

  // ── Completion alert: vibrate + chime every 1.8s until dismissed ──────────

  Future<void> _playAlert() async {
    _alertActive = true;
    Future<void> once() async {
      if (!_alertActive) return;
      Vibration.vibrate(pattern: [0, 300, 150, 300, 150, 300]).catchError((_) {});
      try {
        await _player.stop();
        await _player.play(AssetSource('sound/timer-done.wav'));
      } catch (e) {
        debugPrint('Failed to play timer sound: $e');
      }
      if (!_alertActive) return;
      _alertLoop = Timer(const Duration(milliseconds: 1800), once);
    }

    once();
  }

  void _stopAlert() {
    _alertActive = false;
    _alertLoop?.cancel();
    _alertLoop = null;
    Vibration.cancel().catchError((_) {});
    _player.stop().catchError((_) {});
  }

  Future<void> _onTimerComplete() async {
    _playAlert();
    if (_completeDialogOpen) return;
    _completeDialogOpen = true;
    final extendMs = await showCardDialog<int>(
      context,
      dismissible: false,
      builder: (ctx) => _TimerDoneCard(),
    );
    _completeDialogOpen = false;
    if (!mounted) return;
    if (extendMs != null && extendMs > 0) {
      _extendTimer(extendMs);
    } else {
      _goToStudyEnd();
    }
  }

  void _extendTimer(int extraMs) {
    _stopAlert();
    _firedComplete = false;
    final now = DateTime.now().millisecondsSinceEpoch;
    final current = _startTime == null ? 0 : now - _startTime!;
    final newTarget = current + extraMs;
    setState(() => _targetMs = newTarget);
    writeActiveSession(ActiveFocusSession(
      sessionId: _sessionId,
      startTime: _startTime ?? now,
      mode: _mode,
      targetMs: newTarget,
      contract: _contract,
    ));
    _startTicker();
  }

  Future<void> _confirmEnd() async {
    final end = await showCardDialog<bool>(
      context,
      builder: (ctx) {
        final colors = ctx.colors;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('세션 종료', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: colors.text)),
            const SizedBox(height: 8),
            Text(
              '지금 집중 세션을 종료하시겠어요?\n화면이 꺼져 있었던 시간도 포함해서 저장됩니다.',
              style: TextStyle(fontSize: 14, height: 21 / 14, color: colors.textMuted),
            ),
            const SizedBox(height: 20),
            Row(children: [
              Expanded(
                child: DialogButton(
                  label: '계속 집중',
                  onTap: () => Navigator.of(ctx).pop(false),
                  background: colors.primarySoft,
                  foreground: colors.primaryDark,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: DialogButton(
                  label: '종료하기',
                  onTap: () => Navigator.of(ctx).pop(true),
                  background: colors.primary,
                  foreground: colors.onPrimary,
                ),
              ),
            ]),
          ],
        );
      },
    );
    if (end == true) _goToStudyEnd();
  }

  void _goToStudyEnd() {
    if (_ended) return;
    _ended = true;
    _stopAlert();
    _ticker?.cancel();

    final start = _startTime ?? DateTime.now().millisecondsSinceEpoch;
    final duration = DateTime.now().millisecondsSinceEpoch - start;
    clearActiveSession();

    // Save the raw session right away (if it lasted more than 10s) so it is
    // never lost, even if the user skips the note.
    if (duration > 10000) {
      saveSession(
        id: _sessionId,
        startTime: start,
        durationMs: duration,
        subject: _contract?.subject,
        contract: _contract,
      );
    }

    context.pushReplacement(
      '/study-end',
      extra: StudyEndArgs(
        sessionId: _sessionId,
        durationMs: duration < 0 ? 0 : duration,
        startTime: start,
        contract: duration > 10000 ? _contract : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    final colors = context.colors;
    final circle = (_contract != null ? rs(190) : rs(220)).clamp(120.0, 260.0);
    final radius = (circle / 2 - 10).clamp(1.0, double.infinity);
    final stroke = rs(8);

    final isTimer = _mode == FocusMode.timer && _targetMs != null;
    final maxMs = isTimer ? _targetMs! : 2 * 60 * 60 * 1000;
    final progress = (_elapsedMs / maxMs).clamp(0.0, 1.0);
    final display = isTimer ? (_targetMs! - _elapsedMs).clamp(0, _targetMs!) : _elapsedMs;

    return PopScope(
      canPop: false, // the session keeps running; leave via "집중 세션 종료"
      child: Scaffold(
        backgroundColor: colors.surfaceDark,
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, box) => SingleChildScrollView(
            padding: EdgeInsets.all(rs(24)),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: (box.maxHeight - rs(48)).clamp(0, double.infinity)),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(color: colors.primary, shape: BoxShape.circle),
                  ),
                  SizedBox(height: rs(12)),
                  Text(
                    (isTimer ? 'Timer' : 'Focus mode').toUpperCase(),
                    style: TextStyle(fontSize: rs(11), color: wordmarkColor.withValues(alpha: 0.6), letterSpacing: 2),
                  ),
                  SizedBox(height: rs(36)),
                  SizedBox(
                    width: circle,
                    height: circle,
                    child: CustomPaint(
                      painter: RingPainter(
                        progress: progress,
                        track: colors.primary.withValues(alpha: 0.18),
                        color: colors.primary,
                        strokeWidth: stroke,
                        radius: radius,
                        glowWidth: stroke + 7,
                        glowColor: colors.heat[2].withValues(alpha: 0.22),
                      ),
                      child: Center(
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          Text(
                            _ready ? _formatElapsed(display) : '00:00',
                            style: TextStyle(
                              fontSize: rs(44).clamp(0, 54),
                              fontWeight: FontWeight.w600,
                              color: wordmarkColor,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                          SizedBox(height: rs(4)),
                          Text(isTimer ? '남은 시간' : '집중 시간',
                              style: TextStyle(fontSize: rs(13), color: wordmarkColor.withValues(alpha: 0.6))),
                        ]),
                      ),
                    ),
                  ),
                  SizedBox(height: rs(18)),
                  if (_ready) _GhostPill(rs: rs, past: _past, elapsedMs: _elapsedMs),
                  SizedBox(height: rs(22)),
                  if (_contract != null)
                    _ContractCard(rs: rs, contract: _contract!, elapsedMs: _elapsedMs),
                  _DndNudge(rs: rs),
                  Tap(
                    activeOpacity: 0.85,
                    onTap: _confirmEnd,
                    child: Container(
                      width: double.infinity,
                      padding: EdgeInsets.symmetric(vertical: rs(18)),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: colors.primary,
                        borderRadius: BorderRadius.circular(rs(18)),
                        boxShadow: primaryShadow(colors.primary, opacity: 0.35, blur: 12, dy: 6),
                      ),
                      child: Text('집중 세션 종료',
                          style: TextStyle(
                              fontSize: rs(16),
                              color: colors.onPrimary,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.3)),
                    ),
                  ),
                ],
              ),
            ),
          ),
          ),
        ),
      ),
    );
  }
}

/// Live race against the same weekday last week, updated every second.
class _GhostPill extends StatelessWidget {
  final Rs rs;
  final List<Session> past;
  final int elapsedMs;
  const _GhostPill({required this.rs, required this.past, required this.elapsedMs});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final (you, ghost) = ghostDayNow(past, elapsedMs);
    final diff = you - ghost;
    final ahead = diff >= 0;
    final String text;
    if (ghost == 0) {
      text = '지난주 이 시간엔 공부 기록이 없어요';
    } else if (diff.abs() < 60000) {
      text = '과거의 나와 나란히 달리는 중';
    } else {
      text = ahead ? '과거의 나보다 ${formatHmCoarse(diff)} 앞서는 중' : '과거의 나까지 ${formatHmCoarse(-diff)} 남았어요';
    }
    final accent = ahead ? wordmarkColor : colors.heat[2];
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 300),
      child: Container(
        key: ValueKey(text),
        padding: EdgeInsets.symmetric(horizontal: rs(14), vertical: rs(8)),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppIcon('ghost', size: rs(15), color: accent.withValues(alpha: 0.85)),
            SizedBox(width: rs(6)),
            Text(
              text,
              style: TextStyle(fontSize: rs(12), fontWeight: FontWeight.w600, color: accent.withValues(alpha: 0.85)),
            ),
          ],
        ),
      ),
    );
  }
}

/// The learning contract the student made before starting.
class _ContractCard extends StatelessWidget {
  final Rs rs;
  final LearningContract contract;
  final int elapsedMs;
  const _ContractCard({required this.rs, required this.contract, required this.elapsedMs});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final est = contract.estimatedMs ?? 0;
    final p = est > 0 ? (elapsedMs / est).clamp(0.0, 1.0) : 0.0;
    final faint = wordmarkColor.withValues(alpha: 0.55);
    return Container(
      width: double.infinity,
      margin: EdgeInsets.only(bottom: rs(10)),
      padding: EdgeInsets.all(rs(16)),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(rs(20)),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppIcon('contract', size: rs(15), color: colors.heat[2]),
              SizedBox(width: rs(6)),
              Text('나의 학습 계약',
                  style: TextStyle(fontSize: rs(11), fontWeight: FontWeight.w700, color: faint, letterSpacing: 0.5)),
              const Spacer(),
              if ((contract.subject ?? '').isNotEmpty)
                Container(
                  padding: EdgeInsets.symmetric(horizontal: rs(8), vertical: rs(3)),
                  decoration: BoxDecoration(
                    color: colors.primary.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(contract.subject!,
                      style: TextStyle(fontSize: rs(11), fontWeight: FontWeight.w700, color: wordmarkColor)),
                ),
            ],
          ),
          SizedBox(height: rs(8)),
          Text(contract.objective,
              style: TextStyle(fontSize: rs(16), fontWeight: FontWeight.w700, color: wordmarkColor, height: 1.3)),
          if (est > 0) ...[
            SizedBox(height: rs(12)),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: SizedBox(
                height: rs(5),
                child: Stack(children: [
                  Container(color: Colors.white.withValues(alpha: 0.08)),
                  AnimatedFractionallySizedBox(
                    duration: const Duration(milliseconds: 900),
                    curve: Curves.easeOutCubic,
                    widthFactor: p,
                    child: Container(color: colors.heat[2]),
                  ),
                ]),
              ),
            ),
            SizedBox(height: rs(6)),
            Row(
              children: [
                Text(
                  contract.targetCount != null ? '목표 ${contract.targetCount}${contract.unit ?? ''}' : '예상 시간',
                  style: TextStyle(fontSize: rs(11), color: faint),
                ),
                const Spacer(),
                Text('${formatHmCoarse(elapsedMs)} / ${formatHmCoarse(est)}',
                    style: TextStyle(fontSize: rs(11), color: faint, fontFeatures: const [FontFeature.tabularFigures()])),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _TimerDoneCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final rs = Rs.of(context);
    Widget chip(String label, int ms) => Expanded(
          child: Tap(
            activeOpacity: 0.85,
            onTap: () => Navigator.of(context).pop(ms),
            child: Container(
              padding: EdgeInsets.symmetric(vertical: rs(12)),
              alignment: Alignment.center,
              decoration: BoxDecoration(color: colors.primarySoft, borderRadius: BorderRadius.circular(rs(14))),
              child: Text(label,
                  style: TextStyle(fontSize: rs(13), fontWeight: FontWeight.w800, color: colors.primaryDark)),
            ),
          ),
        );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: rs(64),
          height: rs(64),
          margin: EdgeInsets.only(bottom: rs(16)),
          decoration: BoxDecoration(color: colors.primarySoft, shape: BoxShape.circle),
          alignment: Alignment.center,
          child: AppIcon('time', size: rs(28), color: colors.primary),
        ),
        Text('타이머가 끝났어요!',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: rs(20), fontWeight: FontWeight.w800, color: colors.text)),
        SizedBox(height: rs(8)),
        Text('설정한 시간을 모두 채웠어요.\n세션을 종료할까요, 아니면 조금 더 집중할까요?',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: rs(14), height: 21 / 14, color: colors.textMuted)),
        SizedBox(height: rs(20)),
        Row(children: [chip('+5분', 5 * 60 * 1000), SizedBox(width: rs(8)), chip('+10분', 10 * 60 * 1000)]),
        SizedBox(height: rs(14)),
        SizedBox(
          width: double.infinity,
          child: DialogButton(
            label: '세션 종료',
            onTap: () => Navigator.of(context).pop(0),
            background: colors.primary,
            foreground: colors.onPrimary,
          ),
        ),
      ],
    );
  }
}

class _DndNudge extends StatefulWidget {
  final Rs rs;
  const _DndNudge({required this.rs});
  @override
  State<_DndNudge> createState() => _DndNudgeState();
}

class _DndNudgeState extends State<_DndNudge> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 600))..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rs = widget.rs;
    final colors = context.colors;
    final fade = CurvedAnimation(parent: _c, curve: const Interval(0, 0.6));
    final slide = Tween(begin: 12.0, end: 0.0).animate(CurvedAnimation(parent: _c, curve: Curves.easeOutBack));
    return AnimatedBuilder(
      animation: _c,
      builder: (_, child) => Opacity(
        opacity: fade.value,
        child: Transform.translate(offset: Offset(0, slide.value), child: child),
      ),
      child: Container(
        margin: EdgeInsets.only(bottom: rs(10)),
        padding: EdgeInsets.all(rs(14)),
        decoration: BoxDecoration(
          color: colors.primarySoft,
          border: Border.all(color: colors.primary.withValues(alpha: 0.28)),
          borderRadius: BorderRadius.circular(rs(20)),
        ),
        child: Row(children: [
          Container(
            width: rs(38),
            height: rs(38),
            alignment: Alignment.center,
            decoration: BoxDecoration(color: colors.primary, borderRadius: BorderRadius.circular(rs(11))),
            child: Text('!',
                style: TextStyle(color: colors.onPrimary, fontSize: rs(18), fontWeight: FontWeight.w900)),
          ),
          SizedBox(width: rs(12)),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('방해 금지 모드를 켜세요',
                  style: TextStyle(fontSize: rs(13), fontWeight: FontWeight.w700, color: wordmarkColor)),
              SizedBox(height: rs(3)),
              Text('설정 → 집중 모드 → 방해 금지\n에서 활성화하면 더 집중할 수 있어요',
                  style: TextStyle(fontSize: rs(11), color: wordmarkColor.withValues(alpha: 0.6), height: 17 / 11)),
            ]),
          ),
        ]),
      ),
    );
  }
}
