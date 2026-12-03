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
import '../services/timelapse.dart';
import '../theme/themes.dart';
import '../utils/format.dart';
import '../widgets/app_icon.dart';
import '../widgets/common.dart';
import '../widgets/timelapse_widgets.dart';
import 'study_end_screen.dart';

class FocusArgs {
  final String sessionId;
  final FocusMode mode;
  final int? targetMs;
  final LearningContract? contract;
  final FaceMask faceMask;

  /// What's being studied, picked on the setup page (the contract may also
  /// carry one; the contract's wins).
  final String? subject;
  const FocusArgs({
    required this.sessionId,
    this.mode = FocusMode.stopwatch,
    this.targetMs,
    this.contract,
    this.faceMask = FaceMask.none,
    this.subject,
  });
}

String _formatElapsed(int ms) {
  final totalSeconds = (ms < 0 ? 0 : ms) ~/ 1000;
  final hours = totalSeconds ~/ 3600;
  final minutes = (totalSeconds % 3600) ~/ 60;
  final seconds = totalSeconds % 60;
  if (hours > 0) return '$hours:${two(minutes)}:${two(seconds)}';
  return '${two(minutes)}:${two(seconds)}';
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
  String? get _subjectName {
    final subject = (_contract?.subject ?? widget.args?.subject ?? '').trim();
    return subject.isEmpty ? null : subject;
  }

  FaceMask _mask =
      FaceMask.none; // chosen before starting; fixed for the session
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

    final nextId =
        args?.sessionId ?? (savedValid ? saved.sessionId : _fallbackId);
    final nextStart = savedValid && saved.sessionId == nextId
        ? saved.startTime
        : now;

    FocusMode nextMode;
    int? nextTarget;
    final LearningContract? nextContract =
        args?.contract ??
        (savedValid && saved.sessionId == nextId ? saved.contract : null);
    if (args != null) {
      nextMode = args.mode;
      nextTarget = args.mode == FocusMode.timer && (args.targetMs ?? 0) > 0
          ? args.targetMs
          : null;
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
      _mask =
          args?.faceMask ??
          (savedValid && saved.sessionId == nextId
              ? faceMaskFromName(saved.faceMask)
              : FaceMask.none);
      _elapsedMs = DateTime.now().millisecondsSinceEpoch - nextStart;
      _ready = true;
    });

    await writeActiveSession(
      ActiveFocusSession(
        sessionId: nextId,
        startTime: nextStart,
        mode: nextMode,
        targetMs: _targetMs,
        contract: _contract,
        faceMask: _mask.name,
      ),
    );
    if (!mounted) return;
    // The timelapse camera always records a session (and carries on after
    // an app restart); the user only picks how their face is hidden.
    if (timelapseSupported && TimelapseRecorder.instance.sessionId != nextId) {
      TimelapseRecorder.instance.start(nextId, nextStart, mask: _mask);
    }
    if (!mounted) return;
    // Past sessions for the live ghost race (this session excluded).
    getSessions().then((all) {
      if (mounted) {
        setState(() => _past = all.where((x) => x.id != nextId).toList());
      }
    });

    // Restored a timer that already ran out while the app was closed.
    if (_mode == FocusMode.timer &&
        _targetMs != null &&
        _elapsedMs >= _targetMs!) {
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
    if (_mode == FocusMode.timer &&
        _targetMs != null &&
        elapsed >= _targetMs! &&
        !_firedComplete) {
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
      Vibration.vibrate(
        pattern: [0, 300, 150, 300, 150, 300],
      ).catchError((_) {});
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
    writeActiveSession(
      ActiveFocusSession(
        sessionId: _sessionId,
        startTime: _startTime ?? now,
        mode: _mode,
        targetMs: newTarget,
        contract: _contract,
        faceMask: _mask.name,
      ),
    );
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
            Text(
              '세션 종료',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: colors.text,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '지금 집중 세션을 종료하시겠어요?\n화면이 꺼져 있었던 시간도 포함해서 저장됩니다.',
              style: TextStyle(
                fontSize: 14,
                height: 21 / 14,
                color: colors.textMuted,
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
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
              ],
            ),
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
    TimelapseRecorder.instance.finish(_sessionId, keep: duration > 10000);

    // Save the raw session right away (if it lasted more than 10s) so it is
    // never lost, even if the user skips the note.
    if (duration > 10000) {
      saveSession(
        id: _sessionId,
        startTime: start,
        durationMs: duration,
        subject: _subjectName,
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
        subject: _subjectName,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final colors = context.colors;

    final isTimer = _mode == FocusMode.timer && _targetMs != null;
    final maxMs = isTimer ? _targetMs! : 2 * 60 * 60 * 1000;
    final progress = (_elapsedMs / maxMs).clamp(0.0, 1.0);
    final display = isTimer
        ? (_targetMs! - _elapsedMs).clamp(0, _targetMs!)
        : _elapsedMs;
    final subject = _subjectName ?? '';
    final camera = _ready && timelapseSupported && _startTime != null;

    // Ring fallback: shown when there's no camera (or while it starts/rests).
    final ring = Center(
      child: SizedBox(
        width: scaled(200),
        height: scaled(200),
        child: CustomPaint(
          painter: RingPainter(
            progress: progress,
            track: Colors.white.withValues(alpha: 0.12),
            color: colors.secondary,
            strokeWidth: scaled(8),
            radius: scaled(90),
          ),
        ),
      ),
    );

    Widget tag(String text, IconData icon, Color bg, Color fg) => Container(
      padding: EdgeInsets.symmetric(
        horizontal: scaled(11),
        vertical: scaled(7),
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: scaled(15), color: fg),
          SizedBox(width: scaled(4)),
          Text(
            text,
            style: TextStyle(
              fontSize: scaled(12),
              fontWeight: FontWeight.w800,
              color: fg,
            ),
          ),
        ],
      ),
    );

    final (you, ghost) = ghostDayNow(_past, _elapsedMs);
    final diff = you - ghost;
    final ghostText = ghost == 0
        ? null
        : diff.abs() < 60000
        ? '과거의 나와 동률'
        : diff > 0
        ? '과거의 나보다 +${formatHmCoarse(diff)}'
        : '과거의 나까지 ${formatHmCoarse(-diff)}';

    final est = _contract?.estimatedMs ?? 0;
    final rightLines = <String>[
      if (isTimer)
        '${formatHmCoarse(_targetMs!)} 중 ${formatHmCoarse(_elapsedMs)}',
      if (_contract != null)
        _contract!.targetCount != null
            ? '학습 계약 · ${_contract!.targetCount}${_contract!.unit ?? ''}'
            : '학습 계약 · ${_contract!.objective}',
      if (!isTimer && est > 0) '예상 ${formatHmCoarse(est)}',
    ];

    return PopScope(
      canPop: false, // the session keeps running; leave via "세션 종료"
      child: Scaffold(
        backgroundColor: colors.bg,
        body: SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              scaled(20),
              scaled(8),
              scaled(20),
              scaled(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: camera
                      ? TimelapseStatusPill(sessionId: _sessionId)
                      : Text(
                          isTimer ? '타이머' : '집중 모드',
                          style: TextStyle(
                            fontSize: scaled(13),
                            fontWeight: FontWeight.w700,
                            color: colors.textFaint,
                          ),
                        ),
                ),
                SizedBox(height: scaled(14)),
                Expanded(
                  child: camera
                      ? FocusCameraView(
                          sessionId: _sessionId,
                          fallback: ring,
                          topRight: ghostText == null
                              ? null
                              : tag(
                                  ghostText,
                                  Icons.directions_run_rounded,
                                  colors.secondary,
                                  colors.onSecondary,
                                ),
                          bottomLeft: subject.isEmpty
                              ? null
                              : tag(
                                  subject,
                                  Icons.menu_book_rounded,
                                  colors.tintStrong,
                                  colors.ink,
                                ),
                        )
                      : Container(
                          decoration: BoxDecoration(
                            color: colors.surface,
                            borderRadius: BorderRadius.circular(kSharp),
                          ),
                          child: ring,
                        ),
                ),
                SizedBox(height: scaled(18)),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isTimer ? '남은 시간' : '집중 시간',
                            style: TextStyle(
                              fontSize: scaled(13),
                              fontWeight: FontWeight.w700,
                              color: colors.textFaint,
                            ),
                          ),
                          Text(
                            _ready ? _formatElapsed(display) : '00:00',
                            style: TextStyle(
                              fontSize: scaled(52).clamp(0, 60),
                              fontWeight: FontWeight.w800,
                              letterSpacing: -2,
                              height: 1.05,
                              color: colors.text,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        for (final l in rightLines)
                          Padding(
                            padding: EdgeInsets.only(top: scaled(2)),
                            child: Text(
                              l,
                              style: TextStyle(
                                fontSize: scaled(13),
                                fontWeight: FontWeight.w700,
                                color: colors.textFaint,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
                SizedBox(height: scaled(12)),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: SizedBox(
                    height: scaled(8),
                    child: Stack(
                      children: [
                        Container(color: colors.surface),
                        AnimatedFractionallySizedBox(
                          duration: const Duration(milliseconds: 900),
                          widthFactor: isTimer
                              ? progress
                              : (est > 0
                                    ? (_elapsedMs / est).clamp(0.0, 1.0)
                                    : progress),
                          child: Container(color: colors.secondary),
                        ),
                      ],
                    ),
                  ),
                ),
                if (!camera && _ready) ...[
                  SizedBox(height: scaled(12)),
                  Center(
                    child: _GhostPill(
                      scaled: scaled,
                      past: _past,
                      elapsedMs: _elapsedMs,
                    ),
                  ),
                ],
                SizedBox(height: scaled(18)),
                Tap(
                  activeOpacity: 0.85,
                  onTap: _confirmEnd,
                  child: Container(
                    height: scaled(58),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: colors.ink,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.stop_rounded,
                          color: Colors.white,
                          size: scaled(22),
                        ),
                        SizedBox(width: scaled(6)),
                        Text(
                          '세션 종료',
                          style: TextStyle(
                            fontSize: scaled(16),
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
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

/// Live race against the same weekday last week, updated every second.
class _GhostPill extends StatelessWidget {
  final ScreenScale scaled;
  final List<Session> past;
  final int elapsedMs;
  const _GhostPill({
    required this.scaled,
    required this.past,
    required this.elapsedMs,
  });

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
      text = ahead
          ? '과거의 나보다 ${formatHmCoarse(diff)} 앞서는 중'
          : '과거의 나까지 ${formatHmCoarse(-diff)} 남았어요';
    }
    final accent = ahead ? colors.text : colors.primary;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 300),
      child: Container(
        key: ValueKey(text),
        padding: EdgeInsets.symmetric(
          horizontal: scaled(14),
          vertical: scaled(8),
        ),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppIcon(
              'ghost',
              size: scaled(15),
              color: accent.withValues(alpha: 0.85),
            ),
            SizedBox(width: scaled(6)),
            Text(
              text,
              style: TextStyle(
                fontSize: scaled(12),
                fontWeight: FontWeight.w600,
                color: accent.withValues(alpha: 0.85),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TimerDoneCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final scaled = ScreenScale.of(context);
    Widget chip(String label, int ms) => Expanded(
      child: Tap(
        activeOpacity: 0.85,
        onTap: () => Navigator.of(context).pop(ms),
        child: Container(
          padding: EdgeInsets.symmetric(vertical: scaled(12)),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: colors.primarySoft,
            borderRadius: BorderRadius.circular(kSharp),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: scaled(13),
              fontWeight: FontWeight.w800,
              color: colors.primaryDark,
            ),
          ),
        ),
      ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: scaled(64),
          height: scaled(64),
          margin: EdgeInsets.only(bottom: scaled(16)),
          decoration: BoxDecoration(
            color: colors.primarySoft,
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: AppIcon('time', size: scaled(28), color: colors.primary),
        ),
        Text(
          '타이머가 끝났어요!',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: scaled(20),
            fontWeight: FontWeight.w800,
            color: colors.text,
          ),
        ),
        SizedBox(height: scaled(8)),
        Text(
          '설정한 시간을 모두 채웠어요.\n세션을 종료할까요, 아니면 조금 더 집중할까요?',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: scaled(14),
            height: 21 / 14,
            color: colors.textMuted,
          ),
        ),
        SizedBox(height: scaled(20)),
        Row(
          children: [
            chip('+5분', 5 * 60 * 1000),
            SizedBox(width: scaled(8)),
            chip('+10분', 10 * 60 * 1000),
          ],
        ),
        SizedBox(height: scaled(14)),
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
