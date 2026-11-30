// app/friends.tsx — search users by email, send/accept/decline/cancel
// requests, list friends (tap → friend profile).
import 'package:flutter/material.dart';

import '../theme/themes.dart';
import 'package:go_router/go_router.dart';

import '../router.dart';
import '../services/friends.dart';
import '../utils/format.dart';
import '../widgets/app_icon.dart';
import '../widgets/common.dart';
import '../widgets/motion.dart';
import '../widgets/orbi.dart';

class FriendsScreen extends StatefulWidget {
  const FriendsScreen({super.key});
  @override
  State<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends State<FriendsScreen> with RouteFocusReload {
  final _email = TextEditingController();
  bool _searching = false;
  Object? _result; // null | UserSearchResult | 'not_found'
  bool _sending = false;
  List<FriendDoc> _friends = [];
  bool _loadingFriends = true;

  @override
  String get focusPath => '/friends';

  @override
  void onRouteFocused() => _loadFriends();

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _loadFriends() async {
    setState(() => _loadingFriends = true);
    try {
      final list = await getMyFriends();
      if (mounted) setState(() => _friends = list);
    } catch (e) {
      debugPrint('loadFriends failed: $e');
      if (mounted) setState(() => _friends = []);
    } finally {
      if (mounted) setState(() => _loadingFriends = false);
    }
  }

  Future<void> _search() async {
    if (_email.text.trim().isEmpty) return;
    setState(() {
      _searching = true;
      _result = null;
    });
    try {
      final r = await searchUserByEmail(_email.text);
      setState(() => _result = r ?? 'not_found');
    } catch (e) {
      debugPrint('search failed: $e');
      setState(() => _result = 'not_found');
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _send(UserSearchResult u) async {
    setState(() => _sending = true);
    try {
      await sendFriendRequest(u.uid, u.displayName, u.email);
      setState(() => _result = null);
      _email.clear();
      await _loadFriends();
    } catch (e) {
      debugPrint('send request failed: $e');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    final colors = context.colors;
    final received = _friends
        .where((f) => f.status == 'pending' && f.direction == 'received')
        .toList();
    final sent = _friends
        .where((f) => f.status == 'pending' && f.direction == 'sent')
        .toList();
    final accepted = _friends.where((f) => f.status == 'accepted').toList();

    Widget label(String t) => Padding(
      padding: EdgeInsets.only(top: rs(4), bottom: rs(10)),
      child: Text(
        t,
        style: TextStyle(
          fontSize: rs(11),
          color: colors.textFaint,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.6,
        ),
      ),
    );

    Widget smallBtn(
      String text, {
      required bool primary,
      required VoidCallback onTap,
    }) => Tap(
      onTap: onTap,
      child: Container(
        margin: EdgeInsets.only(left: primary ? 0 : rs(6)),
        padding: EdgeInsets.symmetric(vertical: rs(8), horizontal: rs(12)),
        decoration: BoxDecoration(
          color: primary ? colors.primary : colors.surfaceAlt,
          borderRadius: BorderRadius.circular(rs(10)),
        ),
        child: Text(
          text,
          style: TextStyle(
            color: primary ? colors.onPrimary : colors.danger,
            fontWeight: FontWeight.w700,
            fontSize: rs(11),
          ),
        ),
      ),
    );

    Widget friendCard(
      FriendDoc f, {
      required String subtitle,
      List<Widget> trailing = const [],
      VoidCallback? onTap,
    }) {
      final card = Container(
        margin: EdgeInsets.only(bottom: rs(10)),
        padding: EdgeInsets.all(rs(14)),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(kSharp),
        ),
        child: Row(
          children: [
            Container(
              width: rs(36),
              height: rs(36),
              decoration: BoxDecoration(
                color: colors.primarySoft,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Text(
                initialsOf(f.displayName ?? 'User'),
                style: TextStyle(
                  color: colors.primary,
                  fontWeight: FontWeight.w800,
                  fontSize: rs(13),
                ),
              ),
            ),
            SizedBox(width: rs(12)),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    f.displayName ?? '',
                    style: TextStyle(
                      fontSize: rs(13),
                      fontWeight: FontWeight.w700,
                      color: colors.text,
                    ),
                  ),
                  SizedBox(height: rs(1)),
                  Text(
                    subtitle,
                    style: TextStyle(fontSize: rs(11), color: colors.textFaint),
                  ),
                ],
              ),
            ),
            ...trailing,
          ],
        ),
      );
      return onTap == null
          ? card
          : Tap(activeOpacity: 0.75, onTap: onTap, child: card);
    }

    final result = _result;
    return Scaffold(
      backgroundColor: colors.pageBg,
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(rs(24), 0, rs(24), rs(48)),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          children: staggered([
            SizedBox(height: rs(20)),
            Text(
              '친구',
              style: TextStyle(
                fontSize: rs(26).clamp(0, 32),
                fontWeight: FontWeight.w800,
                color: colors.text,
              ),
            ),
            SizedBox(height: rs(2)),
            Text(
              '이메일로 친구를 찾아보세요',
              style: TextStyle(fontSize: rs(13), color: colors.textFaint),
            ),
            SizedBox(height: rs(20)),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: rs(16),
                        vertical: rs(2),
                      ),
                      decoration: BoxDecoration(
                        color: colors.surface,
                        borderRadius: BorderRadius.circular(kSharp),
                      ),
                      child: TextField(
                        controller: _email,
                        keyboardType: TextInputType.emailAddress,
                        autocorrect: false,
                        onSubmitted: (_) => _search(),
                        style: TextStyle(fontSize: rs(14), color: colors.text),
                        decoration: InputDecoration(
                          border: InputBorder.none,
                          hintText: 'friend@email.com',
                          hintStyle: TextStyle(color: colors.textFaint),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(width: rs(8)),
                  Tap(
                    onTap: _searching ? null : _search,
                    child: Container(
                      padding: EdgeInsets.symmetric(horizontal: rs(18)),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: colors.primary,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: _searching
                          ? SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: colors.onPrimary,
                              ),
                            )
                          : Text(
                              '검색',
                              style: TextStyle(
                                color: colors.onPrimary,
                                fontWeight: FontWeight.w700,
                                fontSize: rs(13),
                              ),
                            ),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: rs(16)),
            if (result == 'not_found')
              Padding(
                padding: EdgeInsets.only(bottom: rs(20)),
                child: Text(
                  '사용자를 찾을 수 없습니다.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: rs(13), color: colors.textFaint),
                ),
              ),
            if (result is UserSearchResult)
              Container(
                margin: EdgeInsets.only(bottom: rs(20)),
                padding: EdgeInsets.all(rs(16)),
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
                        color: colors.primary,
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        initialsOf(result.displayName),
                        style: TextStyle(
                          color: colors.onPrimary,
                          fontWeight: FontWeight.w800,
                          fontSize: rs(15),
                        ),
                      ),
                    ),
                    SizedBox(width: rs(12)),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            result.displayName,
                            style: TextStyle(
                              fontSize: rs(14),
                              fontWeight: FontWeight.w700,
                              color: colors.text,
                            ),
                          ),
                          SizedBox(height: rs(2)),
                          Text(
                            result.email,
                            style: TextStyle(
                              fontSize: rs(12),
                              color: colors.textFaint,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Tap(
                      onTap: _sending ? null : () => _send(result),
                      child: Container(
                        padding: EdgeInsets.symmetric(
                          vertical: rs(10),
                          horizontal: rs(16),
                        ),
                        decoration: BoxDecoration(
                          color: colors.primary,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          _sending ? '...' : '친구 요청',
                          style: TextStyle(
                            color: colors.onPrimary,
                            fontWeight: FontWeight.w700,
                            fontSize: rs(12),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            if (_loadingFriends)
              Padding(
                padding: EdgeInsets.only(top: rs(20)),
                child: Center(
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.4,
                      color: colors.primary,
                    ),
                  ),
                ),
              )
            else ...[
              if (received.isNotEmpty) ...[
                label('받은 요청'),
                for (final f in received)
                  friendCard(
                    f,
                    subtitle: f.email ?? '',
                    trailing: [
                      smallBtn(
                        '수락',
                        primary: true,
                        onTap: () async {
                          await acceptFriendRequest(f.uid);
                          await _loadFriends();
                        },
                      ),
                      smallBtn(
                        '거절',
                        primary: false,
                        onTap: () async {
                          await removeFriend(f.uid);
                          await _loadFriends();
                        },
                      ),
                    ],
                  ),
              ],
              if (sent.isNotEmpty) ...[
                label('보낸 요청'),
                for (final f in sent)
                  friendCard(
                    f,
                    subtitle: '대기 중...',
                    trailing: [
                      smallBtn(
                        '취소',
                        primary: false,
                        onTap: () async {
                          await removeFriend(f.uid);
                          await _loadFriends();
                        },
                      ),
                    ],
                  ),
              ],
              label('내 친구 (${accepted.length})'),
              if (accepted.isEmpty)
                Padding(
                  padding: EdgeInsets.symmetric(vertical: rs(16)),
                  child: const OrbiEmpty(
                    mood: OrbiMood.happy,
                    title: '아직 친구가 없어요',
                    subtitle: '이메일로 친구를 추가하고 함께 공부해요',
                    size: 104,
                  ),
                )
              else
                for (final f in accepted)
                  friendCard(
                    f,
                    subtitle: f.email ?? '',
                    trailing: [
                      AppIcon(
                        'chevron-forward',
                        size: rs(14),
                        color: colors.border,
                      ),
                    ],
                    onTap: () => context.go('/friends/profile/${f.uid}'),
                  ),
            ],
          ]),
        ),
      ),
    );
  }
}
