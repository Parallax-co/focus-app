import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'screens/camera_screen.dart';
import 'screens/focus_screen.dart';
import 'screens/friend_profile_screen.dart';
import 'screens/friends_screen.dart';
import 'screens/ghost_screen.dart';
import 'screens/history_screen.dart';
import 'screens/home_screen.dart';
import 'screens/onboarding_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/quiz_screen.dart';
import 'screens/replay_screen.dart';
import 'screens/stats_screen.dart';
import 'screens/study_end_screen.dart';
import 'screens/summary_screen.dart';
import 'widgets/app_shell.dart';
import 'widgets/motion.dart';

final rootNavigatorKey = GlobalKey<NavigatorState>();

/// Bumped every time the visible location changes, so tab screens can reload
/// their data the way RN's useFocusEffect did.
final routeFocus = ValueNotifier<String>('/');

GoRouter buildRouter(String initialLocation) {
  final router = GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: initialLocation,
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => AppShell(shell: shell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/',
                builder: (_, _) => const HomeScreen(),
                routes: [
                  GoRoute(
                    path: 'summary',
                    pageBuilder: (_, s) => fadeRisePage(
                      s,
                      SummaryScreen(args: s.extra as SummaryArgs),
                    ),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/history',
                builder: (_, _) => const HistoryScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/friends',
                builder: (_, _) => const FriendsScreen(),
                routes: [
                  GoRoute(
                    path: 'profile/:uid',
                    pageBuilder: (_, s) => fadeRisePage(
                      s,
                      FriendProfileScreen(uid: s.pathParameters['uid']!),
                    ),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/stats', builder: (_, _) => const StatsScreen()),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/profile',
                builder: (_, _) => const ProfileScreen(),
              ),
            ],
          ),
        ],
      ),
      // Full-screen routes without the tab bar.
      GoRoute(
        path: '/focus',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (_, s) =>
            fadeRisePage(s, FocusScreen(args: s.extra as FocusArgs?)),
      ),
      GoRoute(
        path: '/study-end',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (_, s) =>
            fadeRisePage(s, StudyEndScreen(args: s.extra as StudyEndArgs)),
      ),
      GoRoute(
        path: '/onboarding',
        parentNavigatorKey: rootNavigatorKey,
        builder: (_, _) => const OnboardingScreen(),
      ),
      GoRoute(
        path: '/camera',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (_, s) => fadeRisePage(
          s,
          CameraScreen(existing: (s.extra as List<String>?) ?? const []),
        ),
      ),
      GoRoute(
        path: '/ghost',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (_, s) => fadeRisePage(s, const GhostScreen()),
      ),
      GoRoute(
        path: '/replay',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (_, s) => fadeRisePage(s, const ReplayScreen()),
      ),
      GoRoute(
        path: '/quiz',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (_, s) =>
            fadeRisePage(s, QuizScreen(args: s.extra as QuizArgs)),
      ),
    ],
  );
  void sync() {
    routeFocus.value = router.routerDelegate.currentConfiguration.uri.path;
  }

  router.routerDelegate.addListener(sync);
  return router;
}

/// Mixin for tab screens: calls [onRouteFocused] whenever [focusPath] becomes
/// the visible location (initial load included).
mixin RouteFocusReload<T extends StatefulWidget> on State<T> {
  String get focusPath;
  void onRouteFocused();
  String? _last;

  @override
  void initState() {
    super.initState();
    routeFocus.addListener(_check);
    WidgetsBinding.instance.addPostFrameCallback((_) => _check(force: true));
  }

  void _check({bool force = false}) {
    final now = routeFocus.value;
    final visible = now == focusPath;
    if (visible && (force || _last != now)) {
      if (mounted) onRouteFocused();
    }
    _last = now;
  }

  @override
  void dispose() {
    routeFocus.removeListener(_check);
    super.dispose();
  }
}
