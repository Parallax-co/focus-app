# Orbit Server (Docker)

Orbit 앱의 API 서버입니다. 예전 Vercel `/api` 라우트를 대신합니다.
**서버 한 대에서, 기능별로 컨테이너를 나눠서** 돌립니다.

```
              ┌──────────────────────── Docker (orbit) ────────────────────────┐
 Flutter 앱 ──▶│ gateway (Caddy) :8080 ──┬─▶ ai    /api/summarize               │──▶ OpenAI
              │  밖으로 열린 건 이것 하나   │        /api/generate-quiz           │
              │                          ├─▶ auth  /api/request-password-reset │──▶ Firebase Admin, Resend
              │                          └── redis 하루 사용량 카운터 (내부 전용)  │
              └────────────────────────────────────────────────────────────────┘
 로그인·DB는 그대로 Firebase(Auth, Firestore)를 씁니다. 이 서버는 로그인 토큰만 확인합니다.
```

| 컨테이너 | 하는 일 | 필요한 키 |
|---|---|---|
| `gateway` | 요청을 받아 경로별로 서비스에 넘김. 나중에 도메인 넣으면 HTTPS 자동 | 없음 |
| `ai` | AI 요약, 4지선다 퀴즈 10문제 | `OPENAI_API_KEY` (없으면 `AI_MOCK=true`로 테스트) |
| `auth` | 비밀번호 재설정 메일 | Firebase 서비스 계정 키, `RESEND_API_KEY` |
| `redis` | 사용자별 하루 한도 (요약 40회, 퀴즈 40회) | 없음 |

---

## 1. 처음 실행하기 (기능반 PC 등 새 컴퓨터)

### 준비물
- **Docker Desktop**: https://www.docker.com/products/docker-desktop/ (Windows는 WSL2 필요, 설치 중 안내가 나옴)
- **Git**

### 실행
```powershell
# 1) 코드 받기 (내 브랜치)
git clone -b Altrofast https://github.com/Parallax-co/focus-app.git
cd focus-app/server

# 2) 설정 파일 만들기
copy .env.example .env        # macOS/Linux: cp .env.example .env
#    → .env 를 열어서 값 채우기 (아래 "2. 키 설정" 참고)
#    키가 아직 없으면 AI_MOCK=true 로만 바꿔도 테스트 가능

# 3) 서버 켜기 (처음엔 이미지 빌드로 1~3분)
docker compose up -d --build

# 4) 확인
docker compose ps             # 4개 모두 Up / healthy 면 성공
curl http://localhost:8080/health/ai
```
브라우저에서 http://localhost:8080/health 를 열어 `{"ok":true,...}` 가 보이면 됩니다.

---

## 2. 키 설정 (`server/.env`)

`.env`와 `secrets/` 안의 파일은 **git에 올라가지 않습니다.** 새 PC마다 직접 넣어야 합니다.

| 항목 | 어디서 받나 | 넣는 곳 |
|---|---|---|
| OpenAI 키 | https://platform.openai.com/api-keys | `.env` 의 `OPENAI_API_KEY=` 그리고 `AI_MOCK=false` |
| Firebase 서비스 계정 키 | Firebase 콘솔 → 프로젝트 설정 → 서비스 계정 → **새 비공개 키 생성** | `server/secrets/firebase-service-account.json` 로 저장 |
| Resend 키 (메일) | https://resend.com/api-keys | `.env` 의 `RESEND_API_KEY=` |

키를 바꾼 뒤에는 `docker compose up -d` 를 다시 실행하면 적용됩니다.

> ⚠️ `DEV_SKIP_AUTH=true` 는 로그인 없이 AI를 쓸 수 있게 하는 **로컬 테스트 전용** 옵션입니다.
> 인터넷에 열린 서버에서 켜면 아무나 OpenAI 비용을 쓸 수 있으니 절대 켜지 마세요.

---

## 3. 앱을 이 서버에 연결하기

앱 코드는 그대로 두고, 실행할 때 서버 주소만 넘깁니다 (`lib/services/config.dart`의 `API_BASE_URL`).

| 어디서 실행? | 명령 |
|---|---|
| Android 에뮬레이터 | `flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8080` |
| 진짜 폰 (같은 Wi-Fi) | `flutter run --dart-define=API_BASE_URL=http://<PC의 IP>:8080` |
| Chrome (웹) | `flutter run -d chrome --dart-define=API_BASE_URL=http://localhost:8080` |

- `10.0.2.2` 는 에뮬레이터 안에서 "이 PC"를 가리키는 주소입니다.
- PC IP는 `ipconfig` 의 IPv4 주소. 진짜 폰이 안 붙으면 Windows 방화벽에서 **8080 포트 인바운드 허용**.
- http 연결은 **디버그 빌드에서만** 허용돼 있습니다 (`android/app/src/debug/AndroidManifest.xml`). 배포용 앱은 https 서버가 필요합니다.
- 최신 Flutter에서는 `--android-skip-build-dependency-validation` 도 붙여야 빌드됩니다 (Gradle 버전 검사).

---

## 4. 자주 쓰는 명령

```powershell
docker compose ps                     # 상태
docker compose logs -f ai             # ai 서비스 로그 실시간 (auth, gateway, redis 도 가능)
docker compose up -d --build          # 코드 고친 뒤 다시 빌드해서 반영
docker compose up -d --build ai       # ai 만 다시 빌드
docker compose restart auth           # 재시작
docker compose down                   # 끄기 (데이터 유지)
docker compose down -v                # 끄고 redis 카운터까지 삭제
docker compose exec redis redis-cli flushall   # 하루 한도 카운터 초기화
docker system prune                   # 안 쓰는 이미지 정리 (용량 확보)
```

### 빠른 테스트
```bash
curl http://localhost:8080/health/ai
curl http://localhost:8080/health/auth
# 로그인 토큰 없이 → 401 이 나와야 정상
curl -X POST http://localhost:8080/api/summarize -H "Content-Type: application/json" -d "{\"noteText\":\"광합성\"}"
```
로그인 없이 AI 응답까지 보고 싶으면 `.env` 에서 `DEV_SKIP_AUTH=true`, `AI_MOCK=true` 로 바꾸고 `docker compose up -d` (테스트 후 원래대로).

---

## 5. API 명세 (앱이 쓰는 그대로)

모든 요청: `Content-Type: application/json`, AI 라우트는 `Authorization: Bearer <Firebase ID 토큰>` 필요.
실패 시 응답은 항상 `{ "error": "사용자에게 보여줄 한국어 메시지" }`.

| 메서드/경로 | 요청 | 응답 |
|---|---|---|
| `POST /api/summarize` | `{ noteText, images: ["data:image/jpeg;base64,..."] }` (사진 최대 10장) | `{ summary }` |
| `POST /api/generate-quiz` | `{ noteText, aiSummary, subject, difficulty: "easy"\|"medium"\|"hard", type: "mcq" }` | `{ questions: [{ question, options[4], answerIndex, explanation }] }` |
| `POST /api/request-password-reset` | `{ email }` | `{ ok: true }` (계정이 없어도 같은 응답) |
| `GET /health`, `/health/ai`, `/health/auth` | | `{ ok: true, service }` |

| 상태 코드 | 의미 | 앱 표시 |
|---|---|---|
| 400 | 입력이 비었거나 잘못됨 | 서버 메시지 |
| 401 | 로그인 없음/만료 | "로그인이 만료됐어요…" |
| 429 | 하루 한도 초과 | "오늘 AI 사용 한도를 모두 썼어요…" |
| 502/504 | OpenAI 오류/시간 초과(58초) | 서버 메시지 |
| 503 | 키 미설정, Redis 다운 | 서버 메시지 |

---

## 6. 코드 구조와 새 기능 추가하기

```
server/
├─ docker-compose.yml       컨테이너 구성 (여기에 서비스 추가)
├─ Dockerfile               모든 Node 서비스 공용 (SERVICE 인자로 구분)
├─ gateway/Caddyfile        경로 → 서비스 연결표
├─ .env.example             설정 항목 설명 (복사해서 .env)
├─ secrets/                 서비스 계정 키 (git 제외)
├─ common/src/              모든 서비스 공용
│   ├─ server.ts            Fastify 기본 설정, /health, 에러 → { error }
│   ├─ firebase.ts          requireUser(): 로그인 토큰 확인 → uid
│   ├─ rate-limit.ts        rateLimit(): Redis 하루 한도
│   └─ env.ts, errors.ts
└─ services/
    ├─ ai/src/
    │   ├─ prompts.ts       ★ AI 프롬프트 전부 여기 (품질 조정은 이 파일)
    │   ├─ openai.ts        OpenAI 호출, 타임아웃, 에러 처리
    │   ├─ mock.ts          AI_MOCK=true 일 때 가짜 응답
    │   └─ routes/          summarize.ts, quiz.ts
    └─ auth/src/routes/     password-reset.ts
```

### 기존 서비스에 라우트 추가 (예: ai 에 `/api/study-plan`)
1. `services/ai/src/routes/study-plan.ts` 작성 (`summarize.ts` 복사해서 시작)
2. `services/ai/src/index.ts` 에 `await app.register(studyPlanRoutes)`
3. `gateway/Caddyfile` 에 `handle /api/study-plan* { reverse_proxy ai:3000 }`
4. `docker compose up -d --build`

### 새 서비스 추가 (예: `social` = 친구/랭킹)
1. `services/auth` 폴더를 복사해서 `services/social` 로, `package.json` 의 `name` 을 `@orbit/social-service` 로
2. 루트 `package.json` 의 `workspaces` 에 `"services/social"` 추가
3. `Dockerfile` 의 `COPY services/.../package.json` 줄에 social 추가
4. `docker-compose.yml` 에 `ai` 블록을 복사해서 `social` 추가 (`SERVICE: social`)
5. `gateway/Caddyfile` 에 경로 추가 → `docker compose up -d --build`

PC에서 컴파일만 확인: `cd server && npm install && npm run build`

---

## 7. 나중에 Oracle Cloud로 옮길 때
1. Oracle **Always Free ARM VM** (Ubuntu) 생성, 보안 목록에서 80/443 열기
2. VM에 Docker 설치 → 이 저장소 clone → `.env`, `secrets/` 복사
3. 도메인 A 레코드를 VM IP로, `.env` 에 `SITE_ADDRESS=api.도메인`
4. `docker-compose.yml` gateway 포트를 `"80:80"`, `"443:443"` 으로 → `docker compose up -d --build`
   (Caddy가 HTTPS 인증서를 자동 발급)
5. 앱 `config.dart` 의 기본 주소를 `https://api.도메인` 으로 바꿔서 배포

## 8. 문제 해결
| 증상 | 해결 |
|---|---|
| `docker: command not found` | Docker Desktop 실행 후 터미널 새로 열기 |
| 포트 8080 사용 중 | `.env` 의 `GATEWAY_PORT=8081` 등으로 변경 |
| AI 라우트가 503 | `OPENAI_API_KEY` 비었음 → 키 넣거나 `AI_MOCK=true` |
| 비밀번호 재설정 503 | 서비스 계정 키 파일 또는 `RESEND_API_KEY` 없음 |
| 앱에서 연결 안 됨 (에뮬레이터) | 주소가 `10.0.2.2:8080` 인지, 디버그 빌드인지 확인 |
| 컨테이너가 unhealthy | `docker compose logs <서비스>` 로 에러 확인 |

---

## Next message

> 다음 작업을 시작할 때 이 섹션을 읽고 이어서 진행하세요. 작업이 끝나면 이 섹션을 갱신해 주세요.

### 현재 상태 (2026-12-05)
- ✅ `server/` Docker 구성 완성: gateway / ai / auth / redis, 이 PC에서 `docker compose up` 으로 4개 모두 healthy 확인
- ✅ 확인한 것: health 3종, 로그인 없음/가짜 토큰 → 401, 빈 입력 → 400, 없는 경로 → 404, CORS, 하루 한도 → 429, Redis 다운 → 503, `AI_MOCK` 요약/퀴즈 응답
- ⬜ **아직 안 해본 것**: 진짜 OpenAI 키로 요약/퀴즈, 진짜 Firebase 로그인 토큰으로 앱 → 서버 연결, 비밀번호 재설정 메일 발송
- 브랜치: 작업은 **`Altrofast`** 에서만, 계속 push 로 백업. **`main` 은 건드리지 않음** (팀원 OK 후 PR로만 merge)
- 앱은 아직 기본 주소가 Vercel(`monotask-lock-in.vercel.app`). 로컬 서버는 `--dart-define=API_BASE_URL=...` 로 연결

### 다음 개발 부탁 (Claude에게 그대로 붙여넣기)
```
Orbit 프로젝트(Parallax-co/focus-app, Altrofast 브랜치)의 server/ 를 이어서 개발해줘.
server/README.md 의 "Next message" 를 먼저 읽고 현재 상태를 파악해.
규칙: Altrofast 에 계속 커밋/push 로 백업, main 은 절대 건드리지 마.
나는 AI 정리 + 서버/DB 담당이야. 이번에 할 일: (아래 할 일 목록에서 골라 적기)
```

### 할 일 목록 (우선순위 순)
1. **실제 키로 E2E 확인**: `.env` 에 `OPENAI_API_KEY`, `AI_MOCK=false` → 에뮬레이터 앱에서 로그인 → 공부 종료 → AI 요약 → 퀴즈까지
2. **배포 중인 Vercel 서버 원본 코드 확보**: 지금 배포본(`/api/summarize`)은 GitHub 어디에도 없음 (팀원 PC의 `focus-app 2/api/` 로 추정). 프롬프트/동작 차이 비교
3. **비밀번호 재설정 페이지 이전**: 메일 링크가 아직 Vercel의 `/reset-password` 웹페이지를 씀 → gateway 에서 정적 페이지로 서빙하거나 앱 딥링크로
4. **사진 저장 방식 개선 (DB)**: 지금 사진이 Firestore 세션 문서 안에 base64 로 들어감 (문서 1MB 제한) → Oracle Object Storage(또는 Firebase Storage) 업로드 서비스 추가, 문서엔 URL만
5. **Firestore 보안 규칙 점검**: 다른 사용자 세션/퀴즈 기록 읽기·쓰기 막혀 있는지
6. **서버 쪽 기록**: AI 호출 로그(사용자, 토큰 수, 비용)를 남겨 사용량 대시보드
7. **Oracle Cloud 이전**: 위 "7. 나중에 Oracle Cloud로 옮길 때" 순서대로 (계정 생성 필요, 리전은 서울/춘천)
8. 팀원과 맞추기: Flutter 버전(지금 PC는 3.50.2, Gradle 9.3.1 요구), `pubspec.lock` 커밋 여부
