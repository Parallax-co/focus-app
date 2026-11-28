// Bottom tab bar from app/_layout.tsx (홈 · 기록 · 친구 · 통계 · 프로필).
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../state/theme_controller.dart';
import 'app_icon.dart';
import 'starry_background.dart';

/// Screens inside the shell can hide the tab bar (summary does while loading).
final hideTabBar = ValueNotifier<bool>(false);

class AppShell extends StatelessWidget {
  final StatefulNavigationShell shell;
  const AppShell({super.key, required this.shell});

  static const _tabs = [
    ('홈', 'home'),
    ('기록', 'history'),
    ('친구', 'people'),
    ('통계', 'stats'),
    ('프로필', 'user'),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ThemeController>();
    final colors = theme.colors;
    final dark = theme.isDark;
    final bg = dark ? colors.bg : colors.primary;
    final active = dark ? colors.primary : colors.onPrimary;
    final inactive = dark
        ? colors.textFaint
        : const Color.fromRGBO(255, 255, 255, 0.55);
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return NightSky(
      child: Scaffold(
        backgroundColor: colors.pageBg,
        body: _TabFade(index: shell.currentIndex, child: shell),
        bottomNavigationBar: ValueListenableBuilder<bool>(
          valueListenable: hideTabBar,
          builder: (context, hidden, _) {
            if (hidden) return const SizedBox.shrink();
            return Container(
              decoration: BoxDecoration(
                color: bg,
                border: Border(
                  top: BorderSide(
                    color: dark
                        ? const Color.fromRGBO(255, 255, 255, 0.08)
                        : colors.primaryDark,
                  ),
                ),
              ),
              padding: EdgeInsets.only(top: 6, bottom: 6 + bottomInset),
              child: SizedBox(
                height: 62,
                child: Row(
                  children: [
                    for (var i = 0; i < _tabs.length; i++)
                      Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => shell.goBranch(
                            i,
                            initialLocation: i == shell.currentIndex,
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              AppIcon(
                                _tabs[i].$2,
                                size: 25,
                                color: i == shell.currentIndex
                                    ? active
                                    : inactive,
                              ),
                              const SizedBox(height: 3),
                              Text(
                                _tabs[i].$1,
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: i == shell.currentIndex
                                      ? active
                                      : inactive,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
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
