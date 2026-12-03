// A friend's stats (from their leaderboard doc) and the notes they marked
// public. Only public sessions are fetched: private notes never leave the
// owner's account (firestore.rules enforces the same).
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../theme/themes.dart';
import 'package:go_router/go_router.dart';

import '../router.dart';
import '../services/leaderboard.dart';
import '../services/stats.dart';
import '../services/storage.dart';
import '../utils/format.dart';
import '../widgets/app_icon.dart';
import '../widgets/common.dart';
import '../widgets/motion.dart';
import 'profile_screen.dart' show StatPill, StatPillRow;

class FriendProfileScreen extends StatefulWidget {
  final String uid;
  const FriendProfileScreen({super.key, required this.uid});
  @override
  State<FriendProfileScreen> createState() => _FriendProfileScreenState();
}

class _FriendProfileScreenState extends State<FriendProfileScreen>
    with RouteFocusReload {
  String? _name;
  String _email = '';
  List<Session> _sessions = [];
  FriendStats? _stats;
  bool _loading = true;
  String? _error;

  @override
  String get focusPath => '/friends/profile/${widget.uid}';

  @override
  void onRouteFocused() => _load();

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final db = FirebaseFirestore.instance;
      final profile = (await db.collection('users').doc(widget.uid).get())
          .data();
      final snap = await db
          .collection('users')
          .doc(widget.uid)
          .collection('sessions')
          .where('isPublic', isEqualTo: true)
          .get();
      FriendStats? stats;
      try {
        stats = await getFriendStats(widget.uid);
      } catch (e) {
        debugPrint('friend stats failed: $e');
      }
      final list =
          snap.docs.map((d) => Session.fromMap(d.id, d.data())).toList()
            ..sort((a, b) => b.startTime.compareTo(a.startTime));
      if (!mounted) return;
      setState(() {
        _name = profile?['displayName'] as String? ?? 'User';
        _email = profile?['email'] as String? ?? '';
        _sessions = list;
        _stats = stats;
      });
    } catch (e) {
      debugPrint('failed to load friend profile: $e');
      if (mounted) {
        setState(() {
          _error = '친구 정보를 불러올 수 없습니다.';
          _name = null;
          _sessions = [];
          _stats = null;
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _openNote(Session s) {
    showAppSheet(
      context,
      maxHeightFactor: 0.82,
      barrier: const Color.fromRGBO(0, 0, 0, 0.45),
      padding: const EdgeInsets.fromLTRB(22, 14, 22, 36),
      handleWidth: 38,
      handleGap: 18,
      builder: (ctx) {
        final scaled = ScreenScale.of(ctx);
        final colors = ctx.colors;
        final label = TextStyle(
          fontSize: scaled(11),
          color: colors.textFaint,
          fontWeight: FontWeight.w700,
        );
        Widget content(String t) => Container(
          width: double.infinity,
          padding: EdgeInsets.all(scaled(16)),
          decoration: BoxDecoration(
            color: colors.surfaceAlt,
            borderRadius: BorderRadius.circular(kSharp),
          ),
          child: SelectableText(
            t,
            style: TextStyle(
              fontSize: scaled(14),
              height: 24 / 14,
              color: colors.text,
            ),
          ),
        );
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        (s.subject?.isNotEmpty ?? false) ? s.subject! : '공부 세션',
                        style: TextStyle(
                          fontSize: scaled(18),
                          fontWeight: FontWeight.w800,
                          color: colors.text,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${formatKDate(s.start)} · ${formatClock(s.start)}',
                        style: TextStyle(
                          fontSize: scaled(12),
                          color: colors.textFaint,
                        ),
                      ),
                    ],
                  ),
                ),
                Tap(
                  onTap: () => Navigator.of(ctx).pop(),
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
              ],
            ),
            SizedBox(height: scaled(18)),
            Container(
              padding: EdgeInsets.all(scaled(14)),
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppIcon(
                    'time-outline',
                    size: scaled(18),
                    color: colors.primary,
                  ),
                  const SizedBox(height: 5),
                  Text('집중 시간', style: label),
                  const SizedBox(height: 5),
                  Text(
                    formatHmCoarse(s.durationMs),
                    style: TextStyle(
                      fontSize: scaled(18),
                      fontWeight: FontWeight.w800,
                      color: colors.text,
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: scaled(20)),
            Flexible(
              child: SingleChildScrollView(
                padding: EdgeInsets.only(bottom: scaled(20)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('작성한 노트', style: label),
                    const SizedBox(height: 8),
                    content(
                      (s.noteText?.trim().isNotEmpty ?? false)
                          ? s.noteText!
                          : '작성된 노트가 없습니다.',
                    ),
                    if (s.aiSummary?.trim().isNotEmpty ?? false) ...[
                      SizedBox(height: scaled(18)),
                      Text('AI 요약', style: label),
                      const SizedBox(height: 8),
                      content(s.aiSummary!),
                    ],
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final colors = context.colors;
    // Friends who haven't opened the updated app yet have no totals on their
    // leaderboard doc; fall back to their public sessions.
    final daily = dailyTotals(_sessions);
    final stats =
        _stats ??
        FriendStats(
          streak: streakFrom(daily),
          todayMs:
              daily[startOfDay(DateTime.now().millisecondsSinceEpoch)] ?? 0,
          studyDays: daily.length,
          totalMs: _sessions.fold<int>(0, (a, s) => a + s.durationMs),
        );
    final notes = _sessions
        .where((s) => (s.noteText?.trim().isNotEmpty ?? false) && s.isPublic)
        .toList();

    return Scaffold(
      backgroundColor: colors.bg,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                scaled(24),
                scaled(20),
                scaled(24),
                scaled(16),
              ),
              child: Row(
                children: [
                  Tap(
                    onTap: () => context.canPop()
                        ? context.pop()
                        : context.go('/friends'),
                    child: Container(
                      width: scaled(34),
                      height: scaled(34),
                      decoration: BoxDecoration(
                        color: colors.surface,
                        borderRadius: BorderRadius.circular(scaled(10)),
                      ),
                      alignment: Alignment.center,
                      child: AppIcon(
                        'chevron-back',
                        size: scaled(18),
                        color: colors.text,
                      ),
                    ),
                  ),
                  SizedBox(width: scaled(12)),
                  Text(
                    '친구 프로필',
                    style: TextStyle(
                      fontSize: scaled(18),
                      fontWeight: FontWeight.w800,
                      color: colors.text,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _loading
                  ? Center(
                      child: SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.4,
                          color: colors.primary,
                        ),
                      ),
                    )
                  : (_error != null || _name == null)
                  ? Center(
                      child: Text(
                        _error ?? '친구 정보를 불러올 수 없습니다.',
                        style: TextStyle(
                          fontSize: scaled(13),
                          color: colors.textFaint,
                        ),
                      ),
                    )
                  : ListView(
                      padding: EdgeInsets.only(bottom: scaled(48)),
                      children: staggered([
                        Padding(
                          padding: EdgeInsets.only(
                            top: scaled(8),
                            bottom: scaled(28),
                          ),
                          child: Column(
                            children: [
                              Container(
                                width: scaled(88),
                                height: scaled(88),
                                margin: EdgeInsets.only(bottom: scaled(14)),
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
                                child: Text(
                                  initialsOf(_name!),
                                  style: TextStyle(
                                    fontSize: scaled(30),
                                    fontWeight: FontWeight.w800,
                                    color: colors.onPrimary,
                                  ),
                                ),
                              ),
                              Text(
                                _name!,
                                style: TextStyle(
                                  fontSize: scaled(20),
                                  fontWeight: FontWeight.w800,
                                  color: colors.text,
                                ),
                              ),
                              SizedBox(height: scaled(4)),
                              Text(
                                _email,
                                style: TextStyle(
                                  fontSize: scaled(13),
                                  color: colors.textFaint,
                                ),
                              ),
                            ],
                          ),
                        ),
                        StatPillRow(
                          left: StatPill(
                            icon: 'fire',
                            label: '연속',
                            value: '${stats.streak}일',
                            green: true,
                          ),
                          right: StatPill(
                            icon: 'clock-o',
                            label: '오늘',
                            value: formatHmCoarse(stats.todayMs),
                          ),
                        ),
                        StatPillRow(
                          left: StatPill(
                            icon: 'calendar-check-o',
                            label: '공부한 날',
                            value: '${stats.studyDays}일',
                          ),
                          right: StatPill(
                            icon: 'book',
                            label: '누적 시간',
                            value: formatHmCoarse(stats.totalMs),
                          ),
                        ),
                        Padding(
                          padding: EdgeInsets.fromLTRB(
                            scaled(24),
                            scaled(8),
                            scaled(24),
                            scaled(10),
                          ),
                          child: Text(
                            '노트 (${notes.length})',
                            style: TextStyle(
                              fontSize: scaled(11),
                              color: colors.textFaint,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.6,
                            ),
                          ),
                        ),
                        if (notes.isEmpty)
                          Padding(
                            padding: EdgeInsets.symmetric(vertical: scaled(24)),
                            child: Text(
                              '공개된 노트가 없어요',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: scaled(13),
                                color: colors.textFaint,
                              ),
                            ),
                          )
                        else
                          for (final n in notes)
                            Tap(
                              activeOpacity: 0.75,
                              onTap: () => _openNote(n),
                              child: Container(
                                margin: EdgeInsets.fromLTRB(
                                  scaled(24),
                                  0,
                                  scaled(24),
                                  scaled(10),
                                ),
                                padding: EdgeInsets.all(scaled(14)),
                                decoration: BoxDecoration(
                                  color: colors.surface,
                                  borderRadius: BorderRadius.circular(kSharp),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            (n.subject?.isNotEmpty ?? false)
                                                ? n.subject!
                                                : '공부 세션',
                                            style: TextStyle(
                                              fontSize: scaled(13),
                                              fontWeight: FontWeight.w700,
                                              color: colors.text,
                                            ),
                                          ),
                                        ),
                                        Text(
                                          formatKDate(n.start),
                                          style: TextStyle(
                                            fontSize: scaled(11),
                                            color: colors.textFaint,
                                          ),
                                        ),
                                      ],
                                    ),
                                    SizedBox(height: scaled(6)),
                                    Text(
                                      n.noteText!,
                                      maxLines: 4,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: scaled(13),
                                        color: colors.textMuted,
                                        height: 20 / 13,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                      ]),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
