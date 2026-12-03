// Bottom tab bar: 홈 · 기록 · ▶ (start focus) · 친구 · 통계.
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../state/theme_controller.dart';
import '../screens/home_screen.dart';
import 'common.dart';

/// Screens inside the shell can hide the tab bar (summary does while loading).
final hideTabBar = ValueNotifier<bool>(false);

/// One tab in the bottom bar.
class _TabInfo {
  final String label;

  /// The icon when this tab is selected.
  final IconData activeIcon;
  final IconData icon;

  /// Which screen stack (branch) in the router this tab opens.
  final int branchIndex;

  const _TabInfo({
    required this.label,
    required this.activeIcon,
    required this.icon,
    required this.branchIndex,
  });
}

class AppShell extends StatelessWidget {
  final StatefulNavigationShell shell;
  const AppShell({super.key, required this.shell});

  // 프로필 isn't a tab any more: it opens from the avatar on home. Its branch
  // (index 4) still exists so the profile keeps its own navigation stack.
  static const _tabs = [
    _TabInfo(
      label: '홈',
      activeIcon: Icons.home_rounded,
      icon: Icons.home_outlined,
      branchIndex: 0,
    ),
    _TabInfo(
      label: '기록',
      activeIcon: Icons.history_rounded,
      icon: Icons.history_rounded,
      branchIndex: 1,
    ),
    null, // centre ▶: start a focus session
    _TabInfo(
      label: '친구',
      activeIcon: Icons.group_rounded,
      icon: Icons.group_outlined,
      branchIndex: 2,
    ),
    _TabInfo(
      label: '통계',
      activeIcon: Icons.bar_chart_rounded,
      icon: Icons.bar_chart_rounded,
      branchIndex: 3,
    ),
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
                  for (final tab in _tabs)
                    Expanded(
                      child: tab == null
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
                              label: tab.label,
                              icon: shell.currentIndex == tab.branchIndex
                                  ? tab.activeIcon
                                  : tab.icon,
                              active: shell.currentIndex == tab.branchIndex,
                              // Tapping the tab you're already on goes back
                              // to that tab's first screen.
                              onTap: () => shell.goBranch(
                                tab.branchIndex,
                                initialLocation:
                                    tab.branchIndex == shell.currentIndex,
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
    final labelColor = active ? colors.text : colors.textFaint;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 25, color: labelColor),
          const SizedBox(height: 3),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: active ? FontWeight.w800 : FontWeight.w600,
              color: labelColor,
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
      final progress = Curves.easeOutCubic.transform(_c.value);
      return Opacity(
        opacity: 0.35 + 0.65 * progress,
        child: Transform.translate(
          offset: Offset(0, 10 * (1 - progress)),
          child: child,
        ),
      );
    },
  );
}
