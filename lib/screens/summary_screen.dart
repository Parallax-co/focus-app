// app/summary.tsx — runs the AI summary, then saves the full session
// (note + summary + shrunk photos) and shows a "기록에 저장됐어요" toast with
// an undo-style 삭제 button.
import 'dart:async';

import 'package:flutter/material.dart';

import '../theme/themes.dart';
import 'package:go_router/go_router.dart';

import '../services/timelapse.dart';
import '../services/ai_summary.dart';
import '../services/leaderboard.dart';
import '../services/photo.dart';
import '../services/storage.dart';
import '../utils/format.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_shell.dart';
import '../widgets/common.dart';

class SummaryArgs {
  final String sessionId;
  final String noteText;
  final int durationMs;
  final int startTime;
  final List<String> photoUris;
  final String subject;
  final bool isPublic;
  const SummaryArgs({
    required this.sessionId,
    required this.noteText,
    required this.durationMs,
    required this.startTime,
    required this.photoUris,
    required this.subject,
    required this.isPublic,
  });
}

class SummaryScreen extends StatefulWidget {
  final SummaryArgs args;
  const SummaryScreen({super.key, required this.args});
  @override
  State<SummaryScreen> createState() => _SummaryScreenState();
}

class _SummaryScreenState extends State<SummaryScreen> {
  String _summary = '';
  bool _loading = true;
  String? _error;
  bool _toast = false;
  Timer? _toastTimer;
  bool _disposed = false;

  SummaryArgs get a => widget.args;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _run());
  }

  @override
  void dispose() {
    _disposed = true;
    _toastTimer?.cancel();
    // Never leave the tab bar hidden for other screens.
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => hideTabBar.value = false,
    );
    super.dispose();
  }

  void _setLoading(bool v) {
    _loading = v;
    hideTabBar.value = v;
  }

  Future<void> _run() async {
    setState(() {
      _setLoading(true);
      _error = null;
    });
    try {
      final summary = await fetchAiSummary(a.noteText, a.photoUris);
      if (!_disposed) {
        setState(() {
          _summary = summary;
          _setLoading(false);
        });
      }
      // Save even if the user already navigated away.
      final uploaded = a.photoUris.isEmpty
          ? <String>[]
          : await uploadPhotos(a.photoUris);
      await saveSession(
        id: a.sessionId,
        startTime: a.startTime,
        durationMs: a.durationMs,
        noteText: a.noteText,
        aiSummary: summary,
        subject: a.subject.isEmpty ? '기타' : a.subject,
        photoUris: uploaded,
        isPublic: a.isPublic,
      );
      if (!_disposed) _showToast();
      syncMyLeaderboardEntry().catchError(
        (e) => debugPrint('leaderboard sync failed: $e'),
      );
    } catch (e) {
      if (!_disposed) {
        setState(() {
          _error = e.toString().replaceFirst('Exception: ', '');
          _setLoading(false);
        });
      }
    }
  }

  void _showToast() {
    setState(() => _toast = true);
    _toastTimer?.cancel();
    _toastTimer = Timer(const Duration(seconds: 6), () {
      if (mounted) setState(() => _toast = false);
    });
  }

  Future<void> _discard() async {
    setState(() => _toast = false);
    await deleteSession(a.sessionId);
    await deleteTimelapse(a.sessionId);
    if (mounted) context.go('/');
  }

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final colors = context.colors;
    final width = MediaQuery.sizeOf(context).width;
    final gap = scaled(10);
    final tile = ((width - scaled(24) * 2 - gap * 2) / 3).floorToDouble();
    final start = DateTime.fromMillisecondsSinceEpoch(a.startTime);
    final label = TextStyle(
      fontSize: scaled(11),
      color: colors.textFaint,
      fontWeight: FontWeight.w600,
    );

    Widget stat(String l, String v) => Expanded(
      child: Container(
        padding: EdgeInsets.all(scaled(18)),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(kSharp),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l, style: label),
            SizedBox(height: scaled(6)),
            OneLineText(
              v,
              alignment: Alignment.centerLeft,
              style: TextStyle(
                fontSize: scaled(20).clamp(0, 26),
                fontWeight: FontWeight.bold,
                color: colors.text,
              ),
            ),
          ],
        ),
      ),
    );

    Widget bottomBtn({
      required bool primary,
      required String icon,
      required String text,
      required VoidCallback onTap,
    }) => Expanded(
      child: Tap(
        activeOpacity: 0.85,
        onTap: onTap,
        child: Container(
          padding: EdgeInsets.all(scaled(18)),
          decoration: BoxDecoration(
            color: primary ? colors.primary : colors.surface,
            borderRadius: BorderRadius.circular(kSharp),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AppIcon(
                icon,
                size: scaled(16),
                color: primary ? colors.onPrimary : colors.text,
              ),
              SizedBox(width: scaled(8)),
              Text(
                text,
                style: TextStyle(
                  color: primary ? colors.onPrimary : colors.text,
                  fontWeight: FontWeight.w700,
                  fontSize: scaled(14),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    return Scaffold(
      backgroundColor: colors.bg,
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                scaled(24),
                0,
                scaled(24),
                scaled(120),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: EdgeInsets.only(
                      top: scaled(24),
                      bottom: scaled(28),
                    ),
                    child: Column(
                      children: [
                        Container(
                          width: scaled(80),
                          height: scaled(80),
                          margin: EdgeInsets.only(bottom: scaled(18)),
                          decoration: BoxDecoration(
                            color: colors.primary,
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: AppIcon(
                            'sparkles',
                            size: scaled(32),
                            color: colors.onPrimary,
                          ),
                        ),
                        Text(
                          '정리 완료!',
                          style: TextStyle(
                            fontSize: scaled(26).clamp(0, 32),
                            fontWeight: FontWeight.bold,
                            color: colors.text,
                          ),
                        ),
                        SizedBox(height: scaled(6)),
                        Text(
                          '오늘의 학습을 깔끔하게 정리했어요',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: scaled(14),
                            color: colors.textMuted,
                            height: 22 / 14,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Row(
                    children: [
                      stat('집중 시간', formatMs(a.durationMs)),
                      SizedBox(width: scaled(12)),
                      stat('날짜', formatKDate(start)),
                    ],
                  ),
                  SizedBox(height: scaled(24)),
                  if (a.photoUris.isNotEmpty) ...[
                    Text('첨부 사진 (${a.photoUris.length})', style: label),
                    SizedBox(height: scaled(8)),
                    Wrap(
                      spacing: gap,
                      runSpacing: gap,
                      children: [
                        for (final uri in a.photoUris)
                          GestureDetector(
                            onTap: () => showPhotoPreview(context, uri),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(kSharp),
                              child: SizedBox(
                                width: tile,
                                height: tile,
                                child: PhotoImage(uri),
                              ),
                            ),
                          ),
                      ],
                    ),
                    SizedBox(height: scaled(20)),
                  ],
                  Text('작성한 노트', style: label),
                  SizedBox(height: scaled(8)),
                  Container(
                    padding: EdgeInsets.all(scaled(16)),
                    decoration: BoxDecoration(
                      color: colors.surface,
                      borderRadius: BorderRadius.circular(kSharp),
                    ),
                    child: Text(
                      a.noteText.isEmpty ? '작성된 노트가 없습니다.' : a.noteText,
                      style: TextStyle(
                        fontSize: scaled(14),
                        color: colors.text,
                        height: 22 / 14,
                      ),
                    ),
                  ),
                  SizedBox(height: scaled(20)),
                  Text('AI 요약', style: label),
                  SizedBox(height: scaled(8)),
                  Container(
                    padding: EdgeInsets.all(scaled(16)),
                    decoration: BoxDecoration(
                      color: colors.surfaceAlt,
                      borderRadius: BorderRadius.circular(kSharp),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            AppIcon(
                              'sparkles',
                              size: scaled(13),
                              color: colors.primary,
                            ),
                            SizedBox(width: scaled(6)),
                            Text(
                              'Study Summary',
                              style: TextStyle(
                                fontSize: scaled(12),
                                color: colors.primary,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: scaled(10)),
                        if (_loading)
                          Padding(
                            padding: EdgeInsets.symmetric(vertical: scaled(20)),
                            child: Center(
                              child: Column(
                                children: [
                                  SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.4,
                                      color: colors.primary,
                                    ),
                                  ),
                                  SizedBox(height: scaled(10)),
                                  Text(
                                    a.photoUris.isNotEmpty
                                        ? '사진 ${a.photoUris.length}장과 노트를 분석하는 중...'
                                        : '노트를 분석하는 중...',
                                    style: TextStyle(
                                      fontSize: scaled(13),
                                      color: colors.textFaint,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                        else if (_error != null) ...[
                          Text(
                            '요약 생성 실패:',
                            style: TextStyle(
                              fontSize: scaled(13),
                              color: colors.danger,
                            ),
                          ),
                          Text(
                            _error!,
                            style: TextStyle(
                              fontSize: scaled(13),
                              color: colors.danger,
                            ),
                          ),
                          SizedBox(height: scaled(10)),
                          Tap(
                            onTap: _run,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                AppIcon(
                                  'refresh-outline',
                                  size: scaled(14),
                                  color: colors.primary,
                                ),
                                SizedBox(width: scaled(4)),
                                Text(
                                  '다시 시도',
                                  style: TextStyle(
                                    fontSize: scaled(12),
                                    color: colors.primary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ] else
                          SelectableText(
                            _summary,
                            style: TextStyle(
                              fontSize: scaled(13),
                              color: colors.textMuted,
                              height: 22 / 13,
                            ),
                          ),
                      ],
                    ),
                  ),
                  SizedBox(height: scaled(28)),
                  if (!_loading)
                    Row(
                      children: [
                        bottomBtn(
                          primary: false,
                          icon: 'home-outline',
                          text: '홈',
                          onTap: () => context.go('/'),
                        ),
                        SizedBox(width: scaled(10)),
                        bottomBtn(
                          primary: true,
                          icon: 'time-outline',
                          text: '학습 기록 보기',
                          onTap: () => context.go('/history'),
                        ),
                      ],
                    ),
                ],
              ),
            ),
            _SaveToast(visible: _toast, onDiscard: _discard),
          ],
        ),
      ),
    );
  }
}

class _SaveToast extends StatelessWidget {
  final bool visible;
  final VoidCallback onDiscard;
  const _SaveToast({required this.visible, required this.onDiscard});

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final colors = context.colors;
    return AnimatedPositioned(
      duration: Duration(milliseconds: visible ? 400 : 250),
      curve: visible ? Curves.easeOutBack : Curves.easeIn,
      top: visible ? 10 : -120,
      left: scaled(16),
      right: scaled(16),
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 200),
        opacity: visible ? 1 : 0,
        child: IgnorePointer(
          ignoring: !visible,
          child: Container(
            padding: EdgeInsets.symmetric(
              vertical: scaled(14),
              horizontal: scaled(18),
            ),
            decoration: BoxDecoration(
              color: const Color(0xFF1B2333),
              borderRadius: BorderRadius.circular(kSharp),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x40000000),
                  blurRadius: 12,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  padding: EdgeInsets.all(scaled(7)),
                  decoration: BoxDecoration(
                    color: colors.primary,
                    borderRadius: BorderRadius.circular(scaled(10)),
                  ),
                  child: AppIcon(
                    'checkmark',
                    size: scaled(14),
                    color: Colors.white,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '기록에 저장됐어요',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: scaled(13),
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        '저장하지 않으려면 삭제하세요',
                        style: TextStyle(
                          color: const Color(0xFFAAAAAA),
                          fontSize: scaled(11),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Tap(
                  activeOpacity: 0.75,
                  onTap: onDiscard,
                  child: Container(
                    padding: EdgeInsets.symmetric(
                      vertical: scaled(7),
                      horizontal: scaled(12),
                    ),
                    decoration: BoxDecoration(
                      color: const Color.fromRGBO(255, 255, 255, 0.1),
                      borderRadius: BorderRadius.circular(scaled(10)),
                    ),
                    child: Text(
                      '삭제',
                      style: TextStyle(
                        color: colors.danger,
                        fontWeight: FontWeight.w700,
                        fontSize: scaled(12),
                      ),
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
