# Monotask (Flutter)

Flutter port of the React Native / Expo app in `~/Desktop/focus-app 2`.
Same screens, same Firebase project (`monotask-e0e25`), same Firestore data
layout, so existing accounts, sessions, quiz attempts, friends and the
leaderboard all carry over.

## Run

```bash
flutter pub get
flutter run -d chrome        # web works out of the box
```

### One-time setup for iOS / Android

The native apps need to be registered with Firebase once:

```bash
dart pub global activate flutterfire_cli
flutterfire configure --project=monotask-e0e25
```

That rewrites `lib/firebase_options.dart` with Android + iOS options.
(Android `applicationId` is `com.youcantguardme.focusapp`, the same as the Expo app.)

### Docker server (`server/`) — 새 서버

Vercel 대신 쓸 Docker 서버가 [`server/`](server/README.md)에 있습니다
(gateway / ai / auth / redis 컨테이너). 실행 방법, 키 설정, 앱 연결, 다음 할 일은
**[server/README.md](server/README.md)** 를 보세요.

```bash
cd server && copy .env.example .env && docker compose up -d --build
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8080   # 에뮬레이터에서 로컬 서버 사용
```

### Server routes (Vercel, in the RN repo's `api/` folder — 현재 앱 기본값)

| Route | Used for |
| --- | --- |
| `/api/generate-quiz` | OX quiz (unchanged) |
| `/api/request-password-reset` | "비밀번호를 잊으셨나요?" (unchanged) |
| `/api/summarize` | **new** — AI study summary. Replaces the OpenAI call the RN app made from the client with a hard-coded key. Needs `OPENAI_API_KEY` on Vercel (already set for the quiz route). |

Point at another deployment with `--dart-define=API_BASE_URL=https://...`.

## Structure

```
lib/
  main.dart               Firebase init, providers, splash, resume-session
  router.dart             go_router: 5-tab shell + full-screen routes
  theme/themes.dart       8 themes × light/dark (1:1 with constants/themes.ts)
  state/theme_controller  ThemeContext equivalent (saved to users/{uid})
  services/               storage, friends, leaderboard, quiz, ai summary, photos, active session
  widgets/                AppIcon (same SVG icons), tab bar, sheets, wheel picker, splash
  screens/                home, focus, study_end, camera, summary, quiz,
                          history, stats, profile, friends, friend_profile
```

## Differences from the RN app (intentional)

- AI summary goes through `/api/summarize` instead of embedding the OpenAI key.
- The 공개/비공개 choice on a note is now saved (`isPublic`), so friends can see public notes.
- Home stats refresh whenever you return to the home tab.
- History opens the photo you tapped (RN always showed the first one).
- Timer-complete sound is bundled (`assets/sound/timer-done.wav`); the RN
  `assets/sound/timer-done.mp3` it referenced isn't in the repo.
