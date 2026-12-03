// The 기록 (history) tab. From top to bottom it shows:
//   1. a header
//   2. a summary card (tap it to expand into detailed stats)
//   3. a button that opens Study Replay
//   4. a search box
//   5. your sessions, grouped by day
// Tapping a session opens a detail sheet with photos, the note (which you can
// edit, and the AI summary is then made again), quiz history, a button to
// start a 객관식 quiz, and delete.
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../router.dart';
import '../services/ai_summary.dart';
import '../services/storage.dart';
import '../services/timelapse.dart';
import '../theme/themes.dart';
import '../utils/format.dart';
import '../widgets/app_icon.dart';
import '../widgets/common.dart';
import '../widgets/motion.dart';
import '../widgets/timelapse_widgets.dart';
import 'history_stats_screen.dart';
import 'quiz_screen.dart';

/// All the sessions from one day, with a label like '오늘' or '2026년 11월 25일'.
class _DayGroup {
  final String label;
  final List<Session> sessions = [];
  _DayGroup(this.label);

  int get totalMs {
    var total = 0;
    for (final session in sessions) {
      total += session.durationMs;
    }
    return total;
  }
}

String _dayLabel(DateTime date) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final yesterday = DateTime(now.year, now.month, now.day - 1);
  final day = DateTime(date.year, date.month, date.day);
  if (day == today) return '오늘';
  if (day == yesterday) return '어제';
  return formatKDate(date);
}

/// Puts sessions into one group per day, keeping their order.
List<_DayGroup> _groupByDay(List<Session> sessions) {
  final groupsByLabel = <String, _DayGroup>{};
  for (final session in sessions) {
    final label = _dayLabel(session.start);
    final group = groupsByLabel.putIfAbsent(label, () => _DayGroup(label));
    group.sessions.add(session);
  }
  return groupsByLabel.values.toList();
}

/// True if the subject or the note contains [search] (already lowercase).
bool _matchesSearch(Session session, String search) {
  final subject = (session.subject ?? '').toLowerCase();
  final note = (session.noteText ?? '').toLowerCase();
  return subject.contains(search) || note.contains(search);
}

/// The subject, or '공부 세션' if there is none.
String _sessionTitle(Session session) {
  final subject = session.subject;
  if (subject != null && subject.isNotEmpty) return subject;
  return '공부 세션';
}

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});
  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> with RouteFocusReload {
  List<Session> _sessions = [];

  /// Ids of the sessions that have a timelapse video saved.
  Set<String> _sessionsWithTimelapse = {};

  final _searchController = TextEditingController();

  @override
  String get focusPath => '/history';

  @override
  void onRouteFocused() => _load();

  Future<void> _load() async {
    final sessions = await getSessions();
    final timelapses = await timelapseIds();
    if (mounted) {
      setState(() {
        _sessions = sessions;
        _sessionsWithTimelapse = timelapses;
      });
    }
  }

  @override
  void initState() {
    super.initState();
    // Redraw on every key press so the list filters as you type.
    _searchController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _openSession(Session session) async {
    await openSessionDetail(context, session, _load);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final colors = context.colors;

    final search = _searchController.text.trim().toLowerCase();
    final isSearching = search.isNotEmpty;
    var shownSessions = _sessions;
    if (isSearching) {
      shownSessions = _sessions
          .where((session) => _matchesSearch(session, search))
          .toList();
    }
    final groups = _groupByDay(shownSessions);

    return Scaffold(
      backgroundColor: colors.bg,
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(scaled(20), 0, scaled(20), scaled(48)),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          children: staggered([
            SizedBox(height: scaled(20)),
            const _HistoryHeader(),
            SizedBox(height: scaled(18)),

            // Summary card: tap to expand it into detailed stats.
            HistorySummaryCard(sessions: _sessions),
            SizedBox(height: scaled(12)),

            const _ReplayButton(),
            SizedBox(height: scaled(14)),

            _SearchBox(controller: _searchController),
            SizedBox(height: scaled(22)),

            if (groups.isEmpty)
              _EmptyHistory(isSearching: isSearching)
            else
              for (final group in groups) ...[
                _DayGroupHeader(group: group),
                for (final session in group.sessions)
                  _SessionCard(
                    session: session,
                    hasTimelapse: _sessionsWithTimelapse.contains(session.id),
                    onTap: () => _openSession(session),
                  ),
                SizedBox(height: scaled(14)),
              ],
          ]),
        ),
      ),
    );
  }
}

class _HistoryHeader extends StatelessWidget {
  const _HistoryHeader();

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final colors = context.colors;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: scaled(4)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '기록',
            style: TextStyle(
              fontSize: scaled(28).clamp(0, 34),
              fontWeight: FontWeight.w800,
              color: colors.text,
            ),
          ),
          SizedBox(height: scaled(2)),
          Text(
            '그동안 쌓아온 집중의 시간들',
            style: TextStyle(fontSize: scaled(13), color: colors.textFaint),
          ),
        ],
      ),
    );
  }
}

/// The light blue button that opens Study Replay.
class _ReplayButton extends StatelessWidget {
  const _ReplayButton();

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final colors = context.colors;
    return Tap(
      activeOpacity: 0.9,
      onTap: () => context.push('/replay'),
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: scaled(16),
          vertical: scaled(14),
        ),
        decoration: BoxDecoration(
          color: colors.primarySoft,
          borderRadius: BorderRadius.circular(kSharp),
        ),
        child: Row(
          children: [
            AppIcon('replay', size: scaled(20), color: colors.primary),
            SizedBox(width: scaled(10)),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '스터디 리플레이',
                    style: TextStyle(
                      fontSize: scaled(14),
                      fontWeight: FontWeight.w800,
                      color: colors.primary,
                    ),
                  ),
                  Text(
                    '오늘 하루와 이번 주를 한눈에 다시 보기',
                    style: TextStyle(
                      fontSize: scaled(12),
                      color: colors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            AppIcon('chevron-forward', size: scaled(20), color: colors.primary),
          ],
        ),
      ),
    );
  }
}

class _SearchBox extends StatelessWidget {
  final TextEditingController controller;
  const _SearchBox({required this.controller});

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final colors = context.colors;
    return Container(
      height: scaled(48),
      padding: EdgeInsets.symmetric(horizontal: scaled(16)),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(kSharp),
      ),
      child: Row(
        children: [
          AppIcon('search-outline', size: scaled(18), color: colors.textFaint),
          SizedBox(width: scaled(10)),
          Expanded(
            child: TextField(
              controller: controller,
              style: TextStyle(fontSize: scaled(14), color: colors.text),
              decoration: InputDecoration(
                isCollapsed: true,
                border: InputBorder.none,
                hintText: '과목 또는 노트 내용 검색',
                hintStyle: TextStyle(
                  color: colors.textFaint,
                  fontSize: scaled(14),
                ),
              ),
            ),
          ),
          // The (x) button only shows when there is something to clear.
          if (controller.text.isNotEmpty)
            Tap(
              onTap: controller.clear,
              child: AppIcon(
                'close-circle',
                size: scaled(18),
                color: colors.textFaint,
              ),
            ),
        ],
      ),
    );
  }
}

/// A short message, shown when there are no sessions (or no matches).
class _EmptyHistory extends StatelessWidget {
  final bool isSearching;
  const _EmptyHistory({required this.isSearching});

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    return Padding(
      padding: EdgeInsets.symmetric(vertical: scaled(36)),
      child: isSearching
          ? const EmptyMessage(
              key: ValueKey(true),
              title: '검색 결과가 없어요',
              subtitle: '다른 단어로 검색해보세요',
            )
          : const EmptyMessage(
              key: ValueKey(false),
              title: '아직 기록이 없어요',
              subtitle: '집중 세션을 끝내면 여기에 쌓여요',
            ),
    );
  }
}

/// "오늘   3개              1h 20m" above each day's sessions.
class _DayGroupHeader extends StatelessWidget {
  final _DayGroup group;
  const _DayGroupHeader({required this.group});

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final colors = context.colors;
    return Padding(
      padding: EdgeInsets.fromLTRB(scaled(4), 0, scaled(4), scaled(10)),
      child: Row(
        children: [
          Text(
            group.label,
            style: TextStyle(
              fontSize: scaled(14),
              fontWeight: FontWeight.w800,
              color: colors.text,
            ),
          ),
          SizedBox(width: scaled(8)),
          Text(
            '${group.sessions.length}개',
            style: TextStyle(
              fontSize: scaled(12),
              color: colors.textFaint,
              fontWeight: FontWeight.w600,
            ),
          ),
          const Spacer(),
          Text(
            formatMs(group.totalMs),
            style: TextStyle(
              fontSize: scaled(13),
              color: colors.primary,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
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
    final scaled = ScreenScale.of(context);
    final colors = context.colors;
    final note = session.noteText?.trim() ?? '';
    final title = _sessionTitle(session);
    final photoCount = session.allPhotos.length;
    final hasSummary = (session.aiSummary?.trim() ?? '').isNotEmpty;
    final hasAnyTag = photoCount > 0 || hasSummary || hasTimelapse;

    return Padding(
      padding: EdgeInsets.only(bottom: scaled(8)),
      child: Tap(
        activeOpacity: 0.75,
        onTap: onTap,
        child: Container(
          padding: EdgeInsets.all(scaled(16)),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(kSharp),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // A square with the first letter of the subject.
              Container(
                width: scaled(42),
                height: scaled(42),
                decoration: BoxDecoration(
                  color: colors.primarySoft,
                  borderRadius: BorderRadius.circular(kSharp),
                ),
                alignment: Alignment.center,
                child: Text(
                  title.characters.first,
                  style: TextStyle(
                    fontSize: scaled(17),
                    fontWeight: FontWeight.w800,
                    color: colors.primary,
                  ),
                ),
              ),
              SizedBox(width: scaled(12)),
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
                              fontSize: scaled(15),
                              fontWeight: FontWeight.w700,
                              color: colors.text,
                            ),
                          ),
                        ),
                        SizedBox(width: scaled(8)),
                        Text(
                          formatMs(session.durationMs),
                          style: TextStyle(
                            fontSize: scaled(15),
                            fontWeight: FontWeight.w800,
                            color: colors.primary,
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: scaled(3)),
                    Text(
                      formatClock(session.start),
                      style: TextStyle(
                        fontSize: scaled(12),
                        color: colors.textFaint,
                      ),
                    ),
                    if (note.isNotEmpty) ...[
                      SizedBox(height: scaled(8)),
                      Text(
                        note,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: scaled(13),
                          color: colors.textMuted,
                          height: 1.45,
                        ),
                      ),
                    ],
                    if (hasAnyTag) ...[
                      SizedBox(height: scaled(10)),
                      Row(
                        children: [
                          if (hasTimelapse)
                            const _SessionTag(icon: 'timelapse', label: '타임랩스'),
                          if (photoCount > 0)
                            _SessionTag(
                              icon: 'image-outline',
                              label: '사진 $photoCount',
                            ),
                          if (hasSummary)
                            const _SessionTag(icon: 'sparkles', label: 'AI 요약'),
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

/// A small grey label on a session card, like "사진 3" or "AI 요약".
class _SessionTag extends StatelessWidget {
  final String icon;
  final String label;
  const _SessionTag({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final colors = context.colors;
    return Container(
      margin: EdgeInsets.only(right: scaled(6)),
      padding: EdgeInsets.symmetric(horizontal: scaled(8), vertical: scaled(4)),
      decoration: BoxDecoration(
        color: colors.bg,
        borderRadius: BorderRadius.circular(scaled(8)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppIcon(icon, size: scaled(12), color: colors.textMuted),
          SizedBox(width: scaled(4)),
          Text(
            label,
            style: TextStyle(
              fontSize: scaled(11),
              color: colors.textMuted,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Detail sheet ─────────────────────────────────────────────────────────

/// Opens the session detail sheet (notes, photos, quiz, delete).
/// [onChanged] runs after an edit or delete inside the sheet.
Future<void> openSessionDetail(
  BuildContext context,
  Session session,
  Future<void> Function() onChanged,
) {
  return showAppSheet(
    context,
    maxHeightFactor: 0.82,
    barrier: const Color.fromRGBO(0, 0, 0, 0.45),
    padding: const EdgeInsets.fromLTRB(22, 14, 22, 0),
    handleWidth: 38,
    handleGap: 18,
    builder: (_) => _DetailSheet(session: session, onChanged: onChanged),
  );
}

class _DetailSheet extends StatefulWidget {
  final Session session;
  final Future<void> Function() onChanged;
  const _DetailSheet({required this.session, required this.onChanged});
  @override
  State<_DetailSheet> createState() => _DetailSheetState();
}

class _DetailSheetState extends State<_DetailSheet> {
  late Session _session = widget.session;

  /// Quizzes taken for this session.
  List<QuizAttempt> _attempts = [];

  bool _editingNote = false;
  late final _noteController = TextEditingController(
    text: _session.noteText ?? '',
  );
  bool _savingNote = false;
  bool _remakingSummary = false;

  @override
  void initState() {
    super.initState();
    _loadAttempts();
  }

  Future<void> _loadAttempts() async {
    final allAttempts = await getQuizAttempts();
    final mine = allAttempts
        .where((attempt) => attempt.sessionId == _session.id)
        .toList();
    if (mounted) setState(() => _attempts = mine);
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  /// Tells the list behind the sheet to reload, then reloads this session.
  Future<void> _reloadSelf() async {
    await widget.onChanged();
    final allSessions = await getSessions();
    for (final session in allSessions) {
      if (session.id == _session.id) {
        if (mounted) setState(() => _session = session);
        return;
      }
    }
  }

  void _startEditingNote() {
    setState(() {
      _noteController.text = _session.noteText ?? '';
      _editingNote = true;
    });
  }

  void _startQuiz() {
    final hasNote = (_session.noteText?.trim() ?? '').isNotEmpty;
    final hasSummary = (_session.aiSummary?.trim() ?? '').isNotEmpty;
    if (!hasNote && !hasSummary) {
      showAlert(context, '퀴즈를 만들 수 없어요', '노트나 AI 요약이 있어야 퀴즈를 만들 수 있습니다.');
      return;
    }
    final router = GoRouter.of(context);
    Navigator.of(context).pop();
    // Wait for the sheet to finish closing before opening the quiz.
    Future.delayed(const Duration(milliseconds: 250), () {
      router.push(
        '/quiz',
        extra: QuizArgs(
          noteText: _session.noteText ?? '',
          aiSummary: _session.aiSummary ?? '',
          subject: _session.subject ?? '기타',
          sessionId: _session.id,
        ),
      );
    });
  }

  /// Saves the edited note, then asks the AI for a new summary of it.
  Future<void> _saveNote() async {
    setState(() => _savingNote = true);
    final photos = _session.allPhotos;
    final newNote = _noteController.text;

    // Step 1: save the note.
    try {
      await saveSession(
        id: _session.id,
        startTime: _session.startTime,
        durationMs: _session.durationMs,
        subject: _session.subject,
        noteText: newNote,
        aiSummary: _session.aiSummary,
        photoUris: photos,
      );
      setState(() => _editingNote = false);
      await _reloadSelf();
    } catch (error) {
      if (mounted) showAlert(context, '오류', '노트를 저장하지 못했습니다.');
      if (mounted) setState(() => _savingNote = false);
      return;
    }
    if (!mounted) return;
    setState(() {
      _savingNote = false;
      _remakingSummary = true;
    });

    // Step 2: make a new AI summary and save it too.
    try {
      final newSummary = await fetchAiSummary(newNote, photos);
      await saveSession(
        id: _session.id,
        startTime: _session.startTime,
        durationMs: _session.durationMs,
        subject: _session.subject,
        noteText: newNote,
        aiSummary: newSummary,
        photoUris: photos,
      );
      await _reloadSelf();
    } catch (error) {
      if (mounted) showAlert(context, '알림', '노트는 저장됐지만 AI 요약 생성에 실패했습니다.');
    } finally {
      if (mounted) setState(() => _remakingSummary = false);
    }
  }

  Future<void> _confirmDelete() async {
    final confirmed = await showCardDialog<bool>(
      context,
      maxWidth: 320,
      background: context.themeCtl.colors.surface,
      builder: (dialogContext) => const _DeleteDialog(),
    );
    if (confirmed == true && mounted) {
      await deleteSession(_session.id);
      await deleteTimelapse(_session.id);
      await widget.onChanged();
      if (mounted) Navigator.of(context).pop();
    }
  }

  void _openAttempt(QuizAttempt attempt) {
    showAppSheet(
      context,
      maxHeightFactor: 0.88,
      barrier: const Color.fromRGBO(0, 0, 0, 0.45),
      padding: const EdgeInsets.fromLTRB(22, 14, 22, 36),
      handleWidth: 38,
      handleGap: 18,
      builder: (_) => _AttemptReview(attempt: attempt),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final colors = context.colors;
    final photos = _session.allPhotos;
    final hasNote = _session.noteText?.trim().isNotEmpty ?? false;
    final hasSummary = _session.aiSummary?.trim().isNotEmpty ?? false;

    var bestPercent = 0;
    for (final attempt in _attempts) {
      if (attempt.percentage > bestPercent) bestPercent = attempt.percentage;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _DetailHeader(
          session: _session,
          photoCount: photos.length,
          bestQuizPercent: _attempts.isEmpty ? null : bestPercent,
          onClose: () => Navigator.of(context).pop(),
        ),
        SizedBox(height: scaled(20)),
        Flexible(
          child: SingleChildScrollView(
            padding: EdgeInsets.only(bottom: scaled(20) + scaled(36)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Timelapse (only shows if this session has one).
                TimelapseHistorySection(
                  sessionId: _session.id,
                  wrap: (body) => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const _SheetSectionTitle(
                        icon: 'timelapse',
                        text: '집중 타임랩스',
                      ),
                      body,
                      SizedBox(height: scaled(22)),
                    ],
                  ),
                ),

                // Photos
                if (photos.isNotEmpty) ...[
                  const _SheetSectionTitle(
                    icon: 'image-outline',
                    text: '첨부 사진',
                  ),
                  _PhotoGrid(photos: photos),
                  SizedBox(height: scaled(22)),
                ],

                // Note
                _SheetSectionTitle(
                  icon: 'create-outline',
                  text: '내 노트',
                  trailing: _editingNote
                      ? null
                      : _SmallPillButton(
                          label: hasNote ? '수정' : '작성',
                          onTap: _startEditingNote,
                        ),
                ),
                if (_editingNote)
                  _NoteEditor(
                    controller: _noteController,
                    saving: _savingNote,
                    onCancel: () => setState(() => _editingNote = false),
                    onSave: _saveNote,
                  )
                else
                  _NotePreview(
                    note: hasNote ? _session.noteText!.trim() : null,
                    onTap: _startEditingNote,
                  ),
                SizedBox(height: scaled(24)),

                // AI summary, split into its sections.
                const _SheetSectionTitle(icon: 'sparkles', text: 'AI 요약'),
                if (_remakingSummary)
                  const _RemakingSummaryCard()
                else if (!hasSummary)
                  _ContentCard(
                    child: Text(
                      'AI 요약이 아직 없어요.',
                      style: TextStyle(
                        fontSize: scaled(14),
                        color: colors.textFaint,
                      ),
                    ),
                  )
                else
                  SelectionArea(child: _SummaryView(text: _session.aiSummary!)),

                // Quiz history
                if (_attempts.isNotEmpty) ...[
                  SizedBox(height: scaled(24)),
                  _SheetSectionTitle(
                    icon: 'trophy',
                    text: '퀴즈 기록',
                    trailing: Text(
                      '${_attempts.length}회',
                      style: TextStyle(
                        fontSize: scaled(12),
                        color: colors.textFaint,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  for (final attempt in _attempts)
                    _AttemptRow(
                      attempt: attempt,
                      // "BEST" only makes sense when there's more than one.
                      isBest:
                          attempt.percentage == bestPercent &&
                          _attempts.length > 1,
                      onTap: () => _openAttempt(attempt),
                    ),
                ],
                SizedBox(height: scaled(24)),
                _StartQuizButton(onTap: _startQuiz),
                SizedBox(height: scaled(6)),
                _DeleteSessionButton(onTap: _confirmDelete),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// The blue box at the top of the sheet: subject, when, and how long.
class _DetailHeader extends StatelessWidget {
  final Session session;
  final int photoCount;

  /// The best quiz score, or null if no quiz was taken.
  final int? bestQuizPercent;
  final VoidCallback onClose;
  const _DetailHeader({
    required this.session,
    required this.photoCount,
    required this.bestQuizPercent,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final colors = context.colors;
    final onPrimary = colors.onPrimary;
    final title = _sessionTitle(session);
    final bestPercent = bestQuizPercent;

    return Container(
      padding: EdgeInsets.fromLTRB(
        scaled(18),
        scaled(18),
        scaled(14),
        scaled(18),
      ),
      decoration: BoxDecoration(
        color: colors.primary,
        borderRadius: BorderRadius.circular(kSharp),
        boxShadow: primaryShadow(colors.primary, opacity: 0.2, blur: 16, dy: 6),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: scaled(44),
                height: scaled(44),
                decoration: BoxDecoration(
                  color: onPrimary.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(kSharp),
                ),
                alignment: Alignment.center,
                child: Text(
                  title.characters.first,
                  style: TextStyle(
                    fontSize: scaled(18),
                    fontWeight: FontWeight.w800,
                    color: onPrimary,
                  ),
                ),
              ),
              SizedBox(width: scaled(12)),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: scaled(19),
                        fontWeight: FontWeight.w800,
                        color: onPrimary,
                        height: 1.25,
                      ),
                    ),
                    SizedBox(height: scaled(3)),
                    Text(
                      '${formatKDate(session.start)} · ${formatClock(session.start)}',
                      style: TextStyle(
                        fontSize: scaled(12),
                        color: onPrimary.withValues(alpha: 0.7),
                      ),
                    ),
                  ],
                ),
              ),
              Tap(
                onTap: onClose,
                child: Container(
                  width: scaled(32),
                  height: scaled(32),
                  decoration: BoxDecoration(
                    color: onPrimary.withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: AppIcon('close', size: scaled(17), color: onPrimary),
                ),
              ),
            ],
          ),
          SizedBox(height: scaled(16)),
          Text(
            '집중 시간',
            style: TextStyle(
              fontSize: scaled(12),
              color: onPrimary.withValues(alpha: 0.7),
              fontWeight: FontWeight.w600,
            ),
          ),
          SizedBox(height: scaled(2)),
          Text(
            formatMs(session.durationMs),
            style: TextStyle(
              fontSize: scaled(30),
              fontWeight: FontWeight.w800,
              color: onPrimary,
              letterSpacing: -0.5,
            ),
          ),
          if (photoCount > 0 || bestPercent != null) ...[
            SizedBox(height: scaled(12)),
            Wrap(
              spacing: scaled(6),
              runSpacing: scaled(6),
              children: [
                if (photoCount > 0)
                  _HeaderChip(icon: 'image-outline', text: '사진 $photoCount장'),
                if (bestPercent != null)
                  _HeaderChip(icon: 'trophy', text: '퀴즈 최고 $bestPercent%'),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// A see-through pill on the blue header, like "사진 3장".
class _HeaderChip extends StatelessWidget {
  final String icon;
  final String text;
  const _HeaderChip({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final onPrimary = context.colors.onPrimary;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: scaled(10),
        vertical: scaled(6),
      ),
      decoration: BoxDecoration(
        color: onPrimary.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(scaled(999)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppIcon(icon, size: scaled(13), color: onPrimary),
          SizedBox(width: scaled(5)),
          Text(
            text,
            style: TextStyle(
              fontSize: scaled(12),
              fontWeight: FontWeight.w700,
              color: onPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

/// A section title in the sheet, with an optional widget on the right.
class _SheetSectionTitle extends StatelessWidget {
  final String icon;
  final String text;
  final Widget? trailing;
  const _SheetSectionTitle({
    required this.icon,
    required this.text,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final colors = context.colors;
    return Padding(
      padding: EdgeInsets.only(bottom: scaled(10)),
      child: Row(
        children: [
          AppIcon(icon, size: scaled(17), color: colors.primary),
          SizedBox(width: scaled(6)),
          Text(
            text,
            style: TextStyle(
              fontSize: scaled(15),
              fontWeight: FontWeight.w800,
              color: colors.text,
            ),
          ),
          const Spacer(),
          // "?" means: only add it when it isn't null.
          ?trailing,
        ],
      ),
    );
  }
}

/// A plain white card used for note and summary content.
class _ContentCard extends StatelessWidget {
  final Widget child;
  const _ContentCard({required this.child});

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(scaled(16)),
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(kSharp),
      ),
      child: child,
    );
  }
}

/// A small light blue pill button, like "수정".
class _SmallPillButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const _SmallPillButton({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final colors = context.colors;
    return Tap(
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: scaled(10),
          vertical: scaled(5),
        ),
        decoration: BoxDecoration(
          color: colors.primarySoft,
          borderRadius: BorderRadius.circular(scaled(999)),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: scaled(12),
            fontWeight: FontWeight.w700,
            color: colors.primary,
          ),
        ),
      ),
    );
  }
}

/// Three photos per row; tap one to see it full size.
class _PhotoGrid extends StatelessWidget {
  final List<String> photos;
  const _PhotoGrid({required this.photos});

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final colors = context.colors;
    // Fit 3 tiles in the sheet's width (22 padding each side, 2 gaps of 8).
    final screenWidth = MediaQuery.sizeOf(context).width;
    final spaceForTiles = screenWidth - 22 * 2 - scaled(8) * 2;
    final tileSize = (spaceForTiles / 3).floorToDouble() - 1;

    return Wrap(
      spacing: scaled(8),
      runSpacing: scaled(8),
      children: [
        for (final uri in photos)
          GestureDetector(
            onTap: () => showPhotoPreview(context, uri),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(kSharp),
              child: Container(
                width: tileSize,
                height: tileSize,
                color: colors.surfaceAlt,
                child: PhotoImage(uri),
              ),
            ),
          ),
      ],
    );
  }
}

/// The note text, or a hint to write one. Tap it to start editing.
class _NotePreview extends StatelessWidget {
  /// The note, or null if there isn't one yet.
  final String? note;
  final VoidCallback onTap;
  const _NotePreview({required this.note, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final colors = context.colors;
    final hasNote = note != null;
    return Tap(
      activeOpacity: 0.7,
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: EdgeInsets.fromLTRB(
          scaled(16),
          scaled(14),
          scaled(16),
          scaled(14),
        ),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(kSharp),
        ),
        child: Text(
          note ?? '작성된 노트가 없어요. 눌러서 작성해보세요.',
          style: TextStyle(
            fontSize: scaled(15),
            height: 1.6,
            color: hasNote ? colors.text : colors.textFaint,
          ),
        ),
      ),
    );
  }
}

/// The text box for editing a note, with 취소 and 저장 buttons.
class _NoteEditor extends StatelessWidget {
  final TextEditingController controller;
  final bool saving;
  final VoidCallback onCancel;
  final VoidCallback onSave;
  const _NoteEditor({
    required this.controller,
    required this.saving,
    required this.onCancel,
    required this.onSave,
  });

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final colors = context.colors;
    return _ContentCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(minHeight: scaled(100)),
            child: TextField(
              controller: controller,
              maxLines: null,
              autofocus: true,
              style: TextStyle(
                fontSize: scaled(15),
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
          SizedBox(height: scaled(12)),
          Row(
            children: [
              Expanded(
                child: Tap(
                  onTap: onCancel,
                  child: Container(
                    padding: EdgeInsets.symmetric(vertical: scaled(11)),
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
                        fontSize: scaled(13),
                      ),
                    ),
                  ),
                ),
              ),
              SizedBox(width: scaled(8)),
              Expanded(
                child: Opacity(
                  opacity: saving ? 0.6 : 1,
                  child: Tap(
                    onTap: saving ? null : onSave,
                    child: Container(
                      padding: EdgeInsets.symmetric(vertical: scaled(11)),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: colors.primary,
                        borderRadius: BorderRadius.circular(scaled(12)),
                      ),
                      child: Text(
                        saving ? '저장 중...' : '저장',
                        style: TextStyle(
                          color: colors.onPrimary,
                          fontWeight: FontWeight.w700,
                          fontSize: scaled(13),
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
    );
  }
}

/// Shown while the AI summary is being made again.
class _RemakingSummaryCard extends StatelessWidget {
  const _RemakingSummaryCard();

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final colors = context.colors;
    return _ContentCard(
      child: Row(
        children: [
          SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: colors.primary,
            ),
          ),
          SizedBox(width: scaled(8)),
          Text(
            'AI 요약을 다시 만드는 중...',
            style: TextStyle(fontSize: scaled(13), color: colors.textFaint),
          ),
        ],
      ),
    );
  }
}

class _StartQuizButton extends StatelessWidget {
  final VoidCallback onTap;
  const _StartQuizButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final colors = context.colors;
    return Tap(
      activeOpacity: 0.85,
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.symmetric(vertical: scaled(16)),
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
            AppIcon(
              'help-circle-outline',
              size: scaled(18),
              color: colors.onPrimary,
            ),
            SizedBox(width: scaled(8)),
            Text(
              '객관식 퀴즈 풀기',
              style: TextStyle(
                fontSize: scaled(15),
                color: colors.onPrimary,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DeleteSessionButton extends StatelessWidget {
  final VoidCallback onTap;
  const _DeleteSessionButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final colors = context.colors;
    return Tap(
      activeOpacity: 0.6,
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: scaled(14)),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AppIcon('trash-outline', size: scaled(16), color: colors.danger),
            SizedBox(width: scaled(6)),
            Text(
              '기록 삭제',
              style: TextStyle(
                fontSize: scaled(14),
                color: colors.danger,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Are you sure?" dialog. Closes with true for 삭제, false for 취소.
class _DeleteDialog extends StatelessWidget {
  const _DeleteDialog();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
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
                onTap: () => Navigator.of(context).pop(false),
                background: colors.surfaceAlt,
                foreground: colors.textMuted,
                weight: FontWeight.w600,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: DialogButton(
                label: '삭제',
                onTap: () => Navigator.of(context).pop(true),
                background: colors.danger,
                foreground: Colors.white,
                weight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// One past quiz: a score circle, "7/10", an optional BEST badge, and the date.
class _AttemptRow extends StatelessWidget {
  final QuizAttempt attempt;
  final bool isBest;
  final VoidCallback onTap;
  const _AttemptRow({
    required this.attempt,
    required this.isBest,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final colors = context.colors;
    final takenAt = DateTime.fromMillisecondsSinceEpoch(attempt.takenAt);
    final dateText =
        '${takenAt.month}/${takenAt.day} '
        '${two(takenAt.hour)}:${two(takenAt.minute)}';
    final percent = attempt.percentage;

    // The circle is dark blue for 80%+, light blue for 50%+, grey below.
    Color circleColor;
    if (percent >= 80) {
      circleColor = colors.primary;
    } else if (percent >= 50) {
      circleColor = colors.primarySoft;
    } else {
      circleColor = colors.surfaceAlt;
    }

    return Tap(
      activeOpacity: 0.75,
      onTap: onTap,
      child: Container(
        margin: EdgeInsets.only(bottom: scaled(8)),
        padding: EdgeInsets.symmetric(
          vertical: scaled(12),
          horizontal: scaled(14),
        ),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(kSharp),
        ),
        child: Row(
          children: [
            Container(
              width: scaled(40),
              height: scaled(40),
              decoration: BoxDecoration(
                color: circleColor,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Text(
                '$percent%',
                style: TextStyle(
                  fontSize: scaled(13),
                  fontWeight: FontWeight.w800,
                  color: percent >= 80 ? colors.onPrimary : colors.primary,
                ),
              ),
            ),
            SizedBox(width: scaled(12)),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        '${attempt.score}/${attempt.total}',
                        style: TextStyle(
                          fontSize: scaled(13),
                          fontWeight: FontWeight.w700,
                          color: colors.text,
                        ),
                      ),
                      if (isBest) ...[
                        SizedBox(width: scaled(6)),
                        Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: scaled(6),
                            vertical: scaled(2),
                          ),
                          decoration: BoxDecoration(
                            color: colors.primarySoft,
                            borderRadius: BorderRadius.circular(scaled(6)),
                          ),
                          child: Text(
                            'BEST',
                            style: TextStyle(
                              fontSize: scaled(9),
                              fontWeight: FontWeight.w800,
                              color: colors.primary,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  SizedBox(height: scaled(2)),
                  Text(
                    dateText,
                    style: TextStyle(
                      fontSize: scaled(11),
                      color: colors.textFaint,
                    ),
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

/// "2026. 11. 25. 오후 3:07:09"
String _koreanDateTime(DateTime time) {
  final amPm = time.hour < 12 ? '오전' : '오후';
  var hour12 = time.hour % 12;
  if (hour12 == 0) hour12 = 12;
  return '${time.year}. ${time.month}. ${time.day}. '
      '$amPm $hour12:${two(time.minute)}:${two(time.second)}';
}

/// A past quiz, opened from the session sheet: the score and every question.
class _AttemptReview extends StatelessWidget {
  final QuizAttempt attempt;
  const _AttemptReview({required this.attempt});

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final colors = context.colors;
    final takenAt = DateTime.fromMillisecondsSinceEpoch(attempt.takenAt);
    final questions = attempt.questions;

    return Stack(
      children: [
        SingleChildScrollView(
          padding: EdgeInsets.only(bottom: scaled(20)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ScoreHeader(
                score: attempt.score,
                total: attempt.total,
                percentage: attempt.percentage,
                subtitle: _koreanDateTime(takenAt),
              ),
              SizedBox(height: scaled(20)),
              if (questions.isNotEmpty) ...[
                Text(
                  '문제 해설',
                  style: TextStyle(
                    fontSize: scaled(11),
                    color: colors.textFaint,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                SizedBox(height: scaled(12)),
                for (var index = 0; index < questions.length; index++)
                  ReviewCard(
                    index: index,
                    question: questions[index].question,
                    options: questions[index].options,
                    answer: questions[index].answer,
                    userAnswer: questions[index].userAnswer,
                    explanation: questions[index].explanation,
                    blankMark: '-',
                  ),
              ] else
                const _OldQuizNotice(),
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
              child: AppIcon(
                'close',
                size: scaled(18),
                color: colors.textMuted,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Quizzes from old app versions didn't save their questions.
class _OldQuizNotice extends StatelessWidget {
  const _OldQuizNotice();

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final colors = context.colors;
    return Container(
      padding: EdgeInsets.all(scaled(20)),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(kSharp),
      ),
      child: Column(
        children: [
          AppIcon(
            'information-circle-outline',
            size: scaled(24),
            color: colors.textFaint,
          ),
          SizedBox(height: scaled(8)),
          Text(
            '이 퀴즈는 옛 버전에서 만들어져\n문제 내역이 저장되어 있지 않아요',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: scaled(13),
              color: colors.textFaint,
              height: 20 / 13,
            ),
          ),
        ],
      ),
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

/// Matches a bullet at the start of a line: "- ", "• ", "· " or "* ".
final _bulletPattern = RegExp(r'^\s*[-•·*]\s+');

/// Matches a number at the start of a line: "1. " or "1) ".
final _numberPattern = RegExp(r'^\s*(\d+)[.)]\s+');

/// Matches emoji and symbols at the start of a line, like "📚 ".
final _leadingSymbolsPattern = RegExp(r'^[^\p{L}\p{N}]+', unicode: true);

/// Matches a colon at the end of a line.
final _trailingColonPattern = RegExp(r'[:：]\s*$');

List<_SummarySection> _parseSummary(String text) {
  final sections = <_SummarySection>[];
  _SummarySection? currentSection;

  for (final rawLine in text.split('\n')) {
    final line = rawLine.trim();
    if (line.isEmpty) continue;

    // A section title is a short line that isn't a list item
    // (it usually starts with an emoji, which we remove).
    final isListItem =
        _bulletPattern.hasMatch(line) || _numberPattern.hasMatch(line);
    final titleText = line
        .replaceAll(_leadingSymbolsPattern, '')
        .replaceAll(_trailingColonPattern, '')
        .trim();
    final looksLikeTitle =
        !isListItem && titleText.isNotEmpty && titleText.length <= 20;
    if (looksLikeTitle) {
      currentSection = _SummarySection(titleText);
      sections.add(currentSection);
      continue;
    }

    // Lines before the first title go into a section with no title.
    if (currentSection == null) {
      currentSection = _SummarySection('');
      sections.add(currentSection);
    }
    currentSection.lines.add(line);
  }
  return sections;
}

class _SummaryView extends StatelessWidget {
  final String text;
  const _SummaryView({required this.text});

  String _iconFor(String title) {
    if (title.contains('질문') || title.contains('퀴즈')) {
      return 'help-circle-outline';
    }
    if (title.contains('개념') || title.contains('핵심')) return 'bulb-outline';
    if (title.contains('주제') || title.contains('요약')) return 'book';
    return 'sparkles';
  }

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final colors = context.colors;
    final sections = _parseSummary(text);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final section in sections)
          Container(
            margin: EdgeInsets.only(bottom: scaled(10)),
            padding: EdgeInsets.fromLTRB(
              scaled(16),
              scaled(14),
              scaled(16),
              scaled(8),
            ),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(kSharp),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (section.title.isNotEmpty)
                  Padding(
                    padding: EdgeInsets.only(bottom: scaled(10)),
                    child: Row(
                      children: [
                        Container(
                          width: scaled(26),
                          height: scaled(26),
                          decoration: BoxDecoration(
                            color: colors.primarySoft,
                            borderRadius: BorderRadius.circular(scaled(8)),
                          ),
                          alignment: Alignment.center,
                          child: AppIcon(
                            _iconFor(section.title),
                            size: scaled(15),
                            color: colors.primary,
                          ),
                        ),
                        SizedBox(width: scaled(8)),
                        Expanded(
                          child: Text(
                            section.title,
                            style: TextStyle(
                              fontSize: scaled(14),
                              fontWeight: FontWeight.w800,
                              color: colors.primary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                for (final line in section.lines) _SummaryLine(line: line),
              ],
            ),
          ),
      ],
    );
  }
}

/// One line of a summary section. Numbered lines get a blue number circle,
/// bullet lines get a blue dot, and "용어: 설명" makes the term bold.
class _SummaryLine extends StatelessWidget {
  final String line;
  const _SummaryLine({required this.line});

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final colors = context.colors;
    final bodyStyle = TextStyle(
      fontSize: scaled(14),
      height: 1.55,
      color: colors.text,
    );

    final numberMatch = _numberPattern.firstMatch(line);
    final isBullet = _bulletPattern.hasMatch(line);
    final content = line
        .replaceFirst(_numberPattern, '')
        .replaceFirst(_bulletPattern, '');

    // "용어: 설명" -> make "용어" bold (only if the colon comes early).
    TextSpan text;
    final colonIndex = content.indexOf(':');
    if (colonIndex > 0 && colonIndex <= 20) {
      text = TextSpan(
        children: [
          TextSpan(
            text: content.substring(0, colonIndex),
            style: bodyStyle.copyWith(fontWeight: FontWeight.w800),
          ),
          TextSpan(text: content.substring(colonIndex), style: bodyStyle),
        ],
      );
    } else {
      text = TextSpan(text: content, style: bodyStyle);
    }

    return Padding(
      padding: EdgeInsets.only(bottom: scaled(8)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (numberMatch != null)
            Container(
              width: scaled(20),
              height: scaled(20),
              margin: EdgeInsets.only(top: scaled(1), right: scaled(10)),
              decoration: BoxDecoration(
                color: colors.primary,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Text(
                numberMatch.group(1)!,
                style: TextStyle(
                  fontSize: scaled(11),
                  fontWeight: FontWeight.w800,
                  color: colors.onPrimary,
                ),
              ),
            )
          else if (isBullet)
            Container(
              width: scaled(6),
              height: scaled(6),
              margin: EdgeInsets.only(
                top: scaled(8),
                left: scaled(4),
                right: scaled(12),
              ),
              decoration: BoxDecoration(
                color: colors.primary,
                shape: BoxShape.circle,
              ),
            ),
          Expanded(child: Text.rich(text)),
        ],
      ),
    );
  }
}
