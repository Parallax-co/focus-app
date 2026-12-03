// 객관식 quiz: settings (difficulty + per-question timer), loading, playing
// (question + 4 choices, optional countdown), results with explanations.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../services/quiz_api.dart';
import '../services/storage.dart';
import '../theme/themes.dart';
import '../utils/format.dart';
import '../widgets/app_icon.dart';
import '../widgets/common.dart';
import '../widgets/motion.dart';

class QuizArgs {
  final String noteText;
  final String aiSummary;
  final String subject;
  final String sessionId;
  const QuizArgs({
    required this.noteText,
    required this.aiSummary,
    required this.subject,
    required this.sessionId,
  });
}

enum _Stage { settings, loading, playing, results }

const _encouragements = [
  '천천히 생각해보세요 🤔',
  '노트에서 본 내용이에요!',
  '직감을 믿어보세요 ✨',
  '맞다고 생각하면 O, 아니면 X',
  '잘하고 있어요! 계속 가요',
  '집중! 거의 다 왔어요 💪',
  '어렵다면 노트를 떠올려보세요',
  '정답은 노트 안에 있어요 📖',
  '한 문제씩 차근차근 🌱',
  '마지막까지 화이팅! 🔥',
];

const _timerPresets = [10, 20, 30, 45, 60];

/// One choice on the difficulty picker.
class _DifficultyOption {
  final Difficulty difficulty;
  final String label;
  final String description;
  final String icon;
  const _DifficultyOption(
    this.difficulty,
    this.label,
    this.description,
    this.icon,
  );
}

const _difficultyOptions = [
  _DifficultyOption(Difficulty.easy, '쉬움', '기본 개념 확인', 'leaf-outline'),
  _DifficultyOption(Difficulty.medium, '보통', '응용 및 추론 포함', 'flame-outline'),
  _DifficultyOption(Difficulty.hard, '어려움', '함정 문제 / 깊은 이해', 'flash-outline'),
];

String encouragementFor(int pct) => pct == 100
    ? '완벽해요!'
    : pct >= 80
    ? '훌륭해요!'
    : pct >= 60
    ? '잘했어요!'
    : pct >= 40
    ? '괜찮아요'
    : '다시 복습해봐요';

class QuizScreen extends StatefulWidget {
  final QuizArgs args;
  const QuizScreen({super.key, required this.args});
  @override
  State<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends State<QuizScreen>
    with SingleTickerProviderStateMixin {
  _Stage _stage = _Stage.settings;
  Difficulty _difficulty = Difficulty.medium;
  bool _timerOn = true;
  int _timerSeconds = 30;

  List<QuizQuestion> _questions = [];
  int _idx = 0;
  List<String> _answers = [];
  String? _error;
  String? _feedback; // "correct" | "wrong"
  bool _saved = false;

  late final AnimationController _qAnim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 350),
  );

  @override
  void dispose() {
    _qAnim.dispose();
    super.dispose();
  }

  Future<void> _startQuiz() async {
    HapticFeedback.mediumImpact();
    setState(() {
      _stage = _Stage.loading;
      _error = null;
      _idx = 0;
      _answers = [];
      _questions = [];
      _feedback = null;
      _saved = false;
    });
    try {
      final questions = await generateQuiz(
        widget.args.noteText,
        widget.args.aiSummary,
        subject: widget.args.subject,
        difficulty: _difficulty,
      );
      if (!mounted || _stage != _Stage.loading) return;
      setState(() {
        _questions = questions;
        _stage = _Stage.playing;
      });
      _qAnim.forward(from: 0);
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
      }
    }
  }

  void _persist(List<String> finalAnswers) {
    if (_saved) return;
    _saved = true;
    var correct = 0;
    for (var i = 0; i < finalAnswers.length && i < _questions.length; i++) {
      if (finalAnswers[i] == _questions[i].answer) correct++;
    }
    final total = _questions.length;
    saveQuizAttempt(
      QuizAttempt(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        sessionId: widget.args.sessionId,
        subject: widget.args.subject,
        score: correct,
        total: total,
        percentage: total > 0 ? (correct / total * 100).round() : 0,
        takenAt: DateTime.now().millisecondsSinceEpoch,
        questions: [
          for (var i = 0; i < _questions.length; i++)
            QuizAttemptQuestion(
              question: _questions[i].question,
              options: _questions[i].options,
              answer: _questions[i].answer,
              explanation: _questions[i].explanation,
              userAnswer: i < finalAnswers.length ? finalAnswers[i] : '',
            ),
        ],
        difficulty: _difficulty.name,
        timerSeconds: _timerOn ? _timerSeconds : 0,
      ),
    );
  }

  void _advance(List<String> newAnswers, {bool wasCorrect = true}) {
    // Give a moment to see the right answer, longer when it was missed.
    Future.delayed(Duration(milliseconds: wasCorrect ? 750 : 1400), () {
      if (!mounted) return;
      setState(() {
        _feedback = null;
        if (_idx + 1 < _questions.length) {
          _idx++;
          _qAnim.forward(from: 0);
        } else {
          _persist(newAnswers);
          _stage = _Stage.results;
        }
      });
    });
  }

  void _answer(String a) {
    if (_feedback != null) return;
    final correct = _questions[_idx].answer == a;
    correct ? HapticFeedback.lightImpact() : HapticFeedback.heavyImpact();
    final next = [..._answers, a];
    setState(() {
      _feedback = correct ? 'correct' : 'wrong';
      _answers = next;
    });
    _advance(next, wasCorrect: correct);
  }

  void _timeExpired() {
    if (_feedback != null) return;
    HapticFeedback.heavyImpact();
    final next = [..._answers, '']; // blank = wrong
    setState(() {
      _feedback = 'wrong';
      _answers = next;
    });
    _advance(next, wasCorrect: false);
  }

  void _retake() {
    HapticFeedback.mediumImpact();
    setState(() {
      _stage = _Stage.settings;
      _questions = [];
      _idx = 0;
      _answers = [];
      _feedback = null;
      _saved = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Scaffold(
      backgroundColor: colors.bg,
      body: SafeArea(
        child: switch (_stage) {
          _Stage.settings => _settings(context),
          _Stage.loading => _loadingView(context),
          _Stage.playing => _playing(context),
          _Stage.results => _results(context),
        },
      ),
    );
  }

  Widget _header(
    BuildContext context, {
    Widget? center,
    VoidCallback? onClose,
  }) {
    final scaled = ScreenScale.of(context);
    final colors = context.colors;
    return Padding(
      padding: EdgeInsets.only(top: scaled(8), bottom: scaled(16)),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Tap(
            onTap: onClose ?? () => context.pop(),
            child: Container(
              width: scaled(36),
              height: scaled(36),
              decoration: BoxDecoration(
                color: colors.surface,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: AppIcon(
                'close',
                size: scaled(20),
                color: colors.textMuted,
              ),
            ),
          ),
          center ?? const SizedBox(),
          SizedBox(width: scaled(36)),
        ],
      ),
    );
  }

  TextStyle _label(ScreenScale scaled, ThemePalette c) => TextStyle(
    fontSize: scaled(11),
    color: c.textFaint,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.8,
  );

  // ── Settings ───────────────────────────────────────────────────────────
  Widget _settings(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final colors = context.colors;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(scaled(24), 0, scaled(24), scaled(40)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _header(
            context,
            center: Text(
              '퀴즈 설정',
              style: TextStyle(
                fontSize: scaled(17),
                fontWeight: FontWeight.w800,
                color: colors.text,
                letterSpacing: -0.3,
              ),
            ),
          ),
          Text(
            '난이도와 타이머를 골라주세요',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: scaled(13), color: colors.textFaint),
          ),
          SizedBox(height: scaled(28)),
          Text('난이도', style: _label(scaled, colors)),
          SizedBox(height: scaled(10)),
          for (final option in _difficultyOptions)
            _difficultyCard(scaled, colors, option),
          SizedBox(height: scaled(18)),
          Container(
            padding: EdgeInsets.all(scaled(16)),
            margin: EdgeInsets.only(bottom: scaled(18)),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(kSharp),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '타이머 사용',
                        style: TextStyle(
                          fontSize: scaled(15),
                          fontWeight: FontWeight.w800,
                          color: colors.text,
                        ),
                      ),
                      SizedBox(height: scaled(2)),
                      Text(
                        '문제마다 시간 제한',
                        style: TextStyle(
                          fontSize: scaled(12),
                          color: colors.textFaint,
                        ),
                      ),
                    ],
                  ),
                ),
                GestureDetector(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() => _timerOn = !_timerOn);
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    width: scaled(48),
                    height: scaled(28),
                    padding: EdgeInsets.all(scaled(3)),
                    decoration: BoxDecoration(
                      color: _timerOn ? colors.primary : colors.border,
                      borderRadius: BorderRadius.circular(kSharp),
                    ),
                    alignment: _timerOn
                        ? Alignment.centerRight
                        : Alignment.centerLeft,
                    child: Container(
                      width: scaled(22),
                      height: scaled(22),
                      decoration: BoxDecoration(
                        color: colors.bg,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (_timerOn) ...[
            Text('문제당 시간', style: _label(scaled, colors)),
            SizedBox(height: scaled(10)),
            Row(
              children: [
                for (var i = 0; i < _timerPresets.length; i++) ...[
                  if (i > 0) SizedBox(width: scaled(8)),
                  Expanded(
                    child: Tap(
                      activeOpacity: 0.85,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _timerSeconds = _timerPresets[i]);
                      },
                      child: Container(
                        padding: EdgeInsets.symmetric(vertical: scaled(12)),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: _timerSeconds == _timerPresets[i]
                              ? colors.primary
                              : colors.surface,
                          borderRadius: BorderRadius.circular(kSharp),
                        ),
                        child: Text(
                          '${_timerPresets[i]}초',
                          style: TextStyle(
                            fontSize: scaled(13),
                            fontWeight: FontWeight.w700,
                            color: _timerSeconds == _timerPresets[i]
                                ? colors.onPrimary
                                : colors.textMuted,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            SizedBox(height: scaled(20)),
            Text(
              '미리보기',
              textAlign: TextAlign.center,
              style: _label(scaled, colors),
            ),
            SizedBox(height: scaled(12)),
            Center(
              child: SizedBox(
                width: scaled(120),
                height: scaled(120),
                child: CustomPaint(
                  painter: RingPainter(
                    progress: 0.67,
                    track: colors.surface,
                    color: colors.primary,
                    strokeWidth: scaled(10),
                    radius: scaled(52),
                  ),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '$_timerSeconds',
                          style: TextStyle(
                            fontSize: scaled(32),
                            fontWeight: FontWeight.w800,
                            color: colors.text,
                            height: 36 / 32,
                          ),
                        ),
                        Text(
                          '초',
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
              ),
            ),
            SizedBox(height: scaled(20)),
          ],
          Tap(
            activeOpacity: 0.9,
            onTap: _startQuiz,
            child: Container(
              padding: EdgeInsets.all(scaled(18)),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: colors.primary,
                borderRadius: BorderRadius.circular(999),
                boxShadow: primaryShadow(colors.primary),
              ),
              child: Text(
                '퀴즈 시작',
                style: TextStyle(
                  color: colors.onPrimary,
                  fontWeight: FontWeight.w800,
                  fontSize: scaled(16),
                  letterSpacing: -0.2,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _difficultyCard(
    ScreenScale scaled,
    ThemePalette colors,
    _DifficultyOption option,
  ) {
    final selected = _difficulty == option.difficulty;
    return Tap(
      activeOpacity: 0.85,
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() => _difficulty = option.difficulty);
      },
      child: Container(
        margin: EdgeInsets.only(bottom: scaled(10)),
        padding: EdgeInsets.all(scaled(14)),
        decoration: BoxDecoration(
          color: selected ? colors.primary : colors.surface,
          borderRadius: BorderRadius.circular(kSharp),
          border: Border.all(
            color: selected ? colors.primary : Colors.transparent,
            width: 3,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: scaled(40),
              height: scaled(40),
              decoration: BoxDecoration(
                color: selected
                    ? const Color.fromRGBO(255, 255, 255, 0.2)
                    : colors.bg,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: AppIcon(
                option.icon,
                size: scaled(20),
                color: selected ? colors.onPrimary : colors.primary,
              ),
            ),
            SizedBox(width: scaled(14)),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    option.label,
                    style: TextStyle(
                      fontSize: scaled(15),
                      fontWeight: FontWeight.w800,
                      color: selected ? colors.onPrimary : colors.text,
                    ),
                  ),
                  SizedBox(height: scaled(2)),
                  Text(
                    option.description,
                    style: TextStyle(
                      fontSize: scaled(12),
                      color: selected ? onPrimaryAlpha(0.75) : colors.textFaint,
                    ),
                  ),
                ],
              ),
            ),
            if (selected)
              AppIcon('checkmark', size: scaled(20), color: colors.onPrimary),
          ],
        ),
      ),
    );
  }

  // ── Loading / error ────────────────────────────────────────────────────
  Widget _loadingView(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final colors = context.colors;
    return Padding(
      padding: EdgeInsets.fromLTRB(scaled(24), 0, scaled(24), scaled(20)),
      child: Column(
        children: [
          _header(
            context,
            onClose: () => setState(() => _stage = _Stage.settings),
          ),
          Expanded(
            child: Center(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: scaled(32)),
                child: _error != null
                    ? Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: scaled(64),
                            height: scaled(64),
                            decoration: BoxDecoration(
                              color: colors.surface,
                              shape: BoxShape.circle,
                            ),
                            alignment: Alignment.center,
                            child: AppIcon(
                              'alert-circle-outline',
                              size: scaled(32),
                              color: colors.danger,
                            ),
                          ),
                          SizedBox(height: scaled(24)),
                          Text(
                            '퀴즈 생성 실패',
                            style: TextStyle(
                              fontSize: scaled(16),
                              fontWeight: FontWeight.w700,
                              color: colors.text,
                            ),
                          ),
                          SizedBox(height: scaled(16)),
                          Text(
                            _error!,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: scaled(13),
                              color: colors.textFaint,
                              height: 20 / 13,
                            ),
                          ),
                          SizedBox(height: scaled(24)),
                          Tap(
                            activeOpacity: 0.85,
                            onTap: () =>
                                setState(() => _stage = _Stage.settings),
                            child: Container(
                              padding: EdgeInsets.symmetric(
                                vertical: scaled(14),
                                horizontal: scaled(28),
                              ),
                              decoration: BoxDecoration(
                                color: colors.primary,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                '설정으로 돌아가기',
                                style: TextStyle(
                                  color: colors.onPrimary,
                                  fontWeight: FontWeight.w700,
                                  fontSize: scaled(14),
                                ),
                              ),
                            ),
                          ),
                        ],
                      )
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 36,
                            height: 36,
                            child: CircularProgressIndicator(
                              color: colors.primary,
                            ),
                          ),
                          SizedBox(height: scaled(24)),
                          Text(
                            '퀴즈를 만들고 있어요',
                            style: TextStyle(
                              fontSize: scaled(18),
                              fontWeight: FontWeight.w700,
                              color: colors.text,
                            ),
                          ),
                          SizedBox(height: scaled(16)),
                          Text(
                            _difficulty == Difficulty.hard
                                ? '어려운 문제를 신중하게 만드는 중...'
                                : '노트와 요약을 분석해서\n객관식 문제 10개를 준비하는 중입니다',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: scaled(13),
                              color: colors.textFaint,
                              height: 20 / 13,
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Playing ────────────────────────────────────────────────────────────
  Widget _playing(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final colors = context.colors;
    final question = _questions[_idx];
    final progress = (_idx + 1) / _questions.length;

    // The choice the user tapped for this question (only while feedback shows).
    final picked = _feedback != null && _answers.length > _idx
        ? _answers[_idx]
        : null;

    Widget option(int i) {
      final key = '$i';
      final isAnswer = question.answer == key;
      final isPicked = picked == key;
      var background = colors.surface;
      var foreground = colors.text;
      var badgeBg = colors.primarySoft;
      var badgeFg = colors.primary;
      Widget? trailing;
      if (_feedback != null && isAnswer) {
        background = colors.primary;
        foreground = badgeFg = colors.onPrimary;
        badgeBg = colors.onPrimary.withValues(alpha: 0.18);
        trailing = AppIcon(
          'checkmark',
          size: scaled(20),
          color: colors.onPrimary,
        );
      } else if (_feedback != null && isPicked) {
        background = colors.danger;
        foreground = badgeFg = Colors.white;
        badgeBg = Colors.white.withValues(alpha: 0.2);
        trailing = AppIcon('close', size: scaled(20), color: Colors.white);
      } else if (_feedback != null) {
        foreground = colors.textFaint;
      }
      return FadeSlideIn(
        key: ValueKey('$_idx-$i'),
        index: i + 1,
        offsetY: 14,
        child: Padding(
          padding: EdgeInsets.only(bottom: scaled(10)),
          child: Tap(
            activeOpacity: 0.85,
            onTap: _feedback == null ? () => _answer(key) : null,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOut,
              padding: EdgeInsets.symmetric(
                horizontal: scaled(14),
                vertical: scaled(14),
              ),
              decoration: BoxDecoration(
                color: background,
                borderRadius: BorderRadius.circular(kSharp),
              ),
              child: Row(
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    width: scaled(30),
                    height: scaled(30),
                    decoration: BoxDecoration(
                      color: badgeBg,
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '${i + 1}',
                      style: TextStyle(
                        fontSize: scaled(14),
                        fontWeight: FontWeight.w800,
                        color: badgeFg,
                      ),
                    ),
                  ),
                  SizedBox(width: scaled(12)),
                  Expanded(
                    child: Text(
                      question.options[i],
                      style: TextStyle(
                        fontSize: scaled(15),
                        fontWeight: FontWeight.w600,
                        color: foreground,
                        height: 1.4,
                      ),
                    ),
                  ),
                  if (trailing != null) ...[
                    SizedBox(width: scaled(8)),
                    trailing,
                  ],
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(scaled(24), 0, scaled(24), scaled(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _header(
            context,
            center: Text(
              '${_idx + 1} / ${_questions.length}',
              style: TextStyle(
                fontSize: scaled(13),
                color: colors.textMuted,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          ClipRRect(
            borderRadius: BorderRadius.circular(scaled(3)),
            child: SizedBox(
              height: scaled(6),
              child: Stack(
                children: [
                  Container(color: colors.surface),
                  TweenAnimationBuilder<double>(
                    tween: Tween(end: progress),
                    duration: const Duration(milliseconds: 400),
                    curve: Curves.easeOutCubic,
                    builder: (_, v, _) => FractionallySizedBox(
                      widthFactor: v,
                      child: Container(color: colors.primary),
                    ),
                  ),
                ],
              ),
            ),
          ),
          SizedBox(height: scaled(16)),
          Expanded(
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                AnimatedBuilder(
                  animation: _qAnim,
                  builder: (_, child) {
                    final progress = Curves.easeOutCubic.transform(
                      _qAnim.value,
                    );
                    return Opacity(
                      opacity: progress,
                      child: Transform.translate(
                        offset: Offset(0, 20 * (1 - progress)),
                        child: child,
                      ),
                    );
                  },
                  child: Container(
                    padding: EdgeInsets.all(scaled(22)),
                    decoration: BoxDecoration(
                      color: colors.surface,
                      borderRadius: BorderRadius.circular(kSharp),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              '문제 ${_idx + 1}',
                              style: _label(scaled, colors),
                            ),
                            const Spacer(),
                            if (_timerOn)
                              _CountdownRing(
                                key: ValueKey(_idx),
                                seconds: _timerSeconds,
                                onExpire: _timeExpired,
                                paused: _feedback != null,
                                size: scaled(52),
                              ),
                          ],
                        ),
                        SizedBox(height: scaled(10)),
                        Text(
                          question.question,
                          style: TextStyle(
                            fontSize: scaled(19),
                            fontWeight: FontWeight.w700,
                            color: colors.text,
                            height: 1.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SizedBox(height: scaled(14)),
                for (var i = 0; i < question.options.length; i++) option(i),
                if (!_timerOn && _feedback == null)
                  Padding(
                    padding: EdgeInsets.only(top: scaled(6)),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        AppIcon(
                          'bulb-outline',
                          size: scaled(16),
                          color: colors.textFaint,
                        ),
                        SizedBox(width: scaled(6)),
                        Text(
                          _encouragements[_idx % _encouragements.length],
                          style: TextStyle(
                            fontSize: scaled(13),
                            color: colors.textFaint,
                            fontWeight: FontWeight.w600,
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

  // ── Results ────────────────────────────────────────────────────────────
  Widget _results(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final colors = context.colors;
    var score = 0;
    for (var i = 0; i < _answers.length && i < _questions.length; i++) {
      if (_answers[i] == _questions[i].answer) score++;
    }
    final pct = _questions.isEmpty
        ? 0
        : (score / _questions.length * 100).round();
    final difficultyLabel = _difficultyOptions
        .firstWhere((option) => option.difficulty == _difficulty)
        .label;

    Widget footer({
      required bool primary,
      required String icon,
      required String label,
      required VoidCallback onTap,
    }) => Expanded(
      child: Tap(
        activeOpacity: 0.85,
        onTap: onTap,
        child: Container(
          padding: EdgeInsets.symmetric(vertical: scaled(16)),
          decoration: BoxDecoration(
            color: primary ? colors.primary : colors.surface,
            borderRadius: BorderRadius.circular(kSharp),
            boxShadow: primary ? primaryShadow(colors.primary) : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AppIcon(
                icon,
                size: scaled(15),
                color: primary ? colors.onPrimary : colors.text,
              ),
              SizedBox(width: scaled(8)),
              Text(
                label,
                style: TextStyle(
                  fontSize: scaled(14),
                  fontWeight: FontWeight.w700,
                  color: primary ? colors.onPrimary : colors.text,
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
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _header(
            context,
            center: Text(
              '결과',
              style: TextStyle(
                fontSize: scaled(13),
                color: colors.textMuted,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          ScoreHeader(
            score: score,
            total: _questions.length,
            percentage: pct,
            big: true,
          ),
          Padding(
            padding: EdgeInsets.only(top: scaled(8), bottom: scaled(28)),
            child: Text(
              '난이도: $difficultyLabel${_timerOn ? ' · $_timerSeconds초' : ' · 타이머 없음'}',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: scaled(11),
                color: colors.textFaint,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.4,
              ),
            ),
          ),
          SizedBox(height: scaled(8)),
          Text('문제 해설', style: _label(scaled, colors)),
          SizedBox(height: scaled(12)),
          for (var i = 0; i < _questions.length; i++)
            ReviewCard(
              index: i,
              question: _questions[i].question,
              options: _questions[i].options,
              answer: _questions[i].answer,
              userAnswer: i < _answers.length ? _answers[i] : '',
              explanation: _questions[i].explanation,
            ),
          SizedBox(height: scaled(16)),
          Row(
            children: [
              footer(
                primary: false,
                icon: 'arrow-back',
                label: '돌아가기',
                onTap: () => context.pop(),
              ),
              SizedBox(width: scaled(10)),
              footer(
                primary: true,
                icon: 'refresh',
                label: '다시 풀기',
                onTap: _retake,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Big score circle + encouragement (quiz results and history review sheet).
class ScoreHeader extends StatelessWidget {
  final int score;
  final int total;
  final int percentage;
  final bool big;
  final String? subtitle;
  const ScoreHeader({
    super.key,
    required this.score,
    required this.total,
    required this.percentage,
    this.big = false,
    this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final colors = context.colors;
    final size = scaled(big ? 140 : 120);
    return Column(
      children: [
        SizedBox(height: scaled(big ? 20 : 8)),
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: colors.primary,
            shape: BoxShape.circle,
            boxShadow: primaryShadow(
              colors.primary,
              opacity: 0.25,
              blur: 14,
              dy: 6,
            ),
          ),
          alignment: Alignment.center,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: '$score',
                      style: TextStyle(
                        fontSize: scaled(big ? 48 : 40),
                        fontWeight: FontWeight.w800,
                        color: colors.onPrimary,
                      ),
                    ),
                    TextSpan(
                      text: '/$total',
                      style: TextStyle(
                        fontSize: scaled(big ? 28 : 22),
                        fontWeight: FontWeight.w800,
                        color: colors.onPrimary.withValues(alpha: 0.75),
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                '$percentage%',
                style: TextStyle(
                  fontSize: scaled(big ? 12 : 11),
                  color: onPrimaryAlpha(0.85),
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.6,
                ),
              ),
            ],
          ),
        ),
        SizedBox(height: scaled(big ? 20 : 14)),
        Text(
          encouragementFor(percentage),
          style: TextStyle(
            fontSize: scaled(big ? 22 : 20),
            fontWeight: FontWeight.w800,
            color: colors.text,
          ),
        ),
        SizedBox(height: scaled(big ? 6 : 4)),
        Text(
          '$score개 정답, ${total - score}개 오답',
          style: TextStyle(
            fontSize: scaled(big ? 14 : 13),
            color: colors.textMuted,
          ),
        ),
        if (subtitle != null) ...[
          SizedBox(height: scaled(4)),
          Text(
            subtitle!,
            style: TextStyle(fontSize: scaled(11), color: colors.textFaint),
          ),
        ],
      ],
    );
  }
}

/// One explained question (quiz results + history review sheet).
class ReviewCard extends StatelessWidget {
  final int index;
  final String question;
  final List<String> options; // empty for old O/X attempts
  final String answer;
  final String userAnswer;
  final String explanation;
  final String blankMark;
  const ReviewCard({
    super.key,
    required this.index,
    required this.question,
    this.options = const [],
    required this.answer,
    required this.userAnswer,
    required this.explanation,
    this.blankMark = '—',
  });

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final colors = context.colors;
    final correct = userAnswer == answer;
    final small = TextStyle(
      fontSize: scaled(11),
      color: colors.textFaint,
      fontWeight: FontWeight.w600,
    );
    return Container(
      margin: EdgeInsets.only(bottom: scaled(10)),
      padding: EdgeInsets.all(scaled(16)),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(kSharp),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: scaled(28),
            height: scaled(28),
            margin: EdgeInsets.only(top: scaled(1)),
            decoration: BoxDecoration(
              color: correct ? colors.primary : colors.danger,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: AppIcon(
              correct ? 'checkmark' : 'close',
              size: scaled(16),
              color: colors.onPrimary,
            ),
          ),
          SizedBox(width: scaled(12)),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${index + 1}. $question',
                  style: TextStyle(
                    fontSize: scaled(14),
                    fontWeight: FontWeight.w700,
                    color: colors.text,
                    height: 20 / 14,
                  ),
                ),
                SizedBox(height: scaled(8)),
                if (options.isEmpty)
                  // Old O/X attempt.
                  Row(
                    children: [
                      Text('정답:', style: small),
                      SizedBox(width: scaled(8)),
                      Text(
                        answer,
                        style: TextStyle(
                          fontSize: scaled(12),
                          fontWeight: FontWeight.w800,
                          color: colors.primary,
                        ),
                      ),
                      if (!correct) ...[
                        SizedBox(width: scaled(8)),
                        Text('· 내 답:', style: small),
                        SizedBox(width: scaled(8)),
                        Text(
                          userAnswer.isEmpty ? blankMark : userAnswer,
                          style: TextStyle(
                            fontSize: scaled(12),
                            fontWeight: FontWeight.w800,
                            color: colors.danger,
                          ),
                        ),
                      ],
                    ],
                  )
                else
                  for (var o = 0; o < options.length; o++)
                    Builder(
                      builder: (_) {
                        final isAnswer = answer == '$o';
                        final isMine = userAnswer == '$o';
                        final color = isAnswer
                            ? colors.primary
                            : isMine
                            ? colors.danger
                            : colors.textMuted;
                        return Padding(
                          padding: EdgeInsets.only(bottom: scaled(4)),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${o + 1}.',
                                style: TextStyle(
                                  fontSize: scaled(12),
                                  fontWeight: FontWeight.w800,
                                  color: color,
                                ),
                              ),
                              SizedBox(width: scaled(6)),
                              Expanded(
                                child: Text(
                                  options[o],
                                  style: TextStyle(
                                    fontSize: scaled(12),
                                    height: 1.4,
                                    color: color,
                                    fontWeight: isAnswer || isMine
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                  ),
                                ),
                              ),
                              if (isAnswer)
                                Text(
                                  ' 정답',
                                  style: TextStyle(
                                    fontSize: scaled(11),
                                    fontWeight: FontWeight.w800,
                                    color: colors.primary,
                                  ),
                                ),
                              if (isMine && !isAnswer)
                                Text(
                                  ' 내 답',
                                  style: TextStyle(
                                    fontSize: scaled(11),
                                    fontWeight: FontWeight.w800,
                                    color: colors.danger,
                                  ),
                                ),
                            ],
                          ),
                        );
                      },
                    ),
                if (options.isNotEmpty && userAnswer.isEmpty)
                  Text(
                    '시간 초과로 답하지 못했어요',
                    style: TextStyle(
                      fontSize: scaled(11),
                      color: colors.danger,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                SizedBox(height: scaled(10)),
                Text(
                  explanation,
                  style: TextStyle(
                    fontSize: scaled(12),
                    color: colors.textMuted,
                    height: 18 / 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CountdownRing extends StatefulWidget {
  final int seconds;
  final VoidCallback onExpire;
  final bool paused;
  final double? size;
  const _CountdownRing({
    super.key,
    required this.seconds,
    required this.onExpire,
    required this.paused,
    this.size,
  });
  @override
  State<_CountdownRing> createState() => _CountdownRingState();
}

class _CountdownRingState extends State<_CountdownRing>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: Duration(seconds: widget.seconds),
  )..forward();
  bool _expired = false;

  @override
  void initState() {
    super.initState();
    _c.addStatusListener((s) {
      if (s == AnimationStatus.completed && !_expired) {
        _expired = true;
        widget.onExpire();
      }
    });
  }

  @override
  void didUpdateWidget(_CountdownRing old) {
    super.didUpdateWidget(old);
    if (widget.paused && _c.isAnimating) _c.stop();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final colors = context.colors;
    final size = widget.size ?? scaled(200);
    final scale = size / scaled(200);
    final stroke = scaled(12) * scale.clamp(0.45, 1.0);
    return AnimatedBuilder(
      animation: _c,
      builder: (_, _) {
        final remaining = (widget.seconds * (1 - _c.value)).ceil();
        return SizedBox(
          width: size,
          height: size,
          child: CustomPaint(
            painter: RingPainter(
              progress: 1 - _c.value,
              track: colors.surface,
              color: remaining <= 5 ? colors.danger : colors.primary,
              strokeWidth: stroke,
              radius: (size - stroke) / 2,
            ),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '$remaining',
                    style: TextStyle(
                      fontSize: scaled(40) * scale.clamp(0.4, 1.0),
                      fontWeight: FontWeight.w800,
                      color: colors.text,
                      height: 1.05,
                    ),
                  ),
                  if (scale > 0.6) ...[
                    SizedBox(height: scaled(2)),
                    Text(
                      '초',
                      style: TextStyle(
                        fontSize: scaled(18),
                        color: colors.textFaint,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
