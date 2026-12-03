// The 친구 (friends) screen. You can:
//   - search for someone by email and send them a friend request
//   - accept or decline requests you received
//   - cancel requests you sent
//   - see your friends (tap one to open their profile)
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../router.dart';
import '../services/friends.dart';
import '../theme/themes.dart';
import '../utils/format.dart';
import '../widgets/app_icon.dart';
import '../widgets/common.dart';
import '../widgets/motion.dart';

class FriendsScreen extends StatefulWidget {
  const FriendsScreen({super.key});
  @override
  State<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends State<FriendsScreen> with RouteFocusReload {
  final _emailController = TextEditingController();

  // Search
  bool _searching = false;

  /// The person found by the last search, if any.
  UserSearchResult? _foundUser;

  /// True when the last search found nobody.
  bool _notFound = false;

  bool _sendingRequest = false;

  // Friends list
  List<FriendDoc> _friends = [];
  bool _loadingFriends = true;

  @override
  String get focusPath => '/friends';

  @override
  void onRouteFocused() => _loadFriends();

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _loadFriends() async {
    setState(() => _loadingFriends = true);
    try {
      final friends = await getMyFriends();
      if (mounted) setState(() => _friends = friends);
    } catch (error) {
      debugPrint('loadFriends failed: $error');
      if (mounted) setState(() => _friends = []);
    } finally {
      if (mounted) setState(() => _loadingFriends = false);
    }
  }

  Future<void> _search() async {
    if (_emailController.text.trim().isEmpty) return;
    setState(() {
      _searching = true;
      _foundUser = null;
      _notFound = false;
    });
    try {
      final user = await searchUserByEmail(_emailController.text);
      setState(() {
        _foundUser = user;
        _notFound = user == null;
      });
    } catch (error) {
      debugPrint('search failed: $error');
      setState(() => _notFound = true);
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _sendRequest(UserSearchResult user) async {
    setState(() => _sendingRequest = true);
    try {
      await sendFriendRequest(user.uid, user.displayName, user.email);
      setState(() => _foundUser = null);
      _emailController.clear();
      await _loadFriends();
    } catch (error) {
      debugPrint('send request failed: $error');
    } finally {
      if (mounted) setState(() => _sendingRequest = false);
    }
  }

  Future<void> _accept(FriendDoc friend) async {
    await acceptFriendRequest(friend.uid);
    await _loadFriends();
  }

  /// Declines a received request, cancels a sent one.
  Future<void> _remove(FriendDoc friend) async {
    await removeFriend(friend.uid);
    await _loadFriends();
  }

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final colors = context.colors;

    // Split the list into the three groups shown on screen.
    final received = <FriendDoc>[];
    final sent = <FriendDoc>[];
    final accepted = <FriendDoc>[];
    for (final friend in _friends) {
      if (friend.status == 'accepted') {
        accepted.add(friend);
      } else if (friend.status == 'pending' && friend.direction == 'received') {
        received.add(friend);
      } else if (friend.status == 'pending' && friend.direction == 'sent') {
        sent.add(friend);
      }
    }

    final foundUser = _foundUser;

    return Scaffold(
      backgroundColor: colors.bg,
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(scaled(24), 0, scaled(24), scaled(48)),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          children: staggered([
            SizedBox(height: scaled(20)),
            Text(
              '친구',
              style: TextStyle(
                fontSize: scaled(26).clamp(0, 32),
                fontWeight: FontWeight.w800,
                color: colors.text,
              ),
            ),
            SizedBox(height: scaled(2)),
            Text(
              '이메일로 친구를 찾아보세요',
              style: TextStyle(fontSize: scaled(13), color: colors.textFaint),
            ),
            SizedBox(height: scaled(20)),
            _EmailSearchRow(
              controller: _emailController,
              searching: _searching,
              onSearch: _search,
            ),
            SizedBox(height: scaled(16)),

            // Search result
            if (_notFound)
              Padding(
                padding: EdgeInsets.only(bottom: scaled(20)),
                child: Text(
                  '사용자를 찾을 수 없습니다.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: scaled(13),
                    color: colors.textFaint,
                  ),
                ),
              ),
            if (foundUser != null)
              _FoundUserCard(
                user: foundUser,
                sending: _sendingRequest,
                onSendRequest: () => _sendRequest(foundUser),
              ),

            // Friends and requests
            if (_loadingFriends)
              Padding(
                padding: EdgeInsets.only(top: scaled(20)),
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
                const _GroupLabel('받은 요청'),
                for (final friend in received)
                  _FriendCard(
                    friend: friend,
                    subtitle: friend.email ?? '',
                    trailing: [
                      _SmallButton(
                        text: '수락',
                        primary: true,
                        onTap: () => _accept(friend),
                      ),
                      _SmallButton(
                        text: '거절',
                        primary: false,
                        onTap: () => _remove(friend),
                      ),
                    ],
                  ),
              ],
              if (sent.isNotEmpty) ...[
                const _GroupLabel('보낸 요청'),
                for (final friend in sent)
                  _FriendCard(
                    friend: friend,
                    subtitle: '대기 중...',
                    trailing: [
                      _SmallButton(
                        text: '취소',
                        primary: false,
                        onTap: () => _remove(friend),
                      ),
                    ],
                  ),
              ],
              _GroupLabel('내 친구 (${accepted.length})'),
              if (accepted.isEmpty)
                Padding(
                  padding: EdgeInsets.symmetric(vertical: scaled(16)),
                  child: const EmptyMessage(
                    title: '아직 친구가 없어요',
                    subtitle: '이메일로 친구를 추가하고 함께 공부해요',
                  ),
                )
              else
                for (final friend in accepted)
                  _FriendCard(
                    friend: friend,
                    subtitle: friend.email ?? '',
                    trailing: [
                      AppIcon(
                        'chevron-forward',
                        size: scaled(14),
                        color: colors.border,
                      ),
                    ],
                    onTap: () => context.go('/friends/profile/${friend.uid}'),
                  ),
            ],
          ]),
        ),
      ),
    );
  }
}

/// The email box with the blue 검색 button next to it.
class _EmailSearchRow extends StatelessWidget {
  final TextEditingController controller;
  final bool searching;
  final VoidCallback onSearch;
  const _EmailSearchRow({
    required this.controller,
    required this.searching,
    required this.onSearch,
  });

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final colors = context.colors;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Container(
              padding: EdgeInsets.symmetric(
                horizontal: scaled(16),
                vertical: scaled(2),
              ),
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: BorderRadius.circular(kSharp),
              ),
              child: TextField(
                controller: controller,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                onSubmitted: (_) => onSearch(),
                style: TextStyle(fontSize: scaled(14), color: colors.text),
                decoration: InputDecoration(
                  border: InputBorder.none,
                  hintText: 'friend@email.com',
                  hintStyle: TextStyle(color: colors.textFaint),
                ),
              ),
            ),
          ),
          SizedBox(width: scaled(8)),
          Tap(
            onTap: searching ? null : onSearch,
            child: Container(
              padding: EdgeInsets.symmetric(horizontal: scaled(18)),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: colors.primary,
                borderRadius: BorderRadius.circular(999),
              ),
              child: searching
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
                        fontSize: scaled(13),
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The person found by a search, with a 친구 요청 button.
class _FoundUserCard extends StatelessWidget {
  final UserSearchResult user;
  final bool sending;
  final VoidCallback onSendRequest;
  const _FoundUserCard({
    required this.user,
    required this.sending,
    required this.onSendRequest,
  });

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final colors = context.colors;
    return Container(
      margin: EdgeInsets.only(bottom: scaled(20)),
      padding: EdgeInsets.all(scaled(16)),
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
              color: colors.primary,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Text(
              initialsOf(user.displayName),
              style: TextStyle(
                color: colors.onPrimary,
                fontWeight: FontWeight.w800,
                fontSize: scaled(15),
              ),
            ),
          ),
          SizedBox(width: scaled(12)),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  user.displayName,
                  style: TextStyle(
                    fontSize: scaled(14),
                    fontWeight: FontWeight.w700,
                    color: colors.text,
                  ),
                ),
                SizedBox(height: scaled(2)),
                Text(
                  user.email,
                  style: TextStyle(
                    fontSize: scaled(12),
                    color: colors.textFaint,
                  ),
                ),
              ],
            ),
          ),
          Tap(
            onTap: sending ? null : onSendRequest,
            child: Container(
              padding: EdgeInsets.symmetric(
                vertical: scaled(10),
                horizontal: scaled(16),
              ),
              decoration: BoxDecoration(
                color: colors.primary,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                sending ? '...' : '친구 요청',
                style: TextStyle(
                  color: colors.onPrimary,
                  fontWeight: FontWeight.w700,
                  fontSize: scaled(12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A small grey heading above each group, like "받은 요청".
class _GroupLabel extends StatelessWidget {
  final String text;
  const _GroupLabel(this.text);

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    return Padding(
      padding: EdgeInsets.only(top: scaled(4), bottom: scaled(10)),
      child: Text(
        text,
        style: TextStyle(
          fontSize: scaled(11),
          color: context.colors.textFaint,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.6,
        ),
      ),
    );
  }
}

/// A small button like 수락 (blue) or 거절 / 취소 (grey with red text).
class _SmallButton extends StatelessWidget {
  final String text;
  final bool primary;
  final VoidCallback onTap;
  const _SmallButton({
    required this.text,
    required this.primary,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final colors = context.colors;
    return Tap(
      onTap: onTap,
      child: Container(
        margin: EdgeInsets.only(left: primary ? 0 : scaled(6)),
        padding: EdgeInsets.symmetric(
          vertical: scaled(8),
          horizontal: scaled(12),
        ),
        decoration: BoxDecoration(
          color: primary ? colors.primary : colors.surfaceAlt,
          borderRadius: BorderRadius.circular(scaled(10)),
        ),
        child: Text(
          text,
          style: TextStyle(
            color: primary ? colors.onPrimary : colors.danger,
            fontWeight: FontWeight.w700,
            fontSize: scaled(11),
          ),
        ),
      ),
    );
  }
}

/// One person: initials, name, a second line, and widgets on the right.
/// If [onTap] is given, the whole card is tappable.
class _FriendCard extends StatelessWidget {
  final FriendDoc friend;
  final String subtitle;
  final List<Widget> trailing;
  final VoidCallback? onTap;
  const _FriendCard({
    required this.friend,
    required this.subtitle,
    this.trailing = const [],
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    final colors = context.colors;
    final card = Container(
      margin: EdgeInsets.only(bottom: scaled(10)),
      padding: EdgeInsets.all(scaled(14)),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(kSharp),
      ),
      child: Row(
        children: [
          Container(
            width: scaled(36),
            height: scaled(36),
            decoration: BoxDecoration(
              color: colors.primarySoft,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Text(
              initialsOf(friend.displayName ?? 'User'),
              style: TextStyle(
                color: colors.primary,
                fontWeight: FontWeight.w800,
                fontSize: scaled(13),
              ),
            ),
          ),
          SizedBox(width: scaled(12)),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  friend.displayName ?? '',
                  style: TextStyle(
                    fontSize: scaled(13),
                    fontWeight: FontWeight.w700,
                    color: colors.text,
                  ),
                ),
                SizedBox(height: scaled(1)),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: scaled(11),
                    color: colors.textFaint,
                  ),
                ),
              ],
            ),
          ),
          ...trailing,
        ],
      ),
    );
    if (onTap == null) return card;
    return Tap(activeOpacity: 0.75, onTap: onTap, child: card);
  }
}
