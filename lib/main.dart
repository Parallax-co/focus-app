import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'app_info.dart';
import 'firebase_options.dart';
import 'router.dart';
import 'services/active_session.dart';
import 'services/onboarding.dart';
import 'services/user_profile.dart';
import 'state/theme_controller.dart';
import 'widgets/splash_overlay.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await _initFirebase();

  // Keep users/{uid} email + displayName in sync (watchAuthAndSyncProfile).
  watchAuthAndSyncProfile().listen((_) {});

  // ResumeFocusSession: if a focus session was running when the app closed,
  // open straight into it.
  final active = await readActiveSession();
  var initial = '/';
  if (active != null) {
    if (active.isValid) {
      initial = '/focus';
    } else {
      await clearActiveSession();
    }
  }

  // First launch: show the onboarding (after the splash) instead of home.
  if (initial == '/' && !await hasSeenOnboarding()) {
    initial = '/onboarding';
  }

  runApp(MonotaskApp(initialLocation: initial));
}

/// On Android the google-services plugin already creates the [DEFAULT] app
/// natively, so a second initializeApp can throw `duplicate-app`. Reuse the
/// existing app in that case instead of crashing on the splash screen.
Future<void> _initFirebase() async {
  if (Firebase.apps.isNotEmpty) return;
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } on FirebaseException catch (e) {
    if (e.code != 'duplicate-app') rethrow;
    Firebase.app();
  }
}

class MonotaskApp extends StatefulWidget {
  final String initialLocation;
  const MonotaskApp({super.key, required this.initialLocation});

  @override
  State<MonotaskApp> createState() => _MonotaskAppState();
}

class _MonotaskAppState extends State<MonotaskApp> {
  late final router = buildRouter(widget.initialLocation);
  bool _splashDone = false;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ThemeController()),
        StreamProvider<User?>(
          create: (_) => FirebaseAuth.instance.authStateChanges(),
          initialData: FirebaseAuth.instance.currentUser,
        ),
      ],
      child: Builder(
        builder: (context) {
          final theme = context.watch<ThemeController>();
          final colors = theme.colors;
          return AnnotatedRegion<SystemUiOverlayStyle>(
            value: theme.isDark
                ? SystemUiOverlayStyle.light
                : SystemUiOverlayStyle.dark,
            child: MaterialApp.router(
              title: appName,
              debugShowCheckedModeBanner: false,
              routerConfig: router,
              locale: const Locale('ko', 'KR'),
              supportedLocales: const [Locale('ko', 'KR'), Locale('en')],
              localizationsDelegates: const [
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              theme: ThemeData(
                brightness: theme.resolvedMode,
                scaffoldBackgroundColor: colors.bg,
                colorScheme: ColorScheme.fromSeed(
                  seedColor: colors.primary,
                  brightness: theme.resolvedMode,
                  primary: colors.primary,
                  surface: colors.bg,
                ),
                textSelectionTheme: TextSelectionThemeData(
                  cursorColor: colors.primary,
                ),
                splashFactory: NoSplash.splashFactory,
                highlightColor: Colors.transparent,
              ),
              builder: (context, child) => Stack(
                children: [
                  child ?? const SizedBox.shrink(),
                  if (!_splashDone)
                    SplashOverlay(
                      onDone: () => setState(() => _splashDone = true),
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
