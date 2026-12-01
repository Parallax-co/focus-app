// app/history.tsx — totals strip, search, sessions grouped by day, and a
// detail sheet (photos, editable note → regenerated AI summary, quiz history,
// start a 객관식 quiz, delete).
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../router.dart';
import '../services/ai_summary.dart';
import '../services/storage.dart';
import '../theme/themes.dart';
import '../utils/format.dart';
import '../services/timelapse.dart';
import '../widgets/timelapse_widgets.dart';
import '../widgets/app_icon.dart';
import '../widgets/common.dart';
import '../widgets/motion.dart';
import '../widgets/orbi.dart';
import 'history_stats_screen.dart';
import 'quiz_screen.dart';

List<(String, List<Session>)> _group(List<Session> sessions) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final yesterday = DateTime(now.year, now.month, now.day - 1);
  final map = <String, List<Session>>{};
  for (final s in sessions) {
    final d = s.start;
    final day = DateTime(d.year, d.month, d.day);
    final label = day == today
        ? '오늘'
        : day == yesterday
        ? '어제'
        : formatKDate(d);
    map.putIfAbsent(label, () => []).add(s);
  }
  return map.entries.map((e) => (e.key, e.value)).toList();
}

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});
  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> with RouteFocusReload {
  List<Session> _sessions = [];
  Set<String> _timelapses = {};
  final _search = TextEditingController();

  @override
  String get focusPath => '/history';

  @override
  void onRouteFocused() => _load();

  Future<void> _load() async {
    final s = await getSessions();
    final t = await timelapseIds();
    if (mounted) {
      setState(() {
        _sessions = s;
        _timelapses = t;
      });
    }
  }

  @override
  void initState() {
    super.initState();
    _search.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _open(Session s) async {
    await openSessionDetail(context, s, _load);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    final colors = context.colors;
    final q = _search.text.trim().toLowerCase();
    final filtered = q.isEmpty
        ? _sessions
        : _sessions
              .where(
                (s) =>
                    (s.subject ?? '').toLowerCase().contains(q) ||
                    (s.noteText ?? '').toLowerCase().contains(q),
              )
              .toList();
    final groups = _group(filtered);
    return Scaffold(
      backgroundColor: colors.pageBg,
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(rs(20), 0, rs(20), rs(48)),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          children: staggered([
            SizedBox(height: rs(20)),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: rs(4)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '기록',
                    style: TextStyle(
                      fontSize: rs(28).clamp(0, 34),
                      fontWeight: FontWeight.w800,
                      color: colors.text,
                    ),
                  ),
                  SizedBox(height: rs(2)),
                  Text(
                    '그동안 쌓아온 집중의 시간들',
                    style: TextStyle(fontSize: rs(13), color: colors.textFaint),
                  ),
                ],
              ),
            ),
            SizedBox(height: rs(18)),

            // Summary card: tap to expand it into detailed stats.
            HistorySummaryCard(sessions: _sessions),
            SizedBox(height: rs(12)),

            // Study Replay entry
            Tap(
              activeOpacity: 0.9,
              onTap: () => context.push('/replay'),
              child: Container(
                padding: EdgeInsets.symmetric(
                  horizontal: rs(16),
                  vertical: rs(14),
                ),
                decoration: BoxDecoration(
                  color: colors.primarySoft,
                  borderRadius: BorderRadius.circular(kSharp),
                ),
                child: Row(
                  children: [
                    AppIcon('replay', size: rs(20), color: colors.primary),
                    SizedBox(width: rs(10)),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '스터디 리플레이',
                            style: TextStyle(
                              fontSize: rs(14),
                              fontWeight: FontWeight.w800,
                              color: colors.primary,
                            ),
                          ),
                          Text(
                            '오늘 하루와 이번 주를 한눈에 다시 보기',
                            style: TextStyle(
                              fontSize: rs(12),
                              color: colors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    AppIcon(
                      'chevron-forward',
                      size: rs(20),
                      color: colors.primary,
                    ),
                  ],
                ),
              ),
            ),
            SizedBox(height: rs(14)),

            // Search
            Container(
              height: rs(48),
              padding: EdgeInsets.symmetric(horizontal: rs(16)),
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: BorderRadius.circular(kSharp),
              ),
              child: Row(
                children: [
                  AppIcon(
                    'search-outline',
                    size: rs(18),
                    color: colors.textFaint,
                  ),
                  SizedBox(width: rs(10)),
                  Expanded(
                    child: TextField(
                      controller: _search,
                      style: TextStyle(fontSize: rs(14), color: colors.text),
                      decoration: InputDecoration(
                        isCollapsed: true,
                        border: InputBorder.none,
                        hintText: '과목 또는 노트 내용 검색',
                        hintStyle: TextStyle(
                          color: colors.textFaint,
                          fontSize: rs(14),
                        ),
                      ),
                    ),
                  ),
                  if (_search.text.isNotEmpty)
                    Tap(
                      onTap: _search.clear,
                      child: AppIcon(
                        'close-circle',
                        size: rs(18),
                        color: colors.textFaint,
                      ),
                    ),
                ],
              ),
            ),
            SizedBox(height: rs(22)),

            if (groups.isEmpty)
              Padding(
                padding: EdgeInsets.symmetric(vertical: rs(36)),
                child: OrbiEmpty(
                  key: ValueKey(q.isNotEmpty),
                  mood: q.isNotEmpty ? OrbiMood.surprised : OrbiMood.normal,
                  activity: q.isNotEmpty
                      ? OrbiActivity.reviewing
                      : OrbiActivity.planning,
                  title: q.isNotEmpty ? '검색 결과가 없어요' : '아직 기록이 없어요',
                  subtitle: q.isNotEmpty
                      ? '다른 단어로 검색해보세요'
                      : '집중 세션을 끝내면 여기에 쌓여요',
                  size: 130,
                ),
              )
            else
              for (final g in groups) ...[
                Padding(
                  padding: EdgeInsets.fromLTRB(rs(4), 0, rs(4), rs(10)),
                  child: Row(
                    children: [
                      Text(
                        g.$1,
                        style: TextStyle(
                          fontSize: rs(14),
                          fontWeight: FontWeight.w800,
                          color: colors.text,
                        ),
                      ),
                      SizedBox(width: rs(8)),
                      Text(
                        '${g.$2.length}개',
                        style: TextStyle(
                          fontSize: rs(12),
                          color: colors.textFaint,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        formatMs(g.$2.fold<int>(0, (a, s) => a + s.durationMs)),
                        style: TextStyle(
                          fontSize: rs(13),
                          color: colors.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                for (final s in g.$2)
                  _SessionCard(
                    session: s,
                    hasTimelapse: _timelapses.contains(s.id),
                    onTap: () => _open(s),
                  ),
                SizedBox(height: rs(14)),
              ],
          ]),
        ),
      ),
    );
  }
}

class _SessionCard extends StatelessWidget {
  final Session session;
  final VoidCallback onTap;
  final bool hasTimelapse;
  const _SessionCard({
    required this.session,
    required this.onTap,
    this.hasTimelapse = false,
  });

  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    final colors = context.colors;
    final s = session;
    final note = s.noteText?.trim() ?? '';
    final title = (s.subject?.isNotEmpty ?? false) ? s.subject! : '공부 세션';
    final hasSummary = (s.aiSummary?.trim() ?? '').isNotEmpty;

    Widget tag(String icon, String label) => Container(
      margin: EdgeInsets.only(right: rs(6)),
      padding: EdgeInsets.symmetric(horizontal: rs(8), vertical: rs(4)),
      decoration: BoxDecoration(
        color: colors.bg,
        borderRadius: BorderRadius.circular(rs(8)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppIcon(icon, size: rs(12), color: colors.textMuted),
          SizedBox(width: rs(4)),
          Text(
            label,
            style: TextStyle(
              fontSize: rs(11),
              color: colors.textMuted,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );

    return Padding(
      padding: EdgeInsets.only(bottom: rs(8)),
      child: Tap(
        activeOpacity: 0.75,
        onTap: onTap,
        child: Container(
          padding: EdgeInsets.all(rs(16)),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(kSharp),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: rs(42),
                height: rs(42),
                decoration: BoxDecoration(
                  color: colors.primarySoft,
                  borderRadius: BorderRadius.circular(kSharp),
                ),
                alignment: Alignment.center,
                child: Text(
                  title.characters.first,
                  style: TextStyle(
                    fontSize: rs(17),
                    fontWeight: FontWeight.w800,
                    color: colors.primary,
                  ),
                ),
              ),
              SizedBox(width: rs(12)),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: rs(15),
                              fontWeight: FontWeight.w700,
                              color: colors.text,
                            ),
                          ),
                        ),
                        SizedBox(width: rs(8)),
                        Text(
                          formatMs(s.durationMs),
                          style: TextStyle(
                            fontSize: rs(15),
                            fontWeight: FontWeight.w800,
                            color: colors.primary,
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: rs(3)),
                    Text(
                      formatClock(s.start),
                      style: TextStyle(
                        fontSize: rs(12),
                        color: colors.textFaint,
                      ),
                    ),
                    if (note.isNotEmpty) ...[
                      SizedBox(height: rs(8)),
                      Text(
                        note,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: rs(13),
                          color: colors.textMuted,
                          height: 1.45,
                        ),
                      ),
                    ],
                    if (s.allPhotos.isNotEmpty ||
                        hasSummary ||
                        hasTimelapse) ...[
                      SizedBox(height: rs(10)),
                      Row(
                        children: [
                          if (hasTimelapse) tag('timelapse', '타임랩스'),
                          if (s.allPhotos.isNotEmpty)
                            tag('image-outline', '사진 ${s.allPhotos.length}'),
                          if (hasSummary) tag('sparkles', 'AI 요약'),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Detail sheet ─────────────────────────────────────────────────────────

/// Opens the session detail sheet (notes, photos, quiz, delete).
/// [onChanged] runs after an edit or delete inside the sheet.
Future<void> openSessionDetail(
  BuildContext context,
  Session s,
  Future<void> Function() onChanged,
) => showAppSheet(
  context,
  maxHeightFactor: 0.82,
  barrier: const Color.fromRGBO(0, 0, 0, 0.45),
  padding: const EdgeInsets.fromLTRB(22, 14, 22, 0),
  handleWidth: 38,
  handleGap: 18,
  builder: (_) => _DetailSheet(session: s, onChanged: onChanged),
);

class _DetailSheet extends StatefulWidget {
  final Session session;
  final Future<void> Function() onChanged;
  const _DetailSheet({required this.session, required this.onChanged});
  @override
  State<_DetailSheet> createState() => _DetailSheetState();
}

class _DetailSheetState extends State<_DetailSheet> {
  late Session _s = widget.session;
  List<QuizAttempt> _attempts = [];
  bool _editing = false;
  late final _edit = TextEditingController(text: _s.noteText ?? '');
  bool _savingNote = false;
  bool _regenerating = false;

  @override
  void initState() {
    super.initState();
    getQuizAttempts().then((all) {
      if (mounted)
        setState(
          () => _attempts = all.where((a) => a.sessionId == _s.id).toList(),
        );
    });
  }

  @override
  void dispose() {
    _edit.dispose();
    super.dispose();
  }

  Future<void> _reloadSelf() async {
    await widget.onChanged();
    final all = await getSessions();
    final updated = all.where((x) => x.id == _s.id);
    if (updated.isNotEmpty && mounted) setState(() => _s = updated.first);
  }

  void _startQuiz() {
    if ((_s.noteText?.trim() ?? '').isEmpty &&
        (_s.aiSummary?.trim() ?? '').isEmpty) {
      showAlert(context, '퀴즈를 만들 수 없어요', '노트나 AI 요약이 있어야 퀴즈를 만들 수 있습니다.');
      return;
    }
    final router = GoRouter.of(context);
    Navigator.of(context).pop();
    Future.delayed(const Duration(milliseconds: 250), () {
      router.push(
        '/quiz',
        extra: QuizArgs(
          noteText: _s.noteText ?? '',
          aiSummary: _s.aiSummary ?? '',
          subject: _s.subject ?? '기타',
          sessionId: _s.id,
        ),
      );
    });
  }

  Future<void> _saveNote() async {
    setState(() => _savingNote = true);
    final photos = _s.allPhotos;
    final text = _edit.text;
    try {
      await saveSession(
        id: _s.id,
        startTime: _s.startTime,
        durationMs: _s.durationMs,
        subject: _s.subject,
        noteText: text,
        aiSummary: _s.aiSummary,
        photoUris: photos,
      );
      setState(() => _editing = false);
      await _reloadSelf();
    } catch (e) {
      if (mounted) showAlert(context, '오류', '노트를 저장하지 못했습니다.');
      if (mounted) setState(() => _savingNote = false);
      return;
    }
    if (!mounted) return;
    setState(() {
      _savingNote = false;
      _regenerating = true;
    });
    try {
      final summary = await fetchAiSummary(text, photos);
      await saveSession(
        id: _s.id,
        startTime: _s.startTime,
        durationMs: _s.durationMs,
        subject: _s.subject,
        noteText: text,
        aiSummary: summary,
        photoUris: photos,
      );
      await _reloadSelf();
    } catch (e) {
      if (mounted) showAlert(context, '알림', '노트는 저장됐지만 AI 요약 생성에 실패했습니다.');
    } finally {
      if (mounted) setState(() => _regenerating = false);
    }
  }

  Future<void> _confirmDelete() async {
    final ok = await showCardDialog<bool>(
      context,
      maxWidth: 320,
      background: context.themeCtl.colors.surface,
      builder: (ctx) {
        final colors = ctx.colors;
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              margin: const EdgeInsets.only(bottom: 16),
              decoration: const BoxDecoration(
                color: Color.fromRGBO(255, 107, 107, 0.12),
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: AppIcon('trash-outline', size: 24, color: colors.danger),
            ),
            Text(
              '세션 삭제',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: colors.text,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '이 학습 기록을 삭제하시겠어요?',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: colors.textMuted,
                height: 20 / 14,
              ),
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: DialogButton(
                    label: '취소',
                    onTap: () => Navigator.of(ctx).pop(false),
                    background: colors.surfaceAlt,
                    foreground: colors.textMuted,
                    weight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DialogButton(
                    label: '삭제',
                    onTap: () => Navigator.of(ctx).pop(true),
                    background: colors.danger,
                    foreground: Colors.white,
                    weight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
    if (ok == true && mounted) {
      await deleteSession(_s.id);
      await deleteTimelapse(_s.id);
      await widget.onChanged();
      if (mounted) Navigator.of(context).pop();
    }
  }

  void _openAttempt(QuizAttempt a) {
    showAppSheet(
      context,
      maxHeightFactor: 0.88,
      barrier: const Color.fromRGBO(0, 0, 0, 0.45),
      padding: const EdgeInsets.fromLTRB(22, 14, 22, 36),
      handleWidth: 38,
      handleGap: 18,
      builder: (ctx) => _AttemptReview(attempt: a),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    final colors = context.colors;
    final width = MediaQuery.sizeOf(context).width;
    final photos = _s.allPhotos;
    final tile = ((width - 22 * 2 - rs(8) * 2) / 3).floorToDouble() - 1;
    final bestPct = _attempts.isEmpty
        ? 0
        : _attempts.map((a) => a.percentage).reduce((a, b) => a > b ? a : b);

    Widget contentCard(Widget child) => Container(
      width: double.infinity,
      padding: EdgeInsets.all(rs(16)),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(kSharp),
      ),
      child: child,
    );

    final title = (_s.subject?.isNotEmpty ?? false) ? _s.subject! : '공부 세션';
    final on = colors.onPrimary;
    final hasNote = _s.noteText?.trim().isNotEmpty ?? false;
    final hasSummary = _s.aiSummary?.trim().isNotEmpty ?? false;

    Widget sectionTitle(String icon, String text, {Widget? trailing}) =>
        Padding(
          padding: EdgeInsets.only(bottom: rs(10)),
          child: Row(
            children: [
              AppIcon(icon, size: rs(17), color: colors.primary),
              SizedBox(width: rs(6)),
              Text(
                text,
                style: TextStyle(
                  fontSize: rs(15),
                  fontWeight: FontWeight.w800,
                  color: colors.text,
                ),
              ),
              const Spacer(),
              if (trailing != null) trailing,
            ],
          ),
        );

    Widget headerChip(String icon, String text) => Container(
      padding: EdgeInsets.symmetric(horizontal: rs(10), vertical: rs(6)),
      decoration: BoxDecoration(
        color: on.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(rs(999)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppIcon(icon, size: rs(13), color: on),
          SizedBox(width: rs(5)),
          Text(
            text,
            style: TextStyle(
              fontSize: rs(12),
              fontWeight: FontWeight.w700,
              color: on,
            ),
          ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        // Navy header: subject, when, and how long.
        Container(
          padding: EdgeInsets.fromLTRB(rs(18), rs(18), rs(14), rs(18)),
          decoration: BoxDecoration(
            color: colors.primary,
            borderRadius: BorderRadius.circular(kSharp),
            boxShadow: primaryShadow(
              colors.primary,
              opacity: 0.2,
              blur: 16,
              dy: 6,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: rs(44),
                    height: rs(44),
                    decoration: BoxDecoration(
                      color: on.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(kSharp),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      title.characters.first,
                      style: TextStyle(
                        fontSize: rs(18),
                        fontWeight: FontWeight.w800,
                        color: on,
                      ),
                    ),
                  ),
                  SizedBox(width: rs(12)),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: rs(19),
                            fontWeight: FontWeight.w800,
                            color: on,
                            height: 1.25,
                          ),
                        ),
                        SizedBox(height: rs(3)),
                        Text(
                          '${formatKDate(_s.start)} · ${formatClock(_s.start)}',
                          style: TextStyle(
                            fontSize: rs(12),
                            color: on.withValues(alpha: 0.7),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Tap(
                    onTap: () => Navigator.of(context).pop(),
                    child: Container(
                      width: rs(32),
                      height: rs(32),
                      decoration: BoxDecoration(
                        color: on.withValues(alpha: 0.15),
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: AppIcon('close', size: rs(17), color: on),
                    ),
                  ),
                ],
              ),
              SizedBox(height: rs(16)),
              Text(
                '집중 시간',
                style: TextStyle(
                  fontSize: rs(12),
                  color: on.withValues(alpha: 0.7),
                  fontWeight: FontWeight.w600,
                ),
              ),
              SizedBox(height: rs(2)),
              Text(
                formatMs(_s.durationMs),
                style: TextStyle(
                  fontSize: rs(30),
                  fontWeight: FontWeight.w800,
                  color: on,
                  letterSpacing: -0.5,
                ),
              ),
              if (photos.isNotEmpty || _attempts.isNotEmpty) ...[
                SizedBox(height: rs(12)),
                Wrap(
                  spacing: rs(6),
                  runSpacing: rs(6),
                  children: [
                    if (photos.isNotEmpty)
                      headerChip('image-outline', '사진 ${photos.length}장'),
                    if (_attempts.isNotEmpty)
                      headerChip('trophy', '퀴즈 최고 $bestPct%'),
                  ],
                ),
              ],
            ],
          ),
        ),
        SizedBox(height: rs(20)),
        Flexible(
          child: SingleChildScrollView(
            padding: EdgeInsets.only(bottom: rs(20) + rs(36)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TimelapseHistorySection(
                  sessionId: _s.id,
                  wrap: (body) => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      sectionTitle('timelapse', '집중 타임랩스'),
                      body,
                      SizedBox(height: rs(22)),
                    ],
                  ),
                ),
                if (photos.isNotEmpty) ...[
                  sectionTitle('image-outline', '첨부 사진'),
                  Wrap(
                    spacing: rs(8),
                    runSpacing: rs(8),
                    children: [
                      for (final uri in photos)
                        GestureDetector(
                          onTap: () => showPhotoPreview(context, uri),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(kSharp),
                            child: Container(
                              width: tile,
                              height: tile,
                              color: colors.surfaceAlt,
                              child: PhotoImage(uri),
                            ),
                          ),
                        ),
                    ],
                  ),
                  SizedBox(height: rs(22)),
                ],

                // Note
                sectionTitle(
                  'create-outline',
                  '내 노트',
                  trailing: _editing
                      ? null
                      : Tap(
                          onTap: () => setState(() {
                            _edit.text = _s.noteText ?? '';
                            _editing = true;
                          }),
                          child: Container(
                            padding: EdgeInsets.symmetric(
                              horizontal: rs(10),
                              vertical: rs(5),
                            ),
                            decoration: BoxDecoration(
                              color: colors.primarySoft,
                              borderRadius: BorderRadius.circular(rs(999)),
                            ),
                            child: Text(
                              hasNote ? '수정' : '작성',
                              style: TextStyle(
                                fontSize: rs(12),
                                fontWeight: FontWeight.w700,
                                color: colors.primary,
                              ),
                            ),
                          ),
                        ),
                ),
                if (_editing)
                  contentCard(
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ConstrainedBox(
                          constraints: BoxConstraints(minHeight: rs(100)),
                          child: TextField(
                            controller: _edit,
                            maxLines: null,
                            autofocus: true,
                            style: TextStyle(
                              fontSize: rs(15),
                              height: 1.6,
                              color: colors.text,
                            ),
                            decoration: InputDecoration(
                              isCollapsed: true,
                              border: InputBorder.none,
                              hintText: '오늘 공부한 내용을 적어보세요',
                              hintStyle: TextStyle(color: colors.textFaint),
                            ),
                          ),
                        ),
                        SizedBox(height: rs(12)),
                        Row(
                          children: [
                            Expanded(
                              child: Tap(
                                onTap: () => setState(() => _editing = false),
                                child: Container(
                                  padding: EdgeInsets.symmetric(
                                    vertical: rs(11),
                                  ),
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: colors.bg,
                                    borderRadius: BorderRadius.circular(kSharp),
                                  ),
                                  child: Text(
                                    '취소',
                                    style: TextStyle(
                                      color: colors.textMuted,
                                      fontWeight: FontWeight.w700,
                                      fontSize: rs(13),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            SizedBox(width: rs(8)),
                            Expanded(
                              child: Opacity(
                                opacity: _savingNote ? 0.6 : 1,
                                child: Tap(
                                  onTap: _savingNote ? null : _saveNote,
                                  child: Container(
                                    padding: EdgeInsets.symmetric(
                                      vertical: rs(11),
                                    ),
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: colors.primary,
                                      borderRadius: BorderRadius.circular(
                                        rs(12),
                                      ),
                                    ),
                                    child: Text(
                                      _savingNote ? '저장 중...' : '저장',
                                      style: TextStyle(
                                        color: colors.onPrimary,
                                        fontWeight: FontWeight.w700,
                                        fontSize: rs(13),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  )
                else
                  Tap(
                    activeOpacity: 0.7,
                    onTap: () => setState(() {
                      _edit.text = _s.noteText ?? '';
                      _editing = true;
                    }),
                    child: Container(
                      width: double.infinity,
                      padding: EdgeInsets.fromLTRB(
                        rs(16),
                        rs(14),
                        rs(16),
                        rs(14),
                      ),
                      decoration: BoxDecoration(
                        color: colors.surface,
                        borderRadius: BorderRadius.circular(kSharp),
                      ),
                      child: Text(
                        hasNote
                            ? _s.noteText!.trim()
                            : '작성된 노트가 없어요. 눌러서 작성해보세요.',
                        style: TextStyle(
                          fontSize: rs(15),
                          height: 1.6,
                          color: hasNote ? colors.text : colors.textFaint,
                        ),
                      ),
                    ),
                  ),
                SizedBox(height: rs(24)),

                // AI summary, split into its sections.
                sectionTitle('sparkles', 'AI 요약'),
                if (_regenerating)
                  contentCard(
                    Row(
                      children: [
                        SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: colors.primary,
                          ),
                        ),
                        SizedBox(width: rs(8)),
                        Text(
                          'AI 요약을 다시 만드는 중...',
                          style: TextStyle(
                            fontSize: rs(13),
                            color: colors.textFaint,
                          ),
                        ),
                      ],
                    ),
                  )
                else if (!hasSummary)
                  contentCard(
                    Text(
                      'AI 요약이 아직 없어요.',
                      style: TextStyle(
                        fontSize: rs(14),
                        color: colors.textFaint,
                      ),
                    ),
                  )
                else
                  SelectionArea(child: _SummaryView(text: _s.aiSummary!)),

                if (_attempts.isNotEmpty) ...[
                  SizedBox(height: rs(24)),
                  sectionTitle(
                    'trophy',
                    '퀴즈 기록',
                    trailing: Text(
                      '${_attempts.length}회',
                      style: TextStyle(
                        fontSize: rs(12),
                        color: colors.textFaint,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  for (final a in _attempts)
                    _attemptRow(rs, colors, a, bestPct),
                ],
                SizedBox(height: rs(24)),
                Tap(
                  activeOpacity: 0.85,
                  onTap: _startQuiz,
                  child: Container(
                    padding: EdgeInsets.symmetric(vertical: rs(16)),
                    decoration: BoxDecoration(
                      color: colors.primary,
                      borderRadius: BorderRadius.circular(999),
                      boxShadow: primaryShadow(
                        colors.primary,
                        opacity: 0.2,
                        blur: 12,
                        dy: 4,
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        AppIcon('help-circle-outline', size: rs(18), color: on),
                        SizedBox(width: rs(8)),
                        Text(
                          '객관식 퀴즈 풀기',
                          style: TextStyle(
                            fontSize: rs(15),
                            color: on,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SizedBox(height: rs(6)),
                Tap(
                  activeOpacity: 0.6,
                  onTap: _confirmDelete,
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: rs(14)),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        AppIcon(
                          'trash-outline',
                          size: rs(16),
                          color: colors.danger,
                        ),
                        SizedBox(width: rs(6)),
                        Text(
                          '기록 삭제',
                          style: TextStyle(
                            fontSize: rs(14),
                            color: colors.danger,
                            fontWeight: FontWeight.w700,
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
      ],
    );
  }

  Widget _attemptRow(Rs rs, ThemePalette colors, QuizAttempt a, int bestPct) {
    final d = DateTime.fromMillisecondsSinceEpoch(a.takenAt);
    final dateStr = '${d.month}/${d.day} ${two(d.hour)}:${two(d.minute)}';
    final isBest = a.percentage == bestPct;
    return Tap(
      activeOpacity: 0.75,
      onTap: () => _openAttempt(a),
      child: Container(
        margin: EdgeInsets.only(bottom: rs(8)),
        padding: EdgeInsets.symmetric(vertical: rs(12), horizontal: rs(14)),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(kSharp),
        ),
        child: Row(
          children: [
            Container(
              width: rs(40),
              height: rs(40),
              decoration: BoxDecoration(
                color: a.percentage >= 80
                    ? colors.primary
                    : a.percentage >= 50
                    ? colors.primarySoft
                    : colors.surfaceAlt,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Text(
                '${a.percentage}%',
                style: TextStyle(
                  fontSize: rs(13),
                  fontWeight: FontWeight.w800,
                  color: a.percentage >= 80 ? colors.onPrimary : colors.primary,
                ),
              ),
            ),
            SizedBox(width: rs(12)),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        '${a.score}/${a.total}',
                        style: TextStyle(
                          fontSize: rs(13),
                          fontWeight: FontWeight.w700,
                          color: colors.text,
                        ),
                      ),
                      if (isBest && _attempts.length > 1) ...[
                        SizedBox(width: rs(6)),
                        Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: rs(6),
                            vertical: rs(2),
                          ),
                          decoration: BoxDecoration(
                            color: colors.primarySoft,
                            borderRadius: BorderRadius.circular(rs(6)),
                          ),
                          child: Text(
                            'BEST',
                            style: TextStyle(
                              fontSize: rs(9),
                              fontWeight: FontWeight.w800,
                              color: colors.primary,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  SizedBox(height: rs(2)),
                  Text(
                    dateStr,
                    style: TextStyle(fontSize: rs(11), color: colors.textFaint),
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

class _AttemptReview extends StatelessWidget {
  final QuizAttempt attempt;
  const _AttemptReview({required this.attempt});

  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    final colors = context.colors;
    final a = attempt;
    final d = DateTime.fromMillisecondsSinceEpoch(a.takenAt);
    final taken =
        '${d.year}. ${d.month}. ${d.day}. ${d.hour < 12 ? '오전' : '오후'} ${d.hour % 12 == 0 ? 12 : d.hour % 12}:${two(d.minute)}:${two(d.second)}';
    return Stack(
      children: [
        SingleChildScrollView(
          padding: EdgeInsets.only(bottom: rs(20)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ScoreHeader(
                score: a.score,
                total: a.total,
                percentage: a.percentage,
                subtitle: taken,
              ),
              SizedBox(height: rs(20)),
              if (a.questions.isNotEmpty) ...[
                Text(
                  '문제 해설',
                  style: TextStyle(
                    fontSize: rs(11),
                    color: colors.textFaint,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                SizedBox(height: rs(12)),
                for (var i = 0; i < a.questions.length; i++)
                  ReviewCard(
                    index: i,
                    question: a.questions[i].question,
                    options: a.questions[i].options,
                    answer: a.questions[i].answer,
                    userAnswer: a.questions[i].userAnswer,
                    explanation: a.questions[i].explanation,
                    blankMark: '-',
                  ),
              ] else
                Container(
                  padding: EdgeInsets.all(rs(20)),
                  decoration: BoxDecoration(
                    color: colors.surface,
                    borderRadius: BorderRadius.circular(kSharp),
                  ),
                  child: Column(
                    children: [
                      AppIcon(
                        'information-circle-outline',
                        size: rs(24),
                        color: colors.textFaint,
                      ),
                      SizedBox(height: rs(8)),
                      Text(
                        '이 퀴즈는 옛 버전에서 만들어져\n문제 내역이 저장되어 있지 않아요',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: rs(13),
                          color: colors.textFaint,
                          height: 20 / 13,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        Positioned(
          top: 0,
          right: 0,
          child: Tap(
            onTap: () => Navigator.of(context).pop(),
            child: Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: BorderRadius.circular(10),
              ),
              alignment: Alignment.center,
              child: AppIcon('close', size: rs(18), color: colors.textMuted),
            ),
          ),
        ),
      ],
    );
  }
}

// ─── AI summary renderer ────────────────────────────────────────────────────
// The summary comes back as plain text like:
//   📚 주요 주제
//   - item
//   💡 핵심 개념
//   - 용어: 설명
//   ❓ 복습 질문
//   1. question
// Split it into titled sections; anything unrecognised is shown as-is.

class _SummarySection {
  final String title;
  final List<String> lines = [];
  _SummarySection(this.title);
}

final _bulletRe = RegExp(r'^\s*[-•·*]\s+');
final _numberRe = RegExp(r'^\s*(\d+)[.)]\s+');

List<_SummarySection> _parseSummary(String text) {
  final sections = <_SummarySection>[];
  _SummarySection? cur;
  for (final raw in text.split('\n')) {
    final line = raw.trim();
    if (line.isEmpty) continue;
    final isItem = _bulletRe.hasMatch(line) || _numberRe.hasMatch(line);
    // A header is a short, non-item line (usually led by an emoji).
    final cleaned = line
        .replaceAll(RegExp(r'^[^\p{L}\p{N}]+', unicode: true), '')
        .replaceAll(RegExp(r'[:：]\s*$'), '')
        .trim();
    if (!isItem && cleaned.isNotEmpty && cleaned.length <= 20) {
      cur = _SummarySection(cleaned);
      sections.add(cur);
      continue;
    }
    cur ??= (sections..add(_SummarySection(''))).last;
    cur.lines.add(line);
  }
  return sections;
}

class _SummaryView extends StatelessWidget {
  final String text;
  const _SummaryView({required this.text});

  String _iconFor(String title) {
    if (title.contains('질문') || title.contains('퀴즈'))
      return 'help-circle-outline';
    if (title.contains('개념') || title.contains('핵심')) return 'bulb-outline';
    if (title.contains('주제') || title.contains('요약')) return 'book';
    return 'sparkles';
  }

  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    final colors = context.colors;
    final sections = _parseSummary(text);
    final body = TextStyle(fontSize: rs(14), height: 1.55, color: colors.text);

    Widget item(String line) {
      final num = _numberRe.firstMatch(line);
      final content = line
          .replaceFirst(_numberRe, '')
          .replaceFirst(_bulletRe, '');
      // "용어: 설명" → bold term.
      final colon = content.indexOf(':');
      final rich = colon > 0 && colon <= 20
          ? TextSpan(
              children: [
                TextSpan(
                  text: content.substring(0, colon),
                  style: body.copyWith(fontWeight: FontWeight.w800),
                ),
                TextSpan(text: content.substring(colon), style: body),
              ],
            )
          : TextSpan(text: content, style: body);
      final isItem = num != null || _bulletRe.hasMatch(line);
      return Padding(
        padding: EdgeInsets.only(bottom: rs(8)),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (num != null)
              Container(
                width: rs(20),
                height: rs(20),
                margin: EdgeInsets.only(top: rs(1), right: rs(10)),
                decoration: BoxDecoration(
                  color: colors.primary,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Text(
                  num.group(1)!,
                  style: TextStyle(
                    fontSize: rs(11),
                    fontWeight: FontWeight.w800,
                    color: colors.onPrimary,
                  ),
                ),
              )
            else if (isItem)
              Container(
                width: rs(6),
                height: rs(6),
                margin: EdgeInsets.only(top: rs(8), left: rs(4), right: rs(12)),
                decoration: BoxDecoration(
                  color: colors.primary,
                  shape: BoxShape.circle,
                ),
              ),
            Expanded(child: Text.rich(rich)),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final sec in sections)
          Container(
            margin: EdgeInsets.only(bottom: rs(10)),
            padding: EdgeInsets.fromLTRB(rs(16), rs(14), rs(16), rs(8)),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(kSharp),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (sec.title.isNotEmpty)
                  Padding(
                    padding: EdgeInsets.only(bottom: rs(10)),
                    child: Row(
                      children: [
                        Container(
                          width: rs(26),
                          height: rs(26),
                          decoration: BoxDecoration(
                            color: colors.primarySoft,
                            borderRadius: BorderRadius.circular(rs(8)),
                          ),
                          alignment: Alignment.center,
                          child: AppIcon(
                            _iconFor(sec.title),
                            size: rs(15),
                            color: colors.primary,
                          ),
                        ),
                        SizedBox(width: rs(8)),
                        Expanded(
                          child: Text(
                            sec.title,
                            style: TextStyle(
                              fontSize: rs(14),
                              fontWeight: FontWeight.w800,
                              color: colors.primary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                for (final l in sec.lines) item(l),
              ],
            ),
          ),
      ],
    );
  }
}
