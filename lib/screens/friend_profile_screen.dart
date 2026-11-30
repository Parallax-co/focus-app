// app/friend-profile.tsx — a friend's stats (from all sessions) and the notes
// they marked public.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../theme/themes.dart';
import 'package:go_router/go_router.dart';

import '../router.dart';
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
      final p = (await db.collection('users').doc(widget.uid).get()).data();
      final snap = await db
          .collection('users')
          .doc(widget.uid)
          .collection('sessions')
          .get();
      final list =
          snap.docs.map((d) => Session.fromMap(d.id, d.data())).toList()
            ..sort((a, b) => b.startTime.compareTo(a.startTime));
      if (!mounted) return;
      setState(() {
        _name = p?['displayName'] as String? ?? 'User';
        _email = p?['email'] as String? ?? '';
        _sessions = list;
      });
    } catch (e) {
      debugPrint('failed to load friend profile: $e');
      if (mounted) {
        setState(() {
          _error = '친구 정보를 불러올 수 없습니다.';
          _name = null;
          _sessions = [];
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
        final rs = Rs.of(ctx);
        final colors = ctx.colors;
        final label = TextStyle(
          fontSize: rs(11),
          color: colors.textFaint,
          fontWeight: FontWeight.w700,
        );
        Widget content(String t) => Container(
          width: double.infinity,
          padding: EdgeInsets.all(rs(16)),
          decoration: BoxDecoration(
            color: colors.surfaceAlt,
            borderRadius: BorderRadius.circular(kSharp),
          ),
          child: SelectableText(
            t,
            style: TextStyle(
              fontSize: rs(14),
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
                          fontSize: rs(18),
                          fontWeight: FontWeight.w800,
                          color: colors.text,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${formatKDate(s.start)} · ${formatClock(s.start)}',
                        style: TextStyle(
                          fontSize: rs(12),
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
                      size: rs(18),
                      color: colors.textMuted,
                    ),
                  ),
                ),
              ],
            ),
            SizedBox(height: rs(18)),
            Container(
              padding: EdgeInsets.all(rs(14)),
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppIcon('time-outline', size: rs(18), color: colors.primary),
                  const SizedBox(height: 5),
                  Text('집중 시간', style: label),
                  const SizedBox(height: 5),
                  Text(
                    formatHmCoarse(s.durationMs),
                    style: TextStyle(
                      fontSize: rs(18),
                      fontWeight: FontWeight.w800,
                      color: colors.text,
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: rs(20)),
            Flexible(
              child: SingleChildScrollView(
                padding: EdgeInsets.only(bottom: rs(20)),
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
                      SizedBox(height: rs(18)),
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
    final rs = Rs.of(context);
    final colors = context.colors;
    final daily = dailyTotals(_sessions);
    final totalMs = _sessions.fold<int>(0, (a, s) => a + s.durationMs);
    final todayMs =
        daily[startOfDay(DateTime.now().millisecondsSinceEpoch)] ?? 0;
    // Stats use all sessions; only notes marked public are listed.
    final notes = _sessions
        .where((s) => (s.noteText?.trim().isNotEmpty ?? false) && s.isPublic)
        .toList();

    return Scaffold(
      backgroundColor: colors.pageBg,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(rs(24), rs(20), rs(24), rs(16)),
              child: Row(
                children: [
                  Tap(
                    onTap: () => context.canPop()
                        ? context.pop()
                        : context.go('/friends'),
                    child: Container(
                      width: rs(34),
                      height: rs(34),
                      decoration: BoxDecoration(
                        color: colors.surface,
                        borderRadius: BorderRadius.circular(rs(10)),
                      ),
                      alignment: Alignment.center,
                      child: AppIcon(
                        'chevron-back',
                        size: rs(18),
                        color: colors.text,
                      ),
                    ),
                  ),
                  SizedBox(width: rs(12)),
                  Text(
                    '친구 프로필',
                    style: TextStyle(
                      fontSize: rs(18),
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
                          fontSize: rs(13),
                          color: colors.textFaint,
                        ),
                      ),
                    )
                  : ListView(
                      padding: EdgeInsets.only(bottom: rs(48)),
                      children: staggered([
                        Padding(
                          padding: EdgeInsets.only(top: rs(8), bottom: rs(28)),
                          child: Column(
                            children: [
                              Container(
                                width: rs(88),
                                height: rs(88),
                                margin: EdgeInsets.only(bottom: rs(14)),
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
                                    fontSize: rs(30),
                                    fontWeight: FontWeight.w800,
                                    color: colors.onPrimary,
                                  ),
                                ),
                              ),
                              Text(
                                _name!,
                                style: TextStyle(
                                  fontSize: rs(20),
                                  fontWeight: FontWeight.w800,
                                  color: colors.text,
                                ),
                              ),
                              SizedBox(height: rs(4)),
                              Text(
                                _email,
                                style: TextStyle(
                                  fontSize: rs(13),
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
                            value: '${streakFrom(daily)}일',
                            green: true,
                          ),
                          right: StatPill(
                            icon: 'clock-o',
                            label: '오늘',
                            value: formatHmCoarse(todayMs),
                          ),
                        ),
                        StatPillRow(
                          left: StatPill(
                            icon: 'calendar-check-o',
                            label: '공부한 날',
                            value: '${daily.length}일',
                          ),
                          right: StatPill(
                            icon: 'book',
                            label: '누적 시간',
                            value: formatHmCoarse(totalMs),
                          ),
                        ),
                        Padding(
                          padding: EdgeInsets.fromLTRB(
                            rs(24),
                            rs(8),
                            rs(24),
                            rs(10),
                          ),
                          child: Text(
                            '노트 (${notes.length})',
                            style: TextStyle(
                              fontSize: rs(11),
                              color: colors.textFaint,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.6,
                            ),
                          ),
                        ),
                        if (notes.isEmpty)
                          Padding(
                            padding: EdgeInsets.symmetric(vertical: rs(24)),
                            child: Text(
                              '공개된 노트가 없어요',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: rs(13),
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
                                  rs(24),
                                  0,
                                  rs(24),
                                  rs(10),
                                ),
                                padding: EdgeInsets.all(rs(14)),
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
                                              fontSize: rs(13),
                                              fontWeight: FontWeight.w700,
                                              color: colors.text,
                                            ),
                                          ),
                                        ),
                                        Text(
                                          formatKDate(n.start),
                                          style: TextStyle(
                                            fontSize: rs(11),
                                            color: colors.textFaint,
                                          ),
                                        ),
                                      ],
                                    ),
                                    SizedBox(height: rs(6)),
                                    Text(
                                      n.noteText!,
                                      maxLines: 4,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: rs(13),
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
