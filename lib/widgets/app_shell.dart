// Bottom tab bar: 홈 · 기록 · ▶ (start focus) · 친구 · 통계.
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../state/theme_controller.dart';
import '../screens/home_screen.dart';
import 'common.dart';

/// Screens inside the shell can hide the tab bar (summary does while loading).
final hideTabBar = ValueNotifier<bool>(false);

class AppShell extends StatelessWidget {
  final StatefulNavigationShell shell;
  const AppShell({super.key, required this.shell});

  // 프로필 isn't a tab any more: it opens from the avatar on home. Its branch
  // (index 4) still exists so the profile keeps its own navigation stack.
  static const _tabs = [
    ('홈', Icons.home_rounded, Icons.home_outlined, 0),
    ('기록', Icons.history_rounded, Icons.history_rounded, 1),
    null, // centre ▶: start a focus session
    ('친구', Icons.group_rounded, Icons.group_outlined, 2),
    ('통계', Icons.bar_chart_rounded, Icons.bar_chart_rounded, 3),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ThemeController>();
    final colors = theme.colors;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return Scaffold(
      backgroundColor: colors.bg,
      body: _TabFade(index: shell.currentIndex, child: shell),
      bottomNavigationBar: ValueListenableBuilder<bool>(
        valueListenable: hideTabBar,
        builder: (context, hidden, _) {
          if (hidden) return const SizedBox.shrink();
          return Container(
            decoration: BoxDecoration(
              color: colors.bg,
              border: Border(top: BorderSide(color: colors.border)),
            ),
            padding: EdgeInsets.only(top: 8, bottom: 8 + bottomInset),
            child: SizedBox(
              height: 60,
              child: Row(
                children: [
                  for (final t in _tabs)
                    Expanded(
                      child: t == null
                          ? Center(
                              child: Tap(
                                onTap: () => startFocusFlow(context),
                                child: Container(
                                  width: 56,
                                  height: 56,
                                  decoration: BoxDecoration(
                                    color: colors.primary,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    Icons.play_arrow_rounded,
                                    size: 32,
                                    color: colors.onPrimary,
                                  ),
                                ),
                              ),
                            )
                          : _TabItem(
                              label: t.$1,
                              icon: shell.currentIndex == t.$4 ? t.$2 : t.$3,
                              active: shell.currentIndex == t.$4,
                              onTap: () => shell.goBranch(
                                t.$4,
                                initialLocation: t.$4 == shell.currentIndex,
                              ),
                            ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _TabItem extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool active;
  final VoidCallback onTap;
  const _TabItem({
    required this.label,
    required this.icon,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final c = active ? colors.text : colors.textFaint;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 25, color: c),
          const SizedBox(height: 3),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: active ? FontWeight.w800 : FontWeight.w600,
              color: c,
            ),
          ),
        ],
      ),
    );
  }
}

/// Replays a quick fade + rise whenever the selected tab changes. The shell
/// itself is never rebuilt with a new key, so each tab keeps its state.
class _TabFade extends StatefulWidget {
  final int index;
  final Widget child;
  const _TabFade({required this.index, required this.child});
  @override
  State<_TabFade> createState() => _TabFadeState();
}

class _TabFadeState extends State<_TabFade>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
    value: 1,
  );

  @override
  void didUpdateWidget(_TabFade old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index &&
        !(MediaQuery.maybeDisableAnimationsOf(context) ?? false)) {
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    child: widget.child,
    builder: (_, child) {
      final t = Curves.easeOutCubic.transform(_c.value);
      return Opacity(
        opacity: 0.35 + 0.65 * t,
        child: Transform.translate(
          offset: Offset(0, 10 * (1 - t)),
          child: child,
        ),
      );
    },
  );
}
