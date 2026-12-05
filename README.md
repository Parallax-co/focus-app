# Orbit

**한 번에 하나만, 깊게 집중해요.** 집중 → 정리 → 확인, 세 단계로 공부하는 Flutter 앱입니다.

| 단계 | 기능 |
|---|---|
| **집중** | 집중 준비(과목·목표) → 타이머/스톱워치, 전면 카메라 **타임랩스**(최대 15초, 얼굴 모자이크 선택) |
| **정리** | 노트 + 사진 → **AI 요약** |
| **확인** | 노트·요약으로 만든 **AI 객관식 퀴즈** (쉬움/보통/어려움, 문제당 제한 시간) |
| 그 밖에 | 기록·통계(공부 캘린더, 하루 기록), 고스트 모드(과거의 나와 경쟁), 스터디 리플레이, 친구·랭킹, 하루 목표, 라이트/다크 |

---

## 전체 구조

```
                 ┌──────────────────────────────┐
                 │        Flutter 앱 (lib/)       │
                 └───────┬──────────────┬───────┘
     로그인·DB 직접 읽고 씀 │              │ AI 요약·퀴즈, 비밀번호 재설정
                         ▼              ▼  (로그인 토큰 붙여서 POST)
        ┌──────────────────────┐   ┌──────────────────────────────────────┐
        │ Firebase monotask-e0e25 │   │ API 서버                               │
        │  · Auth (로그인)         │   │  지금 앱 기본값: Vercel                  │
        │  · Firestore (DB)       │   │    https://monotask-lock-in.vercel.app │
        └──────────────────────┘   │  새로 만드는 중: Docker → server/         │
                                   └──────────────────┬───────────────────┘
                                                      ▼
                                                   OpenAI
```
- **AI 키는 앱에 없습니다.** 앱은 API 서버만 부르고, OpenAI 키는 서버 환경변수에만 있습니다.
- API 서버는 **Vercel → Docker(`server/`)로 옮기는 중**입니다. 앱 코드는 그대로 두고 실행할 때 주소만 바꿔서 씁니다.

---

## 앱 실행하기

### 준비물
- **Flutter stable 최신** (3.50 이상, Dart 3.12 이상) — `flutter --version`
- 웹: Chrome
- Android: Android SDK **36**, 에뮬레이터 또는 개발자 모드 폰 (NDK·CMake는 첫 빌드 때 필요하면 설치)
- iOS: Mac + Xcode 필요 (Windows에서는 불가)

### 명령
```bash
flutter pub get

# 웹 (가장 간단)
flutter run -d chrome

# Android 에뮬레이터 / 폰
flutter devices
flutter run -d <기기ID> --android-skip-build-dependency-validation
```
- `--android-skip-build-dependency-validation`: 프로젝트의 Gradle(9.1.0)이 최신 Flutter가 요구하는 9.3.1보다 낮아서 붙입니다. Gradle 버전을 올리면 빼도 됩니다.
- 실행 중 `r` 핫 리로드 · `R` 핫 리스타트 · `q` 종료. VS Code(Flutter 확장)에서는 저장하면 바로 반영됩니다.

### API 서버 바꾸기
`lib/services/config.dart`의 `API_BASE_URL` 을 실행 옵션으로 덮어씁니다.
```bash
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8080              # 에뮬레이터 → 이 PC의 Docker 서버
flutter run -d chrome --dart-define=API_BASE_URL=http://localhost:8080   # 웹 → 이 PC의 Docker 서버
```
(http 주소는 Android **디버그 빌드에서만** 허용됩니다 — `android/app/src/debug/AndroidManifest.xml`)

---

## 서버 (Docker)

**→ [server/README.md](server/README.md)** 에 실행·키 설정·API 명세·다음 할 일이 모두 있습니다.

```bash
cd server
copy .env.example .env          # 키 채우기 (없으면 AI_MOCK=true 로 테스트)
docker compose up -d --build    # gateway(8080) / ai / auth / redis
```

---

## 코드 구조

```
lib/
├─ main.dart, router.dart     앱 시작(Firebase 초기화, 스플래시), 화면 경로(go_router)
├─ screens/                   화면
│   ├─ home, history, friends, stats, profile        하단 탭 (가운데 ▶ = 집중 시작)
│   ├─ focus_setup → focus → study_end → summary     공부 한 번의 흐름
│   ├─ quiz, camera, day, ghost, replay, history_stats, friend_profile
│   └─ onboarding                                    첫 실행 안내
├─ services/                  화면 밖 로직
│   ├─ config.dart            API 서버 주소, 로그인 토큰 헤더
│   ├─ ai_summary.dart        POST /api/summarize
│   ├─ quiz_api.dart          POST /api/generate-quiz (4지선다)
│   ├─ password_reset.dart    POST /api/request-password-reset
│   ├─ storage.dart           Firestore: 세션, 퀴즈 기록
│   ├─ friends, leaderboard, user_profile, stats, insights(고스트·리플레이 계산)
│   ├─ timelapse.dart         타임랩스 녹화·인코딩 (Android: TimelapseEncoder.kt)
│   └─ photo, active_session(앱 꺼져도 세션 복구), onboarding
├─ widgets/                   공용 UI (탭바, 캘린더, 타임랩스, 모션 등)
├─ theme/themes.dart          Orbit 블루 + 문 옐로, 라이트/다크
└─ state/theme_controller     화면 모드 설정 (users/{uid} 에 저장)
server/                       Docker API 서버 (위 참고)
```

### Firestore
```
users/{uid}                  프로필, 화면 모드, 하루 목표
  ├─ sessions/{id}           공부 세션 (시간, 과목, 노트, aiSummary, photoUris, isPublic, 학습 목표)
  ├─ quizAttempts/{id}       퀴즈 기록 (점수, 문제, 고른 답, 난이도)
  └─ friends/{uid}           친구
leaderboard/{uid}            랭킹
```

---

## 협업 규칙 (브랜치)

| 브랜치 | 용도 |
|---|---|
| `main` | 팀 공용. **직접 push 금지**, PR로만 merge |
| `Altrofast` | 내 작업 브랜치 (AI 정리 + 서버/DB 담당). 수시로 push 해서 백업 |
| `redesign/orbit-v2` | 팀원의 Orbit 리디자인 (Altrofast 에 반영됨) |

```bash
git switch Altrofast
git pull                                   # 내 브랜치 최신화
git pull origin main                       # 팀원이 main 에 올린 것 받기 (필요할 때)
git add . && git commit -m "작업 내용"
git push                                   # GitHub Altrofast 로 백업
gh pr create --base main --head Altrofast  # 팀원 OK 받을 때
```

---

## 알아둘 것
- 패키지 이름은 아직 `monotask`, Android `applicationId` 는 `com.youcantguardme.focusapp` (예전 앱과 같은 Firebase 계정·데이터를 이어 쓰기 위해 유지). 화면에 보이는 앱 이름은 **Orbit**.
- **타임랩스는 폰 안에만** 저장됩니다 (서버 업로드 없음). 원본 영상은 90초 조각으로 녹화 즉시 프레임만 남기고 삭제, **소리는 녹음하지 않음**.
- 사진은 Firestore 세션 문서 안에 **base64** 로 들어갑니다 (문서당 1MB 제한) → Storage 로 옮기는 게 다음 과제 ([server/README.md](server/README.md) 할 일 목록).
- 이 앱은 React Native/Expo 앱(`focus-app 2`)을 Flutter 로 옮긴 것이라 일부 파일 주석에 `app/xxx.tsx` 같은 예전 파일 이름이 남아 있습니다.
