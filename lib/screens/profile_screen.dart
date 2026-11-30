// app/profile.tsx — login/signup (+ password reset), profile stats, and the
// account sheets: edit name, change password, notifications, theme picker.
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../router.dart';
import '../services/password_reset.dart';
import '../services/stats.dart';
import '../services/storage.dart';
import '../state/theme_controller.dart';
import '../theme/themes.dart';
import '../utils/format.dart';
import '../widgets/app_icon.dart';
import '../services/user_profile.dart';
import '../widgets/common.dart';
import '../widgets/goal_sheet.dart';
import '../widgets/motion.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> with RouteFocusReload {
  List<Session> _sessions = [];
  int _nameTick = 0; // bump to re-read displayName after editing

  @override
  String get focusPath => '/profile';

  @override
  void onRouteFocused() => _load();

  Future<void> _load() async {
    final s = await getSessions();
    if (mounted) setState(() => _sessions = s);
  }

  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    final colors = context.colors;
    final user = context.watch<User?>();
    // Reload sessions when the signed-in account changes.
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
                  Expanded(
                    child: Text(
                      '프로필',
                      style: TextStyle(
                        fontSize: rs(22),
                        fontWeight: FontWeight.w800,
                        color: colors.text,
                        letterSpacing: -0.5,
                      ),
                    ),
                  ),
                  if (user != null)
                    Tap(
                      onTap: () => FirebaseAuth.instance.signOut(),
                      child: AppIcon(
                        'log-out-outline',
                        size: rs(20),
                        color: colors.textFaint,
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: user == null
                  ? _LoggedOut(
                      onLogin: () => _openLogin(context, signup: false),
                      onSignup: () => _openLogin(context, signup: true),
                    )
                  : _LoggedIn(
                      key: ValueKey('${user.uid}-$_nameTick'),
                      user: user,
                      sessions: _sessions,
                      onReload: _load,
                      onNameChanged: () => setState(() => _nameTick++),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openLogin(BuildContext context, {required bool signup}) async {
    await showAppSheet(
      context,
      builder: (_) => _LoginSheet(initialSignup: signup),
    );
    _load();
  }
}

class _LoggedOut extends StatelessWidget {
  final VoidCallback onLogin;
  final VoidCallback onSignup;
  const _LoggedOut({required this.onLogin, required this.onSignup});

  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    final colors = context.colors;
    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.symmetric(horizontal: rs(32)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: rs(80),
              height: rs(80),
              margin: EdgeInsets.only(bottom: rs(20)),
              decoration: BoxDecoration(
                color: colors.surface,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: AppIcon(
                'person-outline',
                size: rs(34),
                color: colors.textFaint,
              ),
            ),
            Text(
              '로그인이 필요해요',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: rs(22),
                fontWeight: FontWeight.w800,
                color: colors.text,
              ),
            ),
            SizedBox(height: rs(8)),
            Text(
              '로그인하면 공부 기록을\n어디서든 확인할 수 있어요',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: rs(14),
                color: colors.textFaint,
                height: 22 / 14,
              ),
            ),
            SizedBox(height: rs(36)),
            Tap(
              activeOpacity: 0.85,
              onTap: onLogin,
              child: Container(
                width: double.infinity,
                padding: EdgeInsets.symmetric(vertical: rs(16)),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: colors.primary,
                  borderRadius: BorderRadius.circular(999),
                  boxShadow: primaryShadow(colors.primary),
                ),
                child: Text(
                  '로그인',
                  style: TextStyle(
                    color: colors.onPrimary,
                    fontWeight: FontWeight.w800,
                    fontSize: rs(15),
                  ),
                ),
              ),
            ),
            SizedBox(height: rs(12)),
            Tap(
              activeOpacity: 0.85,
              onTap: onSignup,
              child: Container(
                width: double.infinity,
                padding: EdgeInsets.symmetric(vertical: rs(16)),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: colors.surface,
                  borderRadius: BorderRadius.circular(kSharp),
                ),
                child: Text(
                  '회원가입',
                  style: TextStyle(
                    color: colors.textMuted,
                    fontWeight: FontWeight.w700,
                    fontSize: rs(15),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LoggedIn extends StatelessWidget {
  final User user;
  final List<Session> sessions;
  final Future<void> Function() onReload;
  final VoidCallback onNameChanged;
  const _LoggedIn({
    super.key,
    required this.user,
    required this.sessions,
    required this.onReload,
    required this.onNameChanged,
  });

  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    final colors = context.colors;
    final email = user.email ?? 'user@email.com';
    final name = user.displayName ?? email.split('@').first;
    final daily = dailyTotals(sessions);
    final totalMs = sessions.fold<int>(0, (a, s) => a + s.durationMs);
    final todayMs =
        daily[startOfDay(DateTime.now().millisecondsSinceEpoch)] ?? 0;

    Widget section(String label, List<_MenuRow> rows) => Container(
      margin: EdgeInsets.fromLTRB(rs(24), 0, rs(24), rs(16)),
      padding: EdgeInsets.fromLTRB(rs(20), rs(6), rs(20), rs(6)),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(kSharp),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.only(top: rs(16), bottom: rs(4)),
            child: Text(
              label,
              style: TextStyle(
                fontSize: rs(11),
                color: colors.textFaint,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.5,
              ),
            ),
          ),
          // Dividers only between rows, never under the last one.
          for (var i = 0; i < rows.length; i++)
            rows[i].withDivider(i < rows.length - 1),
        ],
      ),
    );

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 350),
      builder: (_, v, child) => Opacity(opacity: v, child: child),
      child: ListView(
        padding: EdgeInsets.only(bottom: rs(48)),
        children: staggered([
          Padding(
            padding: EdgeInsets.only(top: rs(12), bottom: rs(28)),
            child: Column(
              children: [
                Container(
                  width: rs(88),
                  height: rs(88),
                  margin: EdgeInsets.only(bottom: rs(14)),
                  decoration: BoxDecoration(
                    color: colors.primaryDark,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    initialsOf(name),
                    style: TextStyle(
                      fontSize: rs(30),
                      fontWeight: FontWeight.w800,
                      color: colors.onPrimary,
                    ),
                  ),
                ),
                Text(
                  name,
                  style: TextStyle(
                    fontSize: rs(20),
                    fontWeight: FontWeight.w800,
                    color: colors.text,
                  ),
                ),
                SizedBox(height: rs(4)),
                Text(
                  email,
                  style: TextStyle(fontSize: rs(13), color: colors.textFaint),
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
          section('계정', [
            _MenuRow(
              icon: 'flag',
              label: '하루 목표',
              value: goalLabel(dailyGoalMs.value),
              onTap: () async {
                await showGoalSheet(context);
                onNameChanged();
              },
            ),
            _MenuRow(
              icon: 'user-o',
              label: '프로필 수정',
              onTap: () async {
                await showAppSheet(
                  context,
                  builder: (_) => _EditProfileSheet(currentName: name),
                );
                await FirebaseAuth.instance.currentUser?.reload();
                onNameChanged();
              },
            ),
            _MenuRow(
              icon: 'lock',
              label: '비밀번호 변경',
              onTap: () => showAppSheet(
                context,
                builder: (_) => const _ChangePasswordSheet(),
              ),
            ),
            _MenuRow(
              icon: 'bell-o',
              label: '알림 설정',
              onTap: () => showAppSheet(
                context,
                builder: (_) => const _NotificationsSheet(),
              ),
            ),
            _MenuRow(
              icon: 'moon-outline',
              label: '화면 모드',
              onTap: () =>
                  showAppSheet(context, builder: (_) => const _ThemeSheet()),
            ),
          ]),
          section('앱', [
            _MenuRow(
              icon: 'bar-chart',
              label: '통계 보기',
              onTap: () => context.go('/stats'),
            ),
            _MenuRow(
              icon: 'history',
              label: '공부 기록',
              onTap: () => context.go('/history'),
            ),
          ]),
          section('기타', [
            _MenuRow(
              icon: 'sign-out',
              label: '로그아웃',
              destructive: true,
              onTap: () => FirebaseAuth.instance.signOut(),
            ),
          ]),
        ]),
      ),
    );
  }
}

class StatPillRow extends StatelessWidget {
  final Widget left;
  final Widget right;
  const StatPillRow({super.key, required this.left, required this.right});
  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(rs(24), 0, rs(24), rs(16)),
      child: Row(
        children: [
          Expanded(child: left),
          SizedBox(width: rs(10)),
          Expanded(child: right),
        ],
      ),
    );
  }
}

class StatPill extends StatelessWidget {
  final String icon;
  final String label;
  final String value;
  final bool green;
  const StatPill({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.green = false,
  });

  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(
        color: green ? colors.secondary : colors.surface,
        borderRadius: BorderRadius.circular(kSharp),
      ),
      child: Column(
        children: [
          AppIcon(
            icon,
            size: rs(14),
            color: green ? colors.onSecondary : colors.primary,
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              fontSize: rs(17),
              fontWeight: FontWeight.w800,
              color: green ? colors.onSecondary : colors.text,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: rs(10),
              color: green ? colors.onSecondary.withValues(alpha: 0.7) : colors.textFaint,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.4,
            ),
          ),
        ],
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  final String icon;
  final String label;
  final VoidCallback onTap;
  final bool destructive;
  final bool divider;
  final String? value; // shown in grey before the chevron
  const _MenuRow({
    required this.icon,
    required this.label,
    required this.onTap,
    this.destructive = false,
    this.divider = true,
    this.value,
  });

  _MenuRow withDivider(bool show) => _MenuRow(
    icon: icon,
    label: label,
    onTap: onTap,
    destructive: destructive,
    divider: show,
    value: value,
  );

  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    final colors = context.colors;
    return Tap(
      activeOpacity: 0.7,
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.symmetric(vertical: rs(15)),
        decoration: BoxDecoration(
          border: divider
              ? Border(bottom: BorderSide(color: colors.borderSoft))
              : null,
        ),
        child: Row(
          children: [
            SizedBox(
              width: rs(20),
              child: AppIcon(
                icon,
                size: rs(15),
                color: destructive ? colors.danger : colors.primary,
              ),
            ),
            SizedBox(width: rs(14)),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: rs(14),
                  color: destructive ? colors.danger : colors.text,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (value != null)
              Padding(
                padding: EdgeInsets.only(right: rs(6)),
                child: Text(
                  value!,
                  style: TextStyle(
                    fontSize: rs(13),
                    color: colors.textFaint,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            if (!destructive)
              AppIcon('chevron-forward', size: rs(14), color: colors.textFaint),
          ],
        ),
      ),
    );
  }
}

// ─── Sheets ───────────────────────────────────────────────────────────────

class _SheetHeader extends StatelessWidget {
  final String title;
  final String sub;
  const _SheetHeader(this.title, this.sub);
  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    final colors = context.colors;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: rs(20),
                  fontWeight: FontWeight.w800,
                  color: colors.text,
                ),
              ),
              SizedBox(height: rs(4)),
              Text(
                sub,
                style: TextStyle(fontSize: rs(13), color: colors.textFaint),
              ),
              SizedBox(height: rs(20)),
            ],
          ),
        ),
        Tap(
          onTap: () => Navigator.of(context).pop(),
          child: AppIcon('close', size: rs(22), color: colors.textFaint),
        ),
      ],
    );
  }
}

class _Field extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final bool obscure;
  final TextInputType? keyboard;
  final bool error;
  final double bottom;
  const _Field({
    required this.controller,
    required this.hint,
    this.obscure = false,
    this.keyboard,
    this.error = false,
    this.bottom = 12,
  });

  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    final colors = context.colors;
    return Container(
      margin: EdgeInsets.only(bottom: rs(bottom)),
      padding: EdgeInsets.symmetric(horizontal: rs(16), vertical: rs(2)),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(kSharp),
        border: error ? Border.all(color: colors.danger) : null,
      ),
      child: TextField(
        controller: controller,
        obscureText: obscure,
        keyboardType: keyboard,
        autocorrect: false,
        enableSuggestions: !obscure,
        textCapitalization: TextCapitalization.none,
        style: TextStyle(fontSize: rs(15), color: colors.text),
        decoration: InputDecoration(
          border: InputBorder.none,
          hintText: hint,
          hintStyle: TextStyle(color: colors.textFaint),
        ),
      ),
    );
  }
}

class _SubmitButton extends StatelessWidget {
  final String label;
  final bool enabled;
  final VoidCallback onTap;
  const _SubmitButton({
    required this.label,
    required this.enabled,
    required this.onTap,
  });
  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    final colors = context.colors;
    return Tap(
      activeOpacity: 0.85,
      onTap: enabled ? onTap : null,
      child: Container(
        padding: EdgeInsets.symmetric(vertical: rs(16)),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: enabled ? colors.primary : colors.border,
          borderRadius: BorderRadius.circular(kSharp),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: colors.onPrimary,
            fontWeight: FontWeight.w800,
            fontSize: rs(15),
          ),
        ),
      ),
    );
  }
}

String _authError(String code) => switch (code) {
  'email-already-in-use' => '이미 가입된 이메일입니다.',
  'invalid-email' => '이메일 형식이 올바르지 않습니다.',
  'user-not-found' => '존재하지 않는 계정입니다.',
  'wrong-password' => '비밀번호가 틀렸습니다.',
  'weak-password' => '비밀번호는 6자 이상이어야 합니다.',
  'too-many-requests' => '요청이 너무 많습니다. 잠시 후 다시 시도해주세요.',
  _ => '오류가 발생했습니다.',
};

class _LoginSheet extends StatefulWidget {
  final bool initialSignup;
  const _LoginSheet({required this.initialSignup});
  @override
  State<_LoginSheet> createState() => _LoginSheetState();
}

class _LoginSheetState extends State<_LoginSheet> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  late bool _signup = widget.initialSignup;
  bool _loading = false;
  String? _error;
  String? _message;

  @override
  void initState() {
    super.initState();
    void clear() => setState(() {
      _error = null;
      _message = null;
    });
    _email.addListener(clear);
    _password.addListener(clear);
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  String get _cleanEmail => _email.text.trim();
  String get _cleanPassword => _password.text.trim();
  bool get _valid =>
      _cleanEmail.contains('@') && _cleanPassword.length >= 6 && !_loading;

  Future<void> _submit() async {
    if (!_valid) return;
    setState(() {
      _loading = true;
      _error = null;
      _message = null;
    });
    try {
      final auth = FirebaseAuth.instance;
      if (_signup) {
        await auth.createUserWithEmailAndPassword(
          email: _cleanEmail,
          password: _cleanPassword,
        );
      } else {
        await auth.signInWithEmailAndPassword(
          email: _cleanEmail,
          password: _cleanPassword,
        );
      }
      if (mounted) Navigator.of(context).pop();
    } on FirebaseAuthException catch (e) {
      if (mounted) setState(() => _error = _authError(e.code));
    } catch (_) {
      if (mounted) setState(() => _error = _authError(''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _reset() async {
    if (_signup) return;
    if (_cleanEmail.isEmpty || !_cleanEmail.contains('@')) {
      setState(() {
        _message = null;
        _error = '비밀번호를 재설정할 이메일을 입력해주세요.';
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
      _message = null;
    });
    try {
      await requestPasswordReset(_cleanEmail);
      _password.clear();
      if (mounted)
        setState(() => _message = '비밀번호 재설정 이메일을 보냈습니다. 메일함을 확인해주세요.');
    } catch (_) {
      if (mounted) setState(() => _error = '오류가 발생했습니다.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    final colors = context.colors;
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          _SheetHeader(_signup ? '회원가입' : '로그인', '이메일과 비밀번호를 입력하세요'),
          _Field(
            controller: _email,
            hint: 'example@email.com',
            keyboard: TextInputType.emailAddress,
          ),
          _Field(controller: _password, hint: '••••••••', obscure: true),
          if (_error != null)
            Padding(
              padding: EdgeInsets.only(bottom: rs(8)),
              child: Text(
                _error!,
                textAlign: TextAlign.center,
                style: TextStyle(color: colors.danger, fontSize: rs(12)),
              ),
            ),
          if (_message != null)
            Padding(
              padding: EdgeInsets.only(bottom: rs(8)),
              child: Text(
                _message!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: colors.primary,
                  fontSize: rs(12),
                  height: 18 / 12,
                ),
              ),
            ),
          SizedBox(height: rs(4)),
          _SubmitButton(
            label: _loading
                ? '...'
                : _signup
                ? '회원가입하기'
                : '로그인하기',
            enabled: _valid,
            onTap: _submit,
          ),
          if (!_signup)
            Padding(
              padding: EdgeInsets.only(top: rs(14)),
              child: Center(
                child: Tap(
                  onTap: _loading ? null : _reset,
                  child: Text(
                    '비밀번호를 잊으셨나요?',
                    style: TextStyle(
                      fontSize: rs(13),
                      color: colors.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
          Padding(
            padding: EdgeInsets.only(top: rs(14)),
            child: Center(
              child: Tap(
                onTap: () => setState(() {
                  _signup = !_signup;
                  _error = null;
                  _message = null;
                }),
                child: Text(
                  _signup ? '이미 계정이 있어요 → 로그인' : '계정이 없어요 → 회원가입',
                  style: TextStyle(fontSize: rs(13), color: colors.textMuted),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EditProfileSheet extends StatefulWidget {
  final String currentName;
  const _EditProfileSheet({required this.currentName});
  @override
  State<_EditProfileSheet> createState() => _EditProfileSheetState();
}

class _EditProfileSheetState extends State<_EditProfileSheet> {
  late final _name = TextEditingController(text: widget.currentName)
    ..addListener(() => setState(() {}));
  bool _loading = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final user = FirebaseAuth.instance.currentUser;
    if (_name.text.trim().isEmpty || user == null) return;
    setState(() => _loading = true);
    try {
      await user.updateDisplayName(_name.text.trim());
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) showAlert(context, '오류', '프로필 업데이트에 실패했습니다.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    final colors = context.colors;
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const _SheetHeader('프로필 수정', '표시 이름을 변경하세요'),
          Padding(
            padding: EdgeInsets.only(bottom: rs(6)),
            child: Text(
              '이름',
              style: TextStyle(
                fontSize: rs(12),
                color: colors.textMuted,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          _Field(controller: _name, hint: '홍길동', bottom: 20),
          _SubmitButton(
            label: _loading ? '저장 중...' : '저장하기',
            enabled: _name.text.trim().isNotEmpty,
            onTap: _save,
          ),
        ],
      ),
    );
  }
}

class _ChangePasswordSheet extends StatefulWidget {
  const _ChangePasswordSheet();
  @override
  State<_ChangePasswordSheet> createState() => _ChangePasswordSheetState();
}

class _ChangePasswordSheetState extends State<_ChangePasswordSheet> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    for (final c in [_current, _next, _confirm]) {
      c.addListener(() => setState(() => _error = null));
    }
  }

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  bool get _valid =>
      _current.text.length >= 6 &&
      _next.text.length >= 6 &&
      _next.text == _confirm.text;

  Future<void> _save() async {
    final user = FirebaseAuth.instance.currentUser;
    if (!_valid || user?.email == null) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final cred = EmailAuthProvider.credential(
        email: user!.email!,
        password: _current.text,
      );
      await user.reauthenticateWithCredential(cred);
      await user.updatePassword(_next.text);
      if (!mounted) return;
      Navigator.of(context).pop();
      showAlert(context, '완료', '비밀번호가 변경되었습니다.');
    } on FirebaseAuthException catch (e) {
      if (mounted) {
        setState(
          () => _error = e.code == 'wrong-password'
              ? '현재 비밀번호가 틀렸습니다.'
              : '오류가 발생했습니다.',
        );
      }
    } catch (_) {
      if (mounted) setState(() => _error = '오류가 발생했습니다.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    final colors = context.colors;
    final mismatch = _confirm.text.isNotEmpty && _next.text != _confirm.text;
    Widget label(String t) => Padding(
      padding: EdgeInsets.only(bottom: rs(6)),
      child: Text(
        t,
        style: TextStyle(
          fontSize: rs(12),
          color: colors.textMuted,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const _SheetHeader('비밀번호 변경', '현재 비밀번호를 먼저 입력하세요'),
          label('현재 비밀번호'),
          _Field(controller: _current, hint: '••••••••', obscure: true),
          label('새 비밀번호'),
          _Field(controller: _next, hint: '••••••••', obscure: true),
          label('새 비밀번호 확인'),
          _Field(
            controller: _confirm,
            hint: '••••••••',
            obscure: true,
            error: mismatch,
          ),
          if (mismatch)
            Padding(
              padding: EdgeInsets.only(bottom: rs(8)),
              child: Text(
                '비밀번호가 일치하지 않습니다.',
                style: TextStyle(color: colors.danger, fontSize: rs(12)),
              ),
            ),
          if (_error != null)
            Padding(
              padding: EdgeInsets.only(bottom: rs(8)),
              child: Text(
                _error!,
                style: TextStyle(color: colors.danger, fontSize: rs(12)),
              ),
            ),
          SizedBox(height: rs(4)),
          _SubmitButton(
            label: _loading ? '변경 중...' : '변경하기',
            enabled: _valid,
            onTap: _save,
          ),
        ],
      ),
    );
  }
}

class _NotificationsSheet extends StatefulWidget {
  const _NotificationsSheet();
  @override
  State<_NotificationsSheet> createState() => _NotificationsSheetState();
}

class _NotificationsSheetState extends State<_NotificationsSheet> {
  // Same as RN: UI-only toggles (not persisted, no notifications scheduled yet).
  bool _daily = true, _streak = true, _review = false;

  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    final colors = context.colors;
    final rows = [
      (
        '매일 공부 알림',
        '매일 오전 9시에 알려드려요',
        _daily,
        (bool v) => setState(() => _daily = v),
      ),
      (
        '연속 기록 알림',
        '스트릭이 끊길 것 같으면 알려드려요',
        _streak,
        (bool v) => setState(() => _streak = v),
      ),
      (
        '복습 노트 알림',
        '미작성 노트가 있으면 알려드려요',
        _review,
        (bool v) => setState(() => _review = v),
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const _SheetHeader('알림 설정', '받고 싶은 알림을 선택하세요'),
        SizedBox(height: rs(4)),
        for (var i = 0; i < rows.length; i++)
          Container(
            padding: EdgeInsets.symmetric(vertical: rs(14)),
            decoration: BoxDecoration(
              border: i < rows.length - 1
                  ? Border(bottom: BorderSide(color: colors.borderSoft))
                  : null,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        rows[i].$1,
                        style: TextStyle(
                          fontSize: rs(14),
                          fontWeight: FontWeight.w700,
                          color: colors.text,
                        ),
                      ),
                      SizedBox(height: rs(2)),
                      Text(
                        rows[i].$2,
                        style: TextStyle(
                          fontSize: rs(12),
                          color: colors.textFaint,
                        ),
                      ),
                    ],
                  ),
                ),
                Switch.adaptive(
                  value: rows[i].$3,
                  onChanged: rows[i].$4,
                  activeTrackColor: colors.primary,
                  inactiveTrackColor: colors.border,
                  thumbColor: const WidgetStatePropertyAll(Colors.white),
                  trackOutlineColor: const WidgetStatePropertyAll(
                    Colors.transparent,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _ThemeSheet extends StatelessWidget {
  const _ThemeSheet();

  @override
  Widget build(BuildContext context) {
    final rs = Rs.of(context);
    final ctl = context.watch<ThemeController>();
    final colors = ctl.colors;
    const modes = [
      (ThemeModePref.time, '시간', 'time-outline'),
      (ThemeModePref.light, '라이트', 'sunny-outline'),
      (ThemeModePref.dark, '다크', 'moon-outline'),
      (ThemeModePref.system, '시스템', 'phone-portrait-outline'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const _SheetHeader('화면 모드', '시간에 따라 바뀌는 하늘, 또는 밝은 화면과 어두운 화면'),
        Flexible(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: EdgeInsets.all(rs(4)),
                  margin: EdgeInsets.only(bottom: rs(24)),
                  decoration: BoxDecoration(
                    color: colors.surface,
                    borderRadius: BorderRadius.circular(kSharp),
                  ),
                  child: Row(
                    children: [
                      for (final m in modes)
                        Expanded(
                          child: Tap(
                            activeOpacity: 0.85,
                            onTap: () => ctl.setThemeMode(m.$1),
                            child: Container(
                              padding: EdgeInsets.symmetric(vertical: rs(10)),
                              decoration: BoxDecoration(
                                color: ctl.themeMode == m.$1
                                    ? colors.bg
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(rs(11)),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  AppIcon(
                                    m.$3,
                                    size: rs(14),
                                    color: ctl.themeMode == m.$1
                                        ? colors.primary
                                        : colors.textFaint,
                                  ),
                                  SizedBox(width: rs(6)),
                                  Text(
                                    m.$2,
                                    style: TextStyle(
                                      fontSize: rs(13),
                                      fontWeight: FontWeight.w700,
                                      color: ctl.themeMode == m.$1
                                          ? colors.text
                                          : colors.textFaint,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
