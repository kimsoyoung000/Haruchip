# 하루칩 Firebase → Spring Boot + MariaDB(JPA) 전환 작업 기록

> 작성: 2026-12-01 · 담당: 소은
> 범위:
> - **[2단계] 백엔드 기본 환경 구축** — Spring Boot 3 + JPA + MariaDB, Entity/Repository, 회원가입·소셜 로그인(JWT)
> - **[추가] Firebase 완전 제거 → 전부 백엔드로 전환** (§11) — 로그인은 **구글·카카오·네이버 3종** (애플 제거)

---

## 0. 한 줄 요약

`haruchip-backend/`에 Spring Boot 백엔드를 새로 만들고, **Flutter 앱에서 Firebase를 완전히 걷어냈다.**
- **로그인:** 구글·카카오·네이버 소셜 로그인 → 서버가 토큰 검증 후 하루칩 JWT 발급 (애플 제거). 이메일 가입/로그인 API도 있음
- **데이터:** 앱 데이터·모임방·친구·커플/군대 공유방·약관 동의·사진 업로드 전부 MariaDB 서버로 이전 (§11)
- **엔티티 16개 / 테이블 17개**, 로그인 기록(`login_histories`) 포함
- **보안 리뷰 16건 전부 수정** (§14), 재발 방지 테스트 포함
- **테스트:** 백엔드 61개 전부 통과 / Flutter 402개 통과 (Flutter 3.50.1)
  - Flutter 실패 44개는 **원래 코드에서도 똑같이 실패하던 것** — 새로 깨진 테스트 0개
- **실서버 시뮬레이션:** 90/90 통과 (§14)
- **소셜 키 발급 방법:** §15

---

## 1. 무엇을 바꿨나 (변경 이력)

| # | 작업 | 결과물 |
|---|---|---|
| 1 | GitHub `kimsoyoung000/Haruchip` 원본 그대로 clone | `~/Desktop/haruchip/` |
| 2 | Flutter 코드 분석: Firebase 사용처 전수 조사 (auth 3파일, Firestore 컬렉션 7종) | §3 매핑표 |
| 3 | Spring Boot 3.5.14 / Java 21 / Gradle 8.14.3 프로젝트 생성 | `haruchip-backend/` |
| 4 | 공통 계층: 기본 엔티티, 에러 응답 규격, JWT 보안 필터, CORS | `global/` |
| 5 | 회원(User) + 인증(Auth) 도메인: 가입·로그인·소셜·토큰·탈퇴 | `domain/user`, `domain/auth` |
| 6 | Firestore `users/{uid}/appData` 대체 API (Flutter 동기화 구조 그대로) | `domain/appdata` |
| 7 | 도메인 엔티티 + Repository: 카테고리, 일정, 친구, 모임방(+멤버/초대코드/가능시간/댓글/공유일정), 휴지통, 공유방 | `domain/*` |
| 8 | 통합 테스트 22개 (H2, MariaDB 모드) | `src/test/` |
| 9 | MariaDB DDL 자동 추출 태스크 + 스키마 파일 | `docs/schema.sql` |
| 10 | 시각을 전부 UTC로 통일, 응답은 `...Z` 형식으로 변경 (Dart 시간대 오해석 방지) | `JpaConfig`, `AppUserResponse` |
| 11 | 로컬 MariaDB 설치·설정 (기존 MySQL과 충돌 → **3307 포트**로 분리) | `/opt/homebrew/etc/my.cnf.d/haruchip.cnf`, `.env` |
| 12 | **로그인 기록(login_histories) 추가**: 가입/로그인/소셜/실패/갱신/로그아웃/탈퇴 | `LoginHistory`, `LoginHistoryService` |
| 13 | 실서버 시뮬레이션 스크립트 작성·실행 → **버그 4건 발견 후 수정** (§10) | `scripts/simulate_auth.py` |
| 14 | **애플 로그인 제거, 네이버 로그인 추가** (백엔드 검증기 + Flutter SDK + 로그인 UI) | `NaverTokenVerifier`, `naver_auth_service.dart`, `login_screen.dart` |
| 15 | 백엔드 API 추가: 친구 / 모임방 / 공유방 / 사진 업로드 / 핸들 중복확인 | `domain/friend`, `domain/group`, `domain/sharedroom`, `domain/file` |
| 16 | **Flutter Firebase 완전 제거** — 패키지·설정 파일·코드 전부 하루칩 API로 교체 | §11 |
| 17 | enum 컬럼을 DB ENUM → VARCHAR로 변경 (값 추가 시 ALTER 불필요) | 전 엔티티 |
| 18 | CLAUDE.md 갱신 (Firebase → 백엔드, 로그인 3종, 시크릿 파일 위치) | `Haruchip-main/CLAUDE.md` |

- 원래 Spring Initializr로 만들려 했는데 서버가 500 에러를 내서, `build.gradle`을 직접 작성했다.
- Initializr는 이제 Boot 4.x만 제공하는데, 명세서 기준인 **3.3 이상**에 맞춰 3.5.14를 골랐다.

---

## 2. 폴더 구조

```
Haruchip-main/
├── Haruchip-main/          ← Flutter 앱 (변경 없음)
├── haruchip-backend/       ← ★ 신규
│   ├── build.gradle / settings.gradle / gradlew
│   ├── .env.example        ← 환경변수 키 이름만 (실제 값 커밋 금지)
│   ├── docs/schema.sql     ← MariaDB DDL (./gradlew exportSchema 로 재생성)
│   └── src/main/java/com/haruchip/
│       ├── global/
│       │   ├── common/     BaseTimeEntity, ClientIdEntity, HealthController
│       │   ├── config/     SecurityConfig, JpaConfig, TimeConfig, Jwt/OAuth/CorsProperties
│       │   ├── error/      ErrorCode, BusinessException, ErrorResponse, GlobalExceptionHandler
│       │   └── security/   JwtTokenProvider, JwtAuthenticationFilter, AuthUser, EntryPoint
│       └── domain/
│           ├── user/       User, AuthProvider, NicknamePolicy(배틀태그), UserService, UserController
│           ├── auth/       AuthService, RefreshToken(+Service), AuthController
│           │   └── social/ Google/Apple/KakaoTokenVerifier, SocialVerifierRegistry
│           ├── appdata/    UserAppData (Firestore appData 대체)
│           ├── category/   Category
│           ├── schedule/   ScheduleItem
│           ├── friend/     FriendRelationship
│           ├── group/      GroupRoom, GroupMember, RoomInviteCode, RoomAvailability, RoomComment, RoomSharedEvent
│           ├── trash/      TrashItem
│           └── sharedroom/ SharedSyncRoom
└── soyung.md               ← 이 문서
```

---

## 3. Firestore → MariaDB 매핑표

| Firestore (기존) | Flutter 모델 | MariaDB 테이블 / 엔티티 | 비고 |
|---|---|---|---|
| Firebase Auth 계정 + `users/{uid}` + `legalConsent` | `AppUser`, `AuthIdentity`, `LegalConsentState` | `users` / `User` | 가입경로(provider) + 고유ID(provider_id) 유니크, (nickname, tag) 유니크. `legacy_firebase_uid`는 이관용 |
| (없음, Firebase가 관리) | - | `refresh_tokens` / `RefreshToken` | 기기별 refresh 토큰. **해시만 저장** |
| (없음) | - | `login_histories` / `LoginHistory` | 로그인 감사 기록. 탈퇴해도 남도록 FK 없음 |
| `users/{uid}/appData/{key}` | `UserDataRemote` | `user_app_data` / `UserAppData` | 900KiB 제한 동일. **클라이언트 교체가 가장 쉬운 부분** |
| `users/{uid}/categories` (설계) / 로컬 | `CategoryModel` | `categories` / `Category` | 38종 metadata, typography, background는 JSON 컬럼 |
| 로컬 (`plans`) | `UnifiedScheduleItem`, `PlanItem` | `schedule_items` / `ScheduleItem` | PlanItem 고유 필드는 `detail` JSON |
| `users/{uid}/friend_requests` | `FriendRelationship` | `friend_relationships` | 내 입장 기준 1행. A→B 요청 = PENDING 행 + INCOMING 행 |
| `scheduleRooms/{roomId}` (+ 로컬 공지·투표·정산) | `GroupRoom`, `ScheduleRoom` | `group_rooms` / `GroupRoom` | 공지·투표·정산은 1차로 JSON 컬럼에 보관 |
| `scheduleRooms/{id}/members/{uid}` | `GroupMember`, `RoomMember` | `group_members` | 역할: HOST / SUB_HOST / MEMBER. `payout`(송금정보)은 JSON |
| `inviteCodes/{code}` | - | `room_invite_codes` | 여러 번 사용 가능, 7일 만료 |
| `scheduleRooms/{id}/availability/{uid}` | `dates` 맵 | `room_availabilities` | `{"YYYY-MM-DD":[{"start","end"}]}` JSON |
| `scheduleRooms/{id}/comments` | `NoticeComment` | `room_comments` | |
| `scheduleRooms/{id}/events` (+ `rooms/{id}/events`) | `RoomSharedEvent` | `room_shared_events` | 참여자 목록은 JSON |
| 로컬 (`trash`) | `TrashItem` | `trash_items` | 13종 entityType, 원본은 스냅샷 JSON, 30일 보관 |
| `category_partner_rooms`, `military_shared_rooms` | 커플/군대 공유 | `shared_sync_rooms` / `SharedSyncRoom` | 멤버 목록 + `@Version` 낙관적 락 추가 (기존엔 접근제어 없었음) |

**설계 원칙**
- **클라이언트 문자열 ID를 그대로 PK로 사용** (`ClientIdEntity`). Firestore 문서 ID와 기기 로컬 ID를 바꾸지 않고 옮길 수 있다.
- **회원 PK는 BIGINT 자동증가.**
  - 응답에는 `"id": "123"`처럼 문자열로 내려준다 (Dart `AppUser.id`가 String이라서).
- **카테고리마다 모양이 다른 데이터는 JSON 컬럼에 원형 그대로 저장.** 정규화는 해당 기능의 API를 만들 때 한다.
- **시각 처리**
  - DB에는 UTC 기준 `datetime(6)`으로 저장한다.
  - API 응답은 `2026-12-01T09:00:00Z` 형식이다.

---

## 4. 인증 API 명세 (프론트 연동용)

Base URL: `http://<서버>:8080`

인증이 필요한 API는 헤더에 `Authorization: Bearer <accessToken>`을 붙인다.

### 4-1. 엔드포인트

| 메서드 | 경로 | 인증 | 설명 | 응답 |
|---|---|---|---|---|
| POST | `/api/auth/signup` | ✗ | 이메일 회원가입 | 201 `AuthResponse` |
| POST | `/api/auth/login` | ✗ | 이메일 로그인 | 200 `AuthResponse` |
| POST | `/api/auth/social/{google\|apple\|kakao}` | ✗ | 소셜 로그인 (처음이면 자동 가입) | 200 `AuthResponse` |
| POST | `/api/auth/refresh` | ✗ | 토큰 갱신 (refresh도 새로 발급) | 200 `AuthResponse` |
| POST | `/api/auth/logout` | ✗ | 이 기기 로그아웃 | 204 |
| GET | `/api/auth/check-email?email=` | ✗ | 이메일 중복 확인 | `{"available":true}` |
| GET | `/api/users/me` | ✓ | 내 정보 (앱 재실행 시 세션 복원) | `AppUser` |
| PATCH | `/api/users/me` | ✓ | 닉네임 / 프로필 이미지 / 아바타 수정 | `AppUser` |
| PUT | `/api/users/me/consent` | ✓ | 약관 동의 저장 | `AppUser` |
| DELETE | `/api/users/me` | ✓ | 회원 탈퇴 | 204 |
| GET | `/api/users/me/login-history` | ✓ | 내 최근 로그인 기록 20건 | 기록 배열 |
| GET | `/api/users/search?q=` | ✓ | 친구 검색 (`소영` 접두사 / `소영#7F2K` 정확히 일치) | 공개 프로필 배열 (이메일 제외) |
| GET | `/api/users/me/app-data` | ✓ | 저장된 앱 데이터 전체 | `{"haruchip.categories.v1":"[...]"}` |
| PUT | `/api/users/me/app-data/{key}` | ✓ | 키 하나 저장 (`{"json":"..."}`) | 204 |
| DELETE | `/api/users/me/app-data/{key}` | ✓ | 키 하나 삭제 | 204 |
| GET | `/api/health` | ✗ | 서버 상태 확인 | `{"status":"UP"}` |

### 4-2. 요청 예시

```jsonc
// POST /api/auth/signup
{ "email": "soyoung@haruchip.com", "password": "haruchip123", "nickname": "소영",
  "serviceTermsAgreed": true, "privacyPolicyAgreed": true, "marketingAgreed": false }
```

**소셜 로그인** `POST /api/auth/social/{provider}`

| provider | 보낼 값 | 출처 (Flutter) |
|---|---|---|
| google | `idToken` | `account.authentication.idToken` |
| apple | `idToken` | `identityToken` |
| | `rawNonce` (필수) | 애플에 보낸 해시값의 **원본** |
| | `nickname` | 처음 로그인할 때만 받는 이름 |
| kakao | `accessToken` | 카카오 SDK `OAuthToken.accessToken` |

### 4-3. 응답 (AuthResponse)

```jsonc
{
  "accessToken": "eyJ...", "refreshToken": "x7Kq...", "tokenType": "Bearer",
  "expiresIn": 1800,          // access 토큰 유효시간(초), 30분
  "isNewUser": true,          // true면 온보딩(약관/카테고리 선택)으로 이동
  "user": {                   // Flutter AppUser.fromJson()이 그대로 읽는 형식
    "id": "1", "uid": "1", "email": "soyoung@haruchip.com", "provider": "local",
    "nickname": "소영", "tag": "7F2K", "fullHandle": "소영#7F2K",
    "avatarIcon": "simple_chick", "isDeleted": false,
    "createdAt": "2026-12-01T09:00:00Z", "requiredTermsAgreed": true
  }
}
```

### 4-4. 에러 응답

모든 에러는 같은 형식이다. 프론트는 `code`로 분기한다.

```json
{ "status": 401, "code": "A002", "message": "이메일 또는 비밀번호가 올바르지 않습니다.", "timestamp": "..." }
```

| code | 의미 |
|---|---|
| C001 | 입력값 오류 (`errors[]`에 필드별 사유) |
| C002 | 로그인 필요 |
| A001 | 이미 가입된 이메일 |
| A002 | 이메일/비밀번호 불일치 |
| A003 | 토큰 위조/형식 오류 |
| A004 | access 토큰 만료 → `/refresh` 호출 |
| A005 | refresh 실패 → 다시 로그인 |
| A006 | 소셜 토큰 검증 실패 |
| A007 | 지원하지 않는 provider |
| A008 | 서버에 소셜 키 미설정 |
| A009 | 탈퇴한 계정 |

---

## 5. 보안 설계 (CLAUDE.md §9 OWASP 자체 점검)

| 항목 | 적용 내용 |
|---|---|
| 접근 제어 (§9-1) | 기본 거부. 인증 API와 health 외에는 전부 토큰 필요. 내 데이터 API는 URL에 uid를 받지 않아(`/me`) 타인 데이터 접근 경로 자체가 없다. 친구 검색 결과에서 이메일 제외 |
| 암호화 (§9-2) | 비밀번호는 BCrypt. refresh 토큰은 SHA-256 해시만 DB에 저장 |
| 토큰 (§9-7) | access 30분(JWT HS256, iss/typ 검증) + refresh 14일. 갱신할 때마다 refresh 교체(rotation). **이미 쓴 refresh가 다시 오면 탈취로 보고 해당 사용자 토큰 전체 폐기** |
| 소셜 검증 | 구글/애플: JWKS 공개키 서명 + iss + aud(우리 앱 클라이언트ID) + exp 검증. 애플은 **nonce까지 검증** (재전송 공격 방지, Firebase가 하던 것 이식). 카카오: `KAKAO_APP_ID`를 설정하면 다른 앱 토큰 재사용 차단 |
| 계정 추측 방지 | 없는 이메일 / 틀린 비밀번호를 같은 응답(A002)과 같은 처리시간(더미 BCrypt 비교)으로 처리 |
| 미인증 이메일 | 구글/애플/카카오에서 `email_verified`가 아니면 이메일을 저장하지 않음 |
| 시크릿 (§3) | JWT 키, DB 비밀번호, 소셜 클라이언트ID는 전부 환경변수. `.env`는 .gitignore에 포함, `.env.example`에는 키 이름만 |
| 로그 (§9-9) | 요청 DTO의 `toString()`에서 비밀번호/토큰을 가림. 500 에러 응답에 스택 노출 안 함 |
| SSRF (§9-10) | 서버가 외부를 호출하는 곳은 설정된 구글/애플 JWKS URL과 kapi.kakao.com뿐 |

---

## 6. 테스트 결과

`./gradlew test` → **24개 전부 통과** (2026-12-01)

| 테스트 | 검증 내용 |
|---|---|
| `RefreshReuseCommitTest` (1) | refresh 재사용 시 전체 폐기가 **실제로 커밋**되는지 (트랜잭션 없이 실행, §10 버그 회귀 방지) |
| `AuthFlowIntegrationTest` (9) | 로그인 기록 순서·마스킹 포함 |
| `AuthFlowIntegrationTest` (기존 8) | 가입 응답이 AppUser 규격과 일치, 이메일 중복(대소문자 무시) 409, 입력 검증 400, 로그인 실패 응답 구분 불가, 토큰 없음/위조 401, refresh rotation + 재사용 탐지, 로그아웃 멱등, 탈퇴 후 로그인 불가 + 같은 이메일 재가입 가능, 프로필 수정·친구 검색 |
| `SocialLoginIntegrationTest` (3) | 최초 소셜 로그인 = 자동 가입, 두 번째 = 같은 계정, 닉네임 정규화, 미지원 provider 400 / 검증 실패 401 |
| `OidcVerifierTest` (5) | **실제 RSA 서명 토큰**으로 애플 nonce 일치/불일치, 다른 앱 aud·잘못된 iss·위조 서명·만료 거부, 구글 미인증 이메일 무시, 키 미설정 시 A008 |
| `UserAppDataIntegrationTest` (2) | 저장/덮어쓰기/삭제, 계정 간 격리, 잘못된 키 400, 900KiB 초과 413, 비로그인 401 |
| `EntityMappingTest` (4) | JSON 컬럼 왕복(한글 포함), 일정 기간 겹침 조회, 모임방 멤버·초대코드 만료·가능시간, 친구·휴지통·공유방 |

✅ 실제 MariaDB에서도 확인 완료. 자세한 내용은 §10.

---

## 7. 다음 단계: 소영(프론트) 연동 가이드

> ✅ **(2026-12-01 갱신) 아래 연동은 §11에서 전부 완료했다.** 계획 기록용으로 남겨둔다.

명세서 원칙대로 **"Repository만 교체, UI 위젯 수정 0건"** 기준이다.
아래 순서가 가장 안전하다.

1. **패키지 추가:** `pubspec.yaml`에 `dio`, `flutter_secure_storage` 추가
   - 카카오를 쓰면 `kakao_flutter_sdk_user`도 추가
2. **로그인 서비스 교체:** `lib/services/auth/`
   - `GoogleAuthService.signIn()`: Firebase에 넘기던 `idToken` → `POST /api/auth/social/google`
   - `AppleAuthService.signIn()`: `identityToken` + **rawNonce** + 이름 → `POST /api/auth/social/apple`
   - 카카오: `login_screen.dart`의 `_handleKakaoStubLogin` 스텁 자리에 카카오 SDK 로그인 → `POST /api/auth/social/kakao`
3. **토큰 저장:** `accessToken`/`refreshToken`은 `flutter_secure_storage`에 저장
   - Dio 인터셉터에서 A004(만료)를 받으면 `/api/auth/refresh` 후 원래 요청 재시도
4. **세션 스트림 교체:** `main.dart`의 `FirebaseAuth.instance.authStateChanges()` 자리에 "토큰 → `/api/users/me` → `AuthIdentity`" 스트림을 넣는다
   - `UserSessionNotifier.start()`는 그대로 쓰면 된다
5. **앱 데이터 동기화 교체:** `FirestoreUserDataRemote` → `ApiUserDataRemote` (같은 `UserDataRemote` 인터페이스)
   - `ensureUserDoc` → no-op (가입 시 서버가 생성)
   - `loadAll` → `GET /me/app-data`
   - `save` → `PUT`, `remove` → `DELETE`
   - `deleteAll` → `DELETE /api/users/me`
6. **약관 저장 교체:** `LegalConsentNotifier._logToFirestore` → `PUT /api/users/me/consent`
7. **탈퇴 교체:** `AuthService.deleteAccount()` → `DELETE /api/users/me` 후 로컬 토큰 삭제

모임방·친구·군대·파트너방 실시간 동기화(`room_remote.dart` 등)는 아직 Firestore 그대로다.
- 해당 REST/실시간 API(4단계)가 나오면 교체한다.
- 엔티티와 Repository는 이미 준비돼 있다.

---

## 8. 남은 일 / 사람이 직접 해야 하는 일

| 구분 | 내용 | 누가 |
|---|---|---|
| 🔑 키 발급 | `GOOGLE_CLIENT_IDS`: Android용 웹 클라이언트ID(`932846129523-thk0...`, 현재 Flutter `serverClientId`) + iOS 클라이언트ID | 소은 |
| 🔑 키 발급 | `APPLE_CLIENT_IDS`: iOS 번들ID. Android/웹을 쓰면 Services ID도 | 소은 |
| 🔑 키 발급 | `KAKAO_APP_ID`: 카카오 디벨로퍼스 앱 ID (운영에서 필수) | 소은 |
| 🔑 키 발급 | `JWT_SECRET`: `openssl rand -base64 48` | 소은 |
| ✅ 인프라 | ~~MariaDB 설치 → 실제 DB로 기동 확인~~ (2026-12-01 완료, 3307 포트) | 소은 |
| ❓ 정책 결정 | **탈퇴 회원 데이터를 언제 영구 파기할지** (현재는 Soft Delete + 토큰 폐기만, 앱 데이터는 남김). Firebase 버전은 즉시 삭제였다. CLAUDE.md ⑤ "영구삭제는 사람 확인 후"에 따라 배치는 안 만들었다 | 팀 |
| ❓ 정책 결정 | 휴지통 30일 경과 항목 자동 파기 배치 (조회 쿼리 `findAllByDeletedAtBefore`만 준비) | 팀 |
| ❓ 정책 결정 | 같은 이메일로 소셜/이메일 계정이 따로 생길 때 자동 연결 여부 (현재: 연결 안 함. 보안상 더 안전) | 팀 |
| 📦 데이터 이관 | Firestore 기존 데이터 → MariaDB 이관 스크립트 (`users.legacy_firebase_uid`로 매칭) | 소은 |
| 🧩 후속 API | 카테고리/일정/모임방/친구/휴지통 CRUD API (엔티티·Repository 준비됨) | 소은 |
| 🧩 후속 | 로그인 시도 횟수 제한(rate limit, `login_histories`로 IP별 실패 횟수 집계 가능), 동시 최초 소셜 가입 충돌 시 재조회 처리 | 소은 |
| 🧩 후속 | 운영 배포 시 리버스 프록시 뒤라면 `server.forward-headers-strategy` 설정 (로그인 기록 IP 위조 방지) | 소은 |
| ❓ 정책 결정 | 로그인 기록 보관 기간 (개인정보: IP·기기정보. 보통 1년 내외) | 팀 |
| 🧩 후속 | 운영용 스키마 마이그레이션 도구(Flyway) 도입 | 소은 |
| 📱 프론트 | §7 연동 가이드대로 Repository 교체 | 소영 |

---

## 9. 바꾸지 않은 것

- ~~Flutter 앱 코드 변경 0건~~ → §11에서 Firebase 제거로 전면 수정됨
- 공지·투표·정산: 원래도 기기 로컬 상태였고 이번에도 로컬 그대로 (서버 API 는 다음 단계)
- 기존 화면 디자인·도메인 로직: 그대로 (로그인 화면과 설정의 연동 칩만 변경)
- git commit / push: 하지 않음 (요청 시 진행)

---

## 10. 실제 MariaDB 시뮬레이션 (2026-12-01)

### 10-1. 로컬 DB 환경

- **충돌 원인:** 이 Mac에는 예전에 설치한 MySQL(`/usr/local/mysql`)이 이미 **3306 포트**를 쓰고 있었다. 그래서 `brew services start mariadb`가 계속 실패했다.
- **해결:** 기존 MySQL은 건드리지 않고, MariaDB를 **3307 포트**로 분리했다.
  - 설정 파일: `/opt/homebrew/etc/my.cnf.d/haruchip.cnf`
  - 내용: port 3307, socket `/tmp/mariadb.sock`, 127.0.0.1만 허용, utf8mb4_unicode_ci
- **DB 정보:** MariaDB 13.1.2, DB `haruchip`, 계정 `haruchip`(haruchip DB 권한만)
- **접속 정보:** `haruchip-backend/.env`에 저장 (비밀번호·JWT 키는 무작위 생성, 파일 권한 600, git 제외 확인)

### 10-2. 서버 실행 / 시뮬레이션 다시 돌리는 법

```bash
cd ~/Desktop/haruchip/Haruchip-main/haruchip-backend
set -a; source .env; set +a      # 환경변수 불러오기
./gradlew bootRun                # 서버 실행 (다른 터미널에서 아래 실행)
python3 -I scripts/simulate_auth.py   # 55개 시나리오 자동 점검
```

DB 직접 보기:

```bash
mariadb -h127.0.0.1 -P3307 -uharuchip -p haruchip
# 예) select * from login_histories order by id desc limit 20;
```

### 10-3. 시뮬레이션 시나리오 (55개, 최종 전부 통과)

1. 서버 상태 / 이메일 중복확인
2. 회원가입
   - 응답이 AppUser 규격과 일치, 한글 닉네임, 배틀태그, UTC 시각
   - 중복 가입 409, 입력 오류 400
3. 로그인
   - 틀린 비밀번호와 없는 계정이 같은 응답(A002)
   - 이메일 앞뒤 공백·대소문자 정규화
4. 토큰으로 내 정보 조회
   - 토큰 없음 / 위조 / **만료 토큰(A004)** / 정상
5. 프로필 수정, 약관 동의·철회, 필수약관 거부
6. 앱 데이터 저장·조회 (한글·이모지 보존), 900KiB 초과 413, 잘못된 키 400
7. 두 번째 사용자
   - 데이터 격리, 닉네임#태그 / 접두사 검색, 검색 결과에 이메일 미노출
8. 토큰 갱신
   - rotation, 재사용 탐지 → 전체 폐기
9. 로그아웃 (반복 호출 OK), 로그아웃한 토큰으로 갱신 불가
10. 소셜 로그인
    - 키 미설정 시 A008
    - **가짜 카카오 토큰을 실제 kapi.kakao.com에 보내서 거부 확인(A006)**
    - 미지원 provider A007
11. 로그인 기록
    - 가입·실패·성공·갱신·로그아웃 기록, IP·기기정보·실패코드
12. CORS: localhost 허용, 외부 도메인 차단
13. 탈퇴
    - 기존 토큰 403, 로그인·갱신 불가, 같은 이메일로 재가입하면 새 계정

### 10-4. 발견하고 고친 문제 (4건)

| # | 문제 | 원인 | 수정 |
|---|---|---|---|
| 1 | **refresh 토큰 탈취 감지 후 "전체 폐기"가 DB에 저장되지 않음** (보안 버그) | 폐기 직후 에러를 던지면서 트랜잭션 전체가 롤백돼 폐기도 취소됨. H2 테스트는 테스트 전체를 한 트랜잭션으로 묶어 이 문제가 가려졌다 | 폐기를 독립 트랜잭션(`RefreshTokenRevoker`, REQUIRES_NEW)으로 분리 + 트랜잭션 없이 도는 회귀 테스트 추가 |
| 2 | **DB에 저장된 시각이 9시간 빠짐** (UTC 10:04 → DB 01:04) | JDBC 드라이버가 UTC 값을 서버 시간대(KST)로 오인해 한 번 더 변환. 읽을 때 다시 더해져 API 응답은 정상처럼 보였다 | 서버 JVM 시간대를 UTC로 고정 (`HaruchipApplication.main`, 테스트도 동일) |
| 3 | 이메일 앞뒤에 공백이 있으면 로그인·가입 400 | 공백 제거보다 형식 검증이 먼저 실행됨. 휴대폰 키보드 자동완성이 공백을 붙이는 경우가 흔함 | 요청 DTO 생성 시점에 공백 제거 |
| 4 | 서버 기동 로그에 Spring 기본 계정 비밀번호가 출력됨, 에러 응답 `timestamp`가 KST·Z 없음 | 쓰지 않는 기본 로그인 자동설정이 켜져 있었음 | 자동설정 제외, timestamp를 UTC Instant로 |

### 10-5. DB에서 직접 확인한 것

| 테이블 | 확인 결과 |
|---|---|
| `users` | 비밀번호는 BCrypt 해시(`$2a$10$…`)만 저장, 평문 0건. 탈퇴 계정은 `is_deleted=1`이고 provider_id가 `withdrawn:6:2026-12-01`로 바뀌어 재가입 가능 |
| `refresh_tokens` | SHA-256 해시(64자)만 저장. 사용·로그아웃·탈퇴된 토큰은 `revoked_at` 기록 |
| `login_histories` | 성공·실패 모두 기록. 실패 이메일은 `si****@haruchip.com`처럼 마스킹. IP·User-Agent·실패코드(A001/A002/A005/A006/A008) 저장 |
| `user_app_data` | `우리 사랑 💕` 같은 한글·이모지 JSON이 그대로 저장됨 (utf8mb4) |

> DB에는 시뮬레이션용 테스트 계정(`sim_*@haruchip.com`)이 남아 있다.
> - 1~7번 계정의 시각은 버그 수정 전에 저장돼서 9시간 어긋나 있다.
> - 깨끗하게 시작하려면 아래 명령으로 DB를 다시 만들면 된다. 서버를 띄우면 테이블은 자동으로 생긴다.
>   `drop database haruchip; create database haruchip default character set utf8mb4 collate utf8mb4_unicode_ci;`

---

## 11. Firebase 완전 제거 + 전부 백엔드로 전환 (2026-12-01)

요청: "Firebase로 된 거 싹 다 변환, 안 쓸 거야. 애플 로그인 없애고 구글·카카오·네이버 3개로. UI도."

### 11-1. 무엇이 무엇으로 바뀌었나

| 기능 | 예전 (Firebase) | 지금 (하루칩 백엔드) | Flutter 파일 |
|---|---|---|---|
| 로그인 | Firebase Auth (구글·애플·카카오 스텁) | 소셜 SDK 토큰 → `POST /api/auth/social/{google\|kakao\|naver}` → 하루칩 JWT | `services/auth/*`, `login_screen.dart` |
| 세션 유지 | `FirebaseAuth.currentUser` | 보안 저장소(Keychain/Keystore)의 토큰 → 앱 시작 시 `GET /api/users/me` | `services/api/token_store.dart`, `main.dart` |
| 토큰 만료 | Firebase 자동 | 서버가 A004를 주면 refresh 후 원래 요청 자동 재시도 (동시 요청도 refresh 1번) | `services/api/haruchip_api.dart` |
| 앱 데이터 동기화 | `users/{uid}/appData` | `/api/users/me/app-data` | `user_data_remote.dart` (`ApiUserDataRemote`) |
| 모임방 | `scheduleRooms`, `inviteCodes` 실시간 리스너 | `/api/rooms` + 5초 주기 새로고침 (쓰기 직후 즉시) | `calendar/data/room_remote.dart` (`ApiRoomRemote`) |
| 친구 | `users` 검색 + `friend_requests` | `/api/users/search`, `/api/friends/*` | `friend_system_provider.dart` |
| 프로필(닉네임#태그) | `users/{uid}` set | `PATCH /api/users/me` (태그 충돌 시 409), `GET /api/users/check-handle` | 〃 |
| 커플/결혼 파트너 공유 | `category_partner_rooms` | `/api/shared-rooms/{code}` (친구끼리만) + 10초 폴링 | 〃 |
| 군대 곰신 공유 | `military_shared_rooms` | `/api/shared-rooms/{MIL-코드}` + 10초 폴링 | `military_provider.dart` |
| 약관 동의 기록 | `users/{uid}.legalConsent` | `PUT /api/users/me/consent` (로그인 직후 자동 전송) | `legal_consent_provider.dart` |
| 사진 업로드 | Firebase Storage | `POST /api/files` (멀티파트) → URL | `image_upload_service.dart` |
| 탈퇴 | `user.delete()` + Firestore 삭제 | `DELETE /api/users/me` | `auth_service.dart` |

**삭제한 파일**
- `firebase.json`, `firestore.rules`, `storage.rules`
- `lib/firebase_options.dart`, `lib/services/auth/apple_auth_service.dart`
- `android/app/google-services.json`, `ios|macos/Runner/GoogleService-Info.plist`
- Xcode 프로젝트의 plist 참조 4줄씩, 애플 로그인 entitlement, Gradle google-services 플러그인

**pubspec 변경**
- 제거: `firebase_core`, `firebase_auth`, `firebase_storage`, `cloud_firestore`, `sign_in_with_apple`, `fake_cloud_firestore`
- 추가: `dio`, `flutter_secure_storage`, `kakao_flutter_sdk_user`, `flutter_naver_login`
- 유지: `google_sign_in`

### 11-2. 새 백엔드 API (§4 표에 추가)

| 메서드 | 경로 | 설명 |
|---|---|---|
| POST | `/api/auth/social/naver` | 네이버 로그인 (`accessToken`) |
| GET | `/api/users/check-handle?nickname=&tag=` | 닉네임#태그 사용 가능 여부 |
| PATCH | `/api/users/me` | `tag` 직접 지정 가능 (중복이면 409 U004) |
| GET / POST | `/api/friends`, `/api/friends/requests` | 친구 목록 / 요청 |
| POST / DELETE | `/api/friends/{id}/accept`, `/api/friends/{id}` | 수락 / 거절·취소·삭제 |
| POST / DELETE | `/api/friends/{id}/block` | 차단 / 해제 |
| PUT | `/api/friends/{id}/alias` | 별명 (나에게만 보임) |
| GET / POST | `/api/rooms`, `/api/rooms/join` | 내 방 목록(전체 스냅샷) / 초대코드 참가 |
| POST | `/api/rooms` | 방 만들기 |
| PATCH / DELETE | `/api/rooms/{id}` | 공통 색상 / 방 삭제 (방장) |
| POST | `/api/rooms/{id}/invite-code` | 초대코드 재발급 (방장·부방장) |
| PUT | `/api/rooms/{id}/availability/me` | 내 가능 날짜 |
| PUT | `/api/rooms/{id}/confirmed-date` | 날짜 확정 (방장·부방장) |
| PATCH / DELETE | `/api/rooms/{id}/members/me` | 방 안 내 프로필 / 방 나가기 |
| POST | `/api/rooms/{id}/comments` | 확정 댓글 (작성자명은 서버가 채움) |
| POST / DELETE | `/api/rooms/{id}/events[/{eid}]` | 공유 일정 (삭제는 작성자·방장만) |
| POST | `/api/shared-rooms/{code}/join` | 커플(`CATEGORY_PARTNER`, 친구만) / 군대(`MILITARY`) 공유방 |
| GET / PUT | `/api/shared-rooms/{code}[/payload]` | 공유 데이터 조회 / 저장(merge) |
| POST | `/api/files` | 이미지 업로드 (jpg·png·webp·gif·heic, 10MB) |
| GET | `/api/files/{uuid}.ext` | 이미지 보기 (공개, 추측 불가 파일명) |

### 11-3. 설계하면서 정한 것 / 고친 것

- **애플 제거:** `/api/auth/social/apple`은 이제 "지원하지 않는 로그인"(400 A007)을 돌려준다.
- **네이버 검증:** 네이버 SDK 토큰으로 서버가 `openapi.naver.com/v1/nid/me`를 직접 호출한다. `resultcode=00`과 고유 id를 확인한다.
- **로그인 화면 구성**
  - 순서는 카카오 → 네이버 → 구글.
  - 각 플랫폼 브랜드 가이드의 버튼 색을 쓴다. 카카오 #FEE500, 네이버 #03C75A, 구글 흰색+테두리.
  - 버튼 색은 `design_system/colors.dart`에 토큰으로 추가했다.
  - 이메일 로그인 API는 서버에 있지만, 요청대로 화면에는 소셜 3개만 노출했다.
- **서버 미연결 환경**(위젯 테스트·디자인 작업)에서는 로그인 버튼이 게스트로 다음 단계로 넘어간다. 기존 테스트 동작을 유지하기 위해서다.
- **태그를 기기에서 만들지 않음**
  - 예전에는 앱이 켜질 때마다 4자리 태그를 기기에서 무작위로 만들었다. 그래서 같은 계정의 핸들이 기기마다 달라질 수 있었다.
  - 이제는 서버가 발급한 `닉네임#태그`를 그대로 쓴다.
- **군대 공유 연결 버그 수정**
  - 예전에는 상대 코드로 연결하면 내 데이터(목업 포함)로 상대 데이터를 덮어썼다.
  - 이제는 공유방에 데이터가 있으면 먼저 받아온다.
- **약관 동의 기록**
  - 약관 화면은 로그인 전에 나와서, 예전에는 Firestore 기록이 사실상 항상 건너뛰어졌다.
  - 이제는 로그인 직후 서버에 자동 전송한다.
- **탈퇴 안내 문구:** "모든 데이터가 즉시 파기" → "계정 비활성화 + 모든 기기 로그아웃"으로 바꿨다. 서버의 실제 동작(Soft Delete)과 맞추기 위해서다.
- **Android 인터넷 권한**
  - Firebase 플러그인이 자동으로 넣어주던 INTERNET 권한이 제거와 함께 사라졌다. 그래서 메인 매니페스트에 명시했다. 없으면 릴리스 빌드가 서버에 접속하지 못한다.
  - 디버그 빌드만 로컬 HTTP(10.0.2.2) 접속을 허용했다.
- **불필요한 타이머 제거:** 군대 공유 동기화 타이머를 서버 로그인 + 공유 연결 상태일 때만 만들도록 했다. 게스트/테스트에서 타이머가 남던 문제가 있었다.
- **백엔드 버그:** 잘못된 ID 형식(`/api/friends/abc`)이나 쿼리 누락이 500 에러였다 → 400으로 고쳤다.

### 11-4. 실제 소셜 로그인을 켜려면 (사람이 해야 하는 일)

| 플랫폼 | 할 일 | 넣는 곳 (전부 커밋 금지) |
|---|---|---|
| 카카오 | 카카오 디벨로퍼스 앱 생성 → 네이티브 앱 키, 앱 ID 확인 · Android 키 해시 / iOS 번들 ID 등록 · 동의항목(닉네임·이메일) 설정 | 앱: `android/social.properties`의 `KAKAO_NATIVE_APP_KEY`, `ios/Flutter/Secrets.xcconfig`, `env/dev.json` / 서버: `KAKAO_APP_ID` |
| 네이버 | 네이버 개발자센터 애플리케이션 등록(네이버 로그인) → Client ID / Secret, iOS URL Scheme | 앱: `android/social.properties`, `ios/Flutter/Secrets.xcconfig` / 서버: `NAVER_CLIENT_ID` (§14 이후 필수) |
| 구글 | (기존 GCP 프로젝트 그대로) Android OAuth 클라이언트에 SHA-1 등록 확인, 웹 클라이언트 ID = 서버 aud | 서버: `GOOGLE_CLIENT_IDS=웹클라이언트ID,iOS클라이언트ID` |

- 각 파일의 형식은 같은 폴더의 `*.example`을 보면 된다.
- iOS는 키를 넣은 뒤 `cd ios && pod install`을 실행한다. 네이버 SDK `NidThirdPartyLogin`이 설치된다.

**앱 실행:**

```bash
flutter run --dart-define-from-file=env/dev.json
```

**한계 (그대로 둔 것)**
- 웹(Chrome)에서는 구글·네이버 로그인이 동작하지 않는다.
  - google_sign_in v7은 웹에서 전용 버튼이 필요하다.
  - 네이버 SDK는 웹을 지원하지 않는다.
  - 그래서 버튼을 누르면 "앱에서 이용해주세요" 안내가 뜬다.
- 공지·투표·정산은 원래도 기기 로컬이었고, 이번에도 그대로 로컬이다. 엔티티(JSON 컬럼)는 준비돼 있다.

### 11-5. Flutter 빌드 환경 주의

- 이 Mac에 깔린 Flutter는 3.27인데, 프로젝트는 **3.44 이상**을 요구한다.
  - 전역 SDK 업그레이드는 하지 않았다.
  - 대신 작업용 임시 폴더에 Flutter 3.47.9를 따로 받아서 검증했다.
- 팀원 PC에서는 `flutter upgrade`(또는 3.44 이상 설치) 후 `flutter pub get`을 실행하면 된다.

### 11-6. Flutter 테스트 결과 비교 (같은 SDK 3.47.9)

| | 통과 | 실패 |
|---|---|---|
| 원래 코드 (Firebase 버전, 변경 전 커밋) | 394 | 44 |
| 변경 후 | **396** | 44 |

- **실패 44개는 원래 코드와 이름까지 정확히 같은 목록이다.** 이번 변경으로 새로 깨진 테스트는 0개다.
- 원래부터 실패하던 테스트는 대부분 화면이 바뀌었는데 테스트를 안 고친 UI 테스트다. 여행·시험·온보딩·대시보드 카드 등이 해당한다.
- 이번에 다시 쓴 테스트:
  - 모임방 동기화: 가짜 서버로 `ApiRoomRemote` 전체 경로 검증
  - 약관 동의 서버 기록 (요청 본문·헤더 검증)
  - 로그인 화면: 3종 버튼, 순서, 애플 없음
  - 설정 화면: 연동 칩, 애플 없음
- `flutter analyze` 결과: lib 에러 0개.

---

## 12. 보안 리뷰 (2026-12-01)

전체 보고서: [`haruchip-backend/docs/security-review-2026-12-01.md`](haruchip-backend/docs/security-review-2026-12-01.md)

- **기준:** OWASP Top 10 · OWASP API Security Top 10
- **범위:** 이번 세션 변경분 전체 (백엔드 전 API + Flutter 서버 연동부 + 네이티브 설정)
- **방식**
  - 코드 정독 + 실서버에 직접 요청해서 재현 확인
  - **리뷰 단계에서는 코드를 고치지 않았다** (요청 조건)

| 위험도 | 개수 | 핵심 |
|---|---|---|
| High | 3 | ① 차단·삭제한 친구(전 연인)가 커플 공유방을 계속 읽고 씀 ② 로그인·초대코드 시도 횟수 제한 없음 ③ `KAKAO_APP_ID` 미설정 시 다른 앱 카카오 토큰 허용 |
| Medium | 8 | 탈퇴 후 30분간 토큰으로 글쓰기 가능, 계정 존재 여부 노출, 외부 URL 프로필 이미지, 자원 무제한, 사진 GPS 미제거, 네이버 토큰 앱 미검증, 약관 동의 전 계정 생성, 유출 코드 멤버 강퇴 불가 |
| Low | 5 | XFF 위조, 서버 금칙어 없음, 긴 한글 비밀번호 사유 없는 거부, 릴리스 평문 HTTP 기본값, 네트워크 오류 시 강제 로그아웃 |

**재현됨:** H-1, H-2, M-1, M-2, M-3, L-1, L-2, L-3 (실서버 응답으로 확인)

**잘 돼 있던 것**
- SQL Injection 없음 (JPA 바인딩)
- 파일 경로 조작 차단
- 모임방·앱데이터 IDOR 없음
- JWT·refresh rotation·BCrypt 정상

**Open Questions (사람이 확인/결정)**
1. 카카오/네이버 회원 ID가 앱별로 다르게 발급되는가 → H-3·M-6 위험도가 바뀜
2. 운영 배포 구조 (프록시·HTTPS·본문 크기 제한)
3. 탈퇴한 방장의 방 처리와 데이터 파기 시점
4. image_picker가 사진 위치정보를 항상 지우는가
5. 로그인 기록 보관 기간
6. 사진 공개 범위

> ✅ **같은 날 전 항목 수정 완료 → §14**

---

## 13. 최종 검증 — 전체 시뮬레이션 + 렌더링 확인 (2026-12-01)

### 13-1. 실서버 전체 시뮬레이션: **79 / 79 통과**

`python3 -I haruchip-backend/scripts/simulate_auth.py` (서버 실행 중일 때)

| 구간 | 내용 |
|---|---|
| 1~12 | 상태확인, 가입, 로그인, 세션 복원(만료 토큰 포함), 프로필·약관, 앱 데이터, 데이터 격리·검색, 토큰 rotation·탈취 감지, 로그아웃, 소셜 로그인, 로그인 기록, CORS |
| 10 (변경) | 애플 → 400 A007 (제거 확인) / **네이버 가짜 토큰을 실제 openapi.naver.com에 보내 401 A006** / 카카오 가짜 토큰을 실제 kapi.kakao.com에 보내 401 |
| 13 친구 | 요청 → incoming → 수락 → 별명, 잘못된 ID 형식 400 |
| 14 모임방 | 생성, 소문자 코드 참가, 없는 코드, 가능일, 방장 확정 / 일반 멤버 확정 403, 댓글 작성자 위조 불가, 비멤버 참여자 제거, 비멤버 조회 404 |
| 15 공유방 | 친구끼리 커플방, 상대 조회, 제3자 404·참가 불가, 군대 코드 참가 시 기존 데이터 수신 |
| 16 사진 | PNG 업로드(경로 조작 파일명 무시), 공개 조회 nosniff, `.jpg` 위장 스크립트 400, 비로그인 401 |
| 17 탈퇴 | 탈퇴 후 접근·로그인·갱신 불가, 같은 이메일 재가입 |

- DB를 직접 조회해서 확인했다. 모임방·멤버·댓글·일정, 친구 관계(양방향), 공유방(payload·멤버·버전), 업로드 파일, 로그인 기록이 모두 정상 저장됐다.
- 로그인 기록에는 네이버 시도도 있다. 경로 조작 폴더명(`../../etc`)은 저장되지 않았다.
- DB 초기화: enum → VARCHAR 변경 때문에 로컬 DB를 한 번 다시 만들었다. 이전 데이터는 시뮬레이션 테스트 계정뿐이었다.

### 13-2. 렌더링 확인

- **방법**
  - 수정한 앱을 Flutter **웹 릴리스로 빌드**했다. 빌드 성공 = 앱 전체 컴파일 확인.
  - 실제 Chrome(헤드리스)으로 열어 화면을 캡처했다.
  - 로그인 후 화면은 레포 밖 임시 진입 파일로 서버 테스트 계정에 로그인한 뒤 실제 앱을 띄워 확인했다.
- 스크린샷: `haruchip-backend/docs/render-check/`

| 화면 | 결과 |
|---|---|
| 스플래시 → 약관 동의 | ✅ 정상. 저장된 세션이 없으면 약관 화면으로 이동 (`01_consent.png`) |
| 약관 전체 동의 → 권한 화면 | ✅ 정상 |
| **로그인 화면** | ✅ **카카오(노랑) → 네이버(초록) → 구글(흰색+테두리) 3개, 애플 없음** (`02_login_3_buttons.png`) |
| 버튼 동작 (웹) | ✅ 각 버튼이 실제 로그인 경로를 타고 환경에 맞는 안내를 띄움 — 네이버·구글 "웹 미지원, 앱에서 이용", 카카오 "앱 키 미설정" (`03_naver_tap_web.png`) |
| 로그인 후 서버 통신 | ✅ `/api/users/me` 200 → `/api/users/me/app-data` 200 → `/api/friends` 200 → `/api/rooms` 5초마다 200, 앱 데이터 저장 204. **콘솔 에러 0개** |
| 설정 탭 | ✅ 서버가 발급한 `소은 #MYHC`, 이메일, **"내 친구 1명"**(서버 친구 관계) 표시 (`04_settings_server_profile.png`) |
| 모임 탭 | ✅ 서버에 만든 **"동창회 송년회 · 2명 참여 중 · 소은(방장), 민수"** 표시 (`05_rooms_from_server.png`) |
| 모임 상세 | ✅ 공유 캘린더 / 일정 조율 / 공지·투표 / 정산 장부 탭 정상 (`06_room_detail.png`) |
| 캘린더 탭 | ✅ 정상. 첫 방문 시 표시 설정 시트가 뜨는 건 기존 동작 |
| 대시보드 (카테고리 0개 새 계정) | 헤더 버튼만 보이고 본문이 비어 있음 — **기존 동작** (대시보드 코드 변경 없음). 실제 흐름에서는 온보딩에서 카테고리를 먼저 고른다 |

**확인하지 못한 것 (솔직하게)**
- **실제 휴대폰/에뮬레이터 빌드(Android APK, iOS)는 돌려보지 않았다.** 카카오·네이버 SDK의 네이티브 설정이 실제 기기에서 동작하는지는 키를 발급받은 뒤 기기에서 확인해야 한다.
- 구글·카카오·네이버 **실제 로그인 성공**은 키가 없어서 확인하지 못했다. 서버의 토큰 검증 로직은 단위 테스트(실제 RSA 서명 / 가짜 API 서버)와 실제 플랫폼 API 거부 응답으로 확인했다.

### 13-3. 현재 상태 정리

- **백엔드:** 테스트 39/39, 실서버 시뮬레이션 79/79
- **Flutter:** analyze 에러 0, 웹 릴리스 빌드 성공, 테스트 396 통과 (실패 44는 원래부터 실패하던 것과 동일, 새 실패 0)
- **실행 중:** 백엔드 서버 `localhost:8080` (MariaDB `127.0.0.1:3307`)
- **DB에 남아 있는 테스트 계정** (전부 지워도 됨)
  - 시뮬레이션: `sim_*@haruchip.com`
  - 보안 점검: `probe_*@t.com`. 닉네임을 "하루칩운영자"로 바꾼 계정, 커플방 `couple_7_9` 포함
  - 렌더링: `render_soeun@`, `render_friend@haruchip.com`
- **git commit:** 하지 않았다

---

## 14. 보안 리뷰 16건 전부 수정 (2026-12-01)

상세 수정표: `haruchip-backend/docs/security-review-2026-12-01.md` 맨 아래 "수정 결과"

### 14-1. 무엇이 바뀌었나 (쉽게)

| 전에는 | 이제는 |
|---|---|
| 차단한 전 연인이 커플 공유방을 계속 보고 고칠 수 있었다 | 차단·친구 삭제하는 순간 상대는 공유방에서 빠진다 |
| 비밀번호를 무한히 틀려볼 수 있었다 | 같은 계정 5번 틀리면 15분 잠금, IP·사용자별 시도 횟수 제한 (초과 시 429) |
| 카카오 앱 ID가 비어 있으면 다른 앱 토큰도 통과 | 앱 ID가 없으면 카카오 로그인 거부 |
| 네이버 토큰은 어느 앱 것인지 확인 안 함 | 네이버 토큰 검증 API로 하루칩 Client ID 일치 확인 |
| 탈퇴 후 30분간 남은 토큰으로 글을 쓸 수 있었다 | 탈퇴 즉시 모든 요청 거부, 모임방에서도 빠짐 |
| 소셜 로그인은 약관 동의 기록 없이 계정 생성 | 처음 가입할 때 약관 동의를 같이 보내야 계정이 만들어짐 |
| 방장이 "내보내기" 해도 서버엔 멤버로 남음 | 내보내기·방장 위임·부방장 지정·초대코드 폐기가 서버에 반영됨 |
| 아무 외부 URL이나 프로필 사진으로 등록 가능(보는 사람 IP 추적) | 내가 하루칩에 올린 사진만 가능 |
| 사진에 위치정보(GPS)가 그대로 저장 | 저장 전에 위치정보 등 메타데이터 제거 (화질 그대로) |
| 1글자 검색으로 회원 목록 훑기 가능 | 2글자 이상만 |
| "하루칩운영자" 같은 닉네임을 API로 우회해 등록 가능 | 서버도 금칙어 검사 |
| 아주 큰 요청 본문으로 서버 메모리 고갈 가능 | JSON 1MB 상한, 업로드 하루 50장·총 500MB |
| 로그인 기록 IP를 헤더로 위조 가능 | 실제 접속 IP만 기록 |
| 앱 릴리스 빌드가 주소 누락 시 평문 HTTP로 접속 | HTTPS 주소가 없으면 앱이 바로 멈춤 (배포 실수 방지) |
| 지하철 등에서 네트워크가 끊기면 로그아웃됨 | 서버가 거부할 때만 로그아웃 |

### 14-2. 새 서버 API

| 메서드 | 경로 | 권한 |
|---|---|---|
| DELETE | `/api/rooms/{id}/members/{uid}` | 방장(누구나) / 부방장(일반 멤버만) |
| PUT | `/api/rooms/{id}/members/{uid}/role` `{"role":"SUB_HOST"\|"MEMBER"}` | 방장 |
| POST | `/api/rooms/{id}/host` `{"newHostUid":"12"}` | 방장 |
| DELETE | `/api/rooms/{id}/invite-code` | 방장·부방장 |
| DELETE | `/api/shared-rooms/{code}/members/{uid}` | 공유방을 만든 사람 |

**새 에러 코드**

| code | 의미 |
|---|---|
| C006 | 요청이 너무 많음 (429) |
| A011 | 로그인 잠금 |
| U006 | 내 사진이 아닌 프로필 이미지 |
| U007 | 금칙어 닉네임 |
| R005 | 방 멤버 없음 |
| R006 | 방장·같은 권한은 못 내보냄 |
| FL04 | 업로드 한도 초과 |

**바뀐 규칙**
- 소셜 신규 가입에는 `serviceTermsAgreed`·`privacyPolicyAgreed`가 필요하다. 없으면 400 U003.
- 서버 환경변수 `NAVER_CLIENT_ID`가 추가됐다.

### 14-3. 검증 결과

| 항목 | 결과 |
|---|---|
| 백엔드 테스트 | **61 / 61 통과** (보안 회귀 테스트 16개 추가: `SecurityFixesIntegrationTest`, `RateLimitIntegrationTest` 등) |
| 실서버 시뮬레이션 | **90 / 90 통과** (잠금, 1글자 검색, 외부 URL 거부, 금칙어, 내보내기, 차단 후 공유방, 탈퇴 토큰, 사진 위치정보 제거 등 11개 추가) |
| 리뷰 때 재현 스크립트 재실행 | 탈퇴 토큰 200→**403**, 전 파트너 공유방 200→**404**, 30회 실패 무제한→**429**, 외부 URL 저장→**400**, 1글자 검색 5건→**0건**, 금칙어 200→**400** |
| Flutter 테스트 (3.50.1) | **402 통과 / 44 실패** — 원래 코드(3.50.1)도 394 통과 / 44 실패, 실패 목록 동일, **새 실패 0**, 새 테스트 8개 통과 |
| Flutter analyze | 에러 0 (info 242개는 Flutter 3.50의 `material.dart` 사용 중단 안내 — 프로젝트 전체 공통, 이번 작업과 무관) |
| 웹 릴리스 빌드 | 성공 (HTTPS 주소 주입) |

### 14-4. 팀 확인이 필요한 것

- **탈퇴한 방장의 방**
  - 지금은 가장 먼저 들어온 멤버에게 방장을 넘기고, 아무도 없으면 방을 삭제한다.
  - CLAUDE.md ⑤ "새 정책은 사람 확인" 대상이라 임시로 정했다. 바꾸려면 `AccountCleanupService` 한 곳만 고치면 된다.
- **시도 횟수 제한 숫자** (로그인 IP당 분당 20회 등)
  - 서비스해 보면서 `application.yml`의 `haruchip.rate-limit.*`로 조정한다.
  - 서버를 여러 대로 늘리면 Redis 기반으로 바꿔야 한다.
- **네이버 토큰 검증 API 응답 형식**은 키 발급 후 실제 로그인 1번으로 확인한다 (§15).
- **사진 공개 범위:** "URL 알면 공개" 유지 여부.
- **Flutter 3.50 안내:** `package:flutter/material.dart` → `package:material_ui` 전환이 필요하다. 프로젝트 전체 작업이라 이번엔 하지 않았다.

### 14-5. 정리

- 로컬 DB에 `shared_sync_rooms.owner_id` 컬럼을 추가했다 (`ALTER TABLE`). `docs/schema.sql`도 다시 생성했다.
- 백엔드 서버는 작업 후 종료했다. 다시 켜려면 §10-2를 본다.

---

## 15. 소셜 로그인 키 발급 가이드

> **먼저 할 일: 앱 ID(패키지명/번들 ID)부터 정하기**
> - 지금 앱 ID가 `com.example.haruchip`이다. 스토어 출시와 각 플랫폼 등록에는 `com.example`을 쓸 수 없다.
> - 예를 들어 `com.haruchip.app`처럼 정하고, `android/app/build.gradle`의 `applicationId`와 Xcode의 Bundle Identifier를 바꾼 뒤 아래 등록을 한다.

### 15-1. 카카오 — <https://developers.kakao.com>

1. 로그인 → **내 애플리케이션** → **애플리케이션 추가하기** (앱 이름: 하루칩)
2. **앱 설정 > 앱 키**
   - **네이티브 앱 키** → 앱에 넣는다.
   - 같은 화면 상단의 **앱 ID**(숫자) → 서버 `KAKAO_APP_ID`에 넣는다.
3. **앱 설정 > 플랫폼**
   - **Android:** 패키지명 + 키 해시. 디버그 키 해시는 아래 명령으로 구한다.
     ```bash
     keytool -exportcert -alias androiddebugkey -keystore ~/.android/debug.keystore -storepass android -keypass android | openssl sha1 -binary | openssl base64
     ```
   - **iOS:** 번들 ID
4. **제품 설정 > 카카오 로그인** → 활성화 **ON**
5. **카카오 로그인 > 동의항목**
   - 닉네임, 프로필 사진: 필수/선택 동의
   - 카카오계정(이메일): 비즈 앱 전환이 필요할 수 있다. 없어도 로그인은 된다.
6. **넣는 곳**
   - `android/social.properties` → `KAKAO_NATIVE_APP_KEY=`
   - `ios/Flutter/Secrets.xcconfig` → `KAKAO_NATIVE_APP_KEY =`
   - `env/dev.json` → `"KAKAO_NATIVE_APP_KEY"`
   - 백엔드 `.env` → `KAKAO_APP_ID=`

### 15-2. 네이버 — <https://developers.naver.com/apps>

1. 로그인 → **Application > 애플리케이션 등록**
2. **사용 API:** 네이버 로그인
   - 제공 정보: 회원이름 또는 별명, 프로필 사진, 이메일
3. **환경 추가**
   - **Android:** 패키지명, 다운로드 URL (개발 중엔 아무 URL)
   - **iOS:** 번들 ID, **URL Scheme** (예: `haruchipnaver`)
4. 등록 후 **Client ID / Client Secret**을 확인한다.
5. **검수 전에는 "멤버관리"에 등록한 네이버 아이디만 로그인할 수 있다.** 테스트할 팀원 아이디를 추가한다.
6. **넣는 곳**
   - `android/social.properties` → `NAVER_CLIENT_ID=`, `NAVER_CLIENT_SECRET=`, `NAVER_CLIENT_NAME=하루칩`
   - `ios/Flutter/Secrets.xcconfig` → 위 3개 + `NAVER_URL_SCHEME = haruchipnaver`
   - 백엔드 `.env` → `NAVER_CLIENT_ID=` (Client ID만. **Secret은 서버에 필요 없다**)
7. 키를 넣은 뒤 실제 네이버 로그인을 1번 해서 서버 로그를 확인한다 (§14-4 네이버 검증 API 형식).

### 15-3. 구글 — <https://console.cloud.google.com/apis/credentials>

1. 상단 프로젝트 선택에서 **haruchip-6a5aa**를 고른다.
   - 예전 Firebase가 만든 Google Cloud 프로젝트를 그대로 쓴다.
   - Firebase 기능은 안 쓰지만 OAuth 클라이언트는 여기 있다.
2. **OAuth 동의 화면**에서 앱 이름, 지원 이메일, 테스트 사용자를 설정한다. 출시 전엔 "테스트" 상태여도 된다.
3. **사용자 인증 정보 > 사용자 인증 정보 만들기 > OAuth 클라이언트 ID**
   - **Android:** 패키지명 + SHA-1. SHA-1은 아래 명령으로 구한다.
     ```bash
     keytool -list -v -keystore ~/.android/debug.keystore -alias androiddebugkey -storepass android
     ```
   - **iOS:** 번들 ID → 발급된 클라이언트 ID를 `env/dev.json`의 `GOOGLE_IOS_CLIENT_ID`에 넣는다.
     - Info.plist의 URL 스킴은 그 ID를 뒤집은 값(`com.googleusercontent.apps.…`)으로 바꾼다.
   - **웹:** 이미 있다 (`932846129523-thk0…`). Android 로그인에서 `serverClientId`로 쓴다.
4. **넣는 곳:** 백엔드 `.env` → `GOOGLE_CLIENT_IDS=웹클라이언트ID,iOS클라이언트ID` (쉼표로 구분)

### 15-4. 다 넣은 뒤

```bash
# iOS 네이티브 SDK 설치
cd Haruchip-main/ios && pod install && cd ..

# 앱 실행 (env/dev.json 에 서버 주소·키)
flutter run --dart-define-from-file=env/dev.json

# 서버 실행
cd ../haruchip-backend && set -a && source .env && set +a && ./gradlew bootRun
```

- 키 파일 4개는 전부 git에 올라가지 않는다: `social.properties`, `Secrets.xcconfig`, `env/dev.json`, 백엔드 `.env`
- 팀원에게는 카톡 등 비공개 채널로 전달한다 (CLAUDE.md §3).

---

## 16. 인계 정리 (2026-12-01)

다음 세션용 인계서를 **`HANDOFF.md`**(이 파일과 같은 폴더)에 따로 만들었다. 다음 작업은 그 파일부터 읽고 시작한다.

- **절대 규칙:** 건드리면 안 되는 파일·DB·환경, 커밋 금지, 비밀값 출력 금지, 기준선 테스트 숫자
- **확정된 결정:** 앱 ID는 `com.haruchip.app` (사용자 확정, 아직 미적용)
- **다음 할 일 순서**
  - P1 앱 ID 변경
  - P2 남겨 둔 위험 2건 (순번 회원 ID → UUID 공개 ID, 사진 공개 URL → 서명 URL)
  - P3 운영 DB (Flyway, Docker, 로컬 리허설)
  - P4 사용자 직접 할 일 (키 발급)
- **팀 결정 대기 목록**, 이미 겪은 함정 목록

---

## 17. 앱 ID·공개 회원번호·사진 권한·운영 DB 정비 (2026-12-01)

### 무엇을 / 왜

- **앱 ID 변경 완료:** Android/iOS/macOS/Linux를 `com.haruchip.app`으로 변경하고 Windows 회사/저작권도 `haruchip`으로 정리했다. MainActivity의 경로와 package도 이동했다. 앱 소스·설정의 `com.example` 잔여는 0건이다. 소셜 콜백 스킴은 키/개발자센터 설정 기반이며 새 앱 ID로 키를 등록하는 일은 P4에 남겼다.
- **외부 회원번호를 UUID v4로 전환:** 순번으로 다른 회원번호를 추측하거나 가입 규모를 짐작하는 문제를 줄인다. API와 JWT sub에 UUID를 쓰고 내부 숫자 PK/FK는 유지한다. 친구/방/댓글/일정 참여자/공유방 코드에서도 숫자 회원번호를 외부로 내보내지 않는다. 기존 커플방 코드는 DB에 유지하고 외부 경계에서 UUID 코드로 바꾼다. 기존 숫자 sub 토큰은 무효가 되어 다시 로그인해야 한다.
- **기존 DB 보존:** 사전 백업 후 `users.public_id`만 추가·무작위 값 채우기·NOT NULL/UNIQUE를 적용했다. 16개 기존 테이블의 행 수와 회원 26명 보존을 확인했다. 이후 시뮬레이션이 새 테스트 데이터를 추가했으며 삭제하지 않았다. 백업은 백엔드 `backups/before-public-id-*.sql`에 600 권한으로 보관하고 git에서 제외했다. 내용 출력·공유·커밋 금지.
- **사진 주소만으로 접근 불가:** 소은이 “복사한 주소도 로그인·권한 확인 필수”를 선택했다. 따라서 1시간 서명 링크 대신 매 요청 로그인/권한 검사로 변경했다. 프로필은 본인/현재 친구만, 일반 사진은 본인/사진이 공유된 방의 현재 멤버만 볼 수 있다. 비로그인 401, 권한 없음 404. 다른 멤버가 남의 개인 사진을 임의로 방에 공유하지 못하게 서버에서 업로더도 확인한다. 프로필 사진은 비친구 검색 결과에서 숨긴다.
- **앱 사진 요청 인증:** 이미지 바이트도 기존 Dio 인증·토큰 갱신 경로로 받는다. 외부 호스트/포트/사용자정보 URL에 토큰을 보내지 않으며 리다이렉트도 막는다. 서버 no-store, 영구 디스크 캐시 미사용. 화면 디자인과 레이아웃은 유지한다. 이미 본 사진이나 스크린샷을 회수하는 기능은 아니다.
- **운영 DB 준비:** Flyway core/mysql, V1(기존 16개 테이블)/V2(UUID)를 추가했다. prod는 Flyway → validate, H2는 Flyway 비활성화, local의 기존 update 설정은 유지했다. 운영 리허설에서는 자동 변경 없이 validate를 사용했다.
- **별도 DB 리허설:** 기존 MariaDB 3307의 `haruchip`과 별개로 `haruchip_prod_test`를 만들었다. 앱 계정은 CRUD만, DDL은 별도 마이그레이션 계정에만 부여했다. 새 비밀값은 `.env.prod-test`(600, git 제외)에만 저장했다. 준비 스크립트는 기존 DB/계정/비밀파일이 있으면 덮어쓰지 않는다.
- **배포 묶음:** `haruchip-backend/deploy/`에 Java 21 non-root Dockerfile, MariaDB 11.4 compose, DB/업로드 볼륨, 내부 DB 네트워크, 계정 초기화, 백업 스크립트, 새 DB 복원 및 HTTPS 체크리스트를 작성했다. 실제 클라우드 가입/결제/배포는 하지 않았다.
- **운영 검사 문제 수정:** MariaDB의 JSON이 JDBC에서 LONGVARCHAR로 표시되어 validate가 실패했다. 운영 전용 dialect에서 JSON/LONGVARCHAR 동등성만 인정하도록 수정했다. JSON_VALID 제약, 다른 컬럼/타입 검사, validate는 유지한다.

### 사용자 결정과 범위

- 프로필 사진: “친구에게만 공개”. 본인은 계속 볼 수 있다.
- 복사된 사진 주소도 “로그인·권한 확인 필수”. 서명 URL 만료 시간을 따로 정할 필요가 없다.
- 일반 사진: “본인·현재 공유방 멤버만” 승인.
- 기존 데이터 보존 UUID/별도 DB 생성 승인. 새 UUID의 빈값/중복 방지 설명 후 “데이터 관리에 용이한대로” 승인. 이 승인은 이번 public_id 컬럼 작업에만 적용하며 다른 스키마 변경은 앞으로도 먼저 확인한다.
- 탈퇴 방장 처리, 영구 파기, 소셜 계정 자동 연결 등 다른 미정 정책은 바꾸지 않았다.

### 검증 결과

| 항목 | 결과 |
|---|---|
| 백엔드 전체 테스트 | **66/66 통과**. UUID/JWT·타인 접근·사진 권한/공유 동의·차단/강퇴·DB JSON 호환 검증 추가 |
| 기존 로컬 DB 실서버 시뮬레이션 | **97/97 통과** (기존 90개 + 공개 ID/사진 권한 시나리오) |
| 별도 운영 DB 실서버 시뮬레이션 | **97/97 통과**, Flyway V1/V2 이력과 validate 성공, 앱 계정에 DDL 권한 없음 확인 |
| Flutter 전체 테스트 | **404 통과/44 실패**. 이번 작업 전 직접 실행한 402/44와 실패 이름까지 동일, 새 실패 0. 기존 테스트 삭제/skip 없음 |
| Flutter analyze | 에러 0. 기존 material.dart 안내 및 기존 테스트 unused import 등 243건, 변경 코드의 새 경고 없음 |
| JAR / 스키마 | `./gradlew bootJar`, `exportSchema` 성공, `docs/schema.sql` 갱신 |
| 네이티브 설정 | AndroidManifest XML, iOS/macOS 프로젝트·plist 문법 정상. 실기기 빌드·실제 소셜 로그인은 P4 |
| Docker | compose 설정/초기화·백업 셸 문법 통과. 실제 최종 이미지 검증 결과는 아래 후속 기록 참조 |

보안 점검: `haruchip-backend/docs/security-public-ids-files.md`. 배포/리허설 재실행 안내: `haruchip-backend/deploy/README.md`.

원래 키 파일 4개는 열람/출력/수정하지 않았다. 백엔드 `.env`는 인계서에서 허용한 source 방식으로 서버 실행 환경변수에만 사용했다. MySQL 3306과 MariaDB 포트 설정은 유지했다. 커밋·푸시는 하지 않았다.


### §17 후속: Docker 최초 배포·백업 검증

- 최종 `haruchip-deploy-verified` 프로젝트에서 **MariaDB 11.4.14 + Java 21 non-root(UID 999)**, utf8mb4_unicode_ci, Flyway V1/V2, Hibernate validate를 확인했다. 실제 API 시뮬레이션 **97/97 통과**.
- 초기 리허설에서 발견한 계정 초기화 중단 문제를 수정했다. 엄격한 셸 옵션은 subshell로 제한하고 SQL 함수에 DB 인자를 명시했다. macOS bind mount의 스크립트 실행 권한 문제는 공식 MariaDB 기반 `Dockerfile.db` 안에 644로 복사해 해결했다. 새 빈 볼륨에서 첫 초기화부터 다시 검증했다.
- 제공한 백업 스크립트로 실제 DB/업로드 백업을 생성하고 gzip/tar 유효성을 확인했다. 백업 및 새 비밀파일은 600, git 제외. 내용을 출력하지 않았다.
- Flutter 실패 44개 이름은 `haruchip-backend/docs/flutter-test-baseline-2026-12-01.json`에 보존했다.
- 로컬/운영 DB 리허설 서버와 Docker 검증 컨테이너는 모두 종료했다. 호스트 MariaDB 3307과 기존 MySQL 3306은 유지했다. Docker 리허설 세 프로젝트의 데이터 볼륨은 삭제하지 않았다. 초기화 실패 프로젝트의 볼륨 정리도 삭제 승인을 별도로 받는다.
- 실제 클라우드 서버 생성·결제·키 발급·실기기 로그인은 하지 않았다. 다음 작업은 HANDOFF.md의 P4와 실제 서버 선택이다. 커밋·푸시 없음.

- Docker Desktop은 검증을 위해 잠시 실행한 뒤 작업 전처럼 종료했다. Docker 볼륨과 호스트 MariaDB 데이터/설정은 보존했다.


## 18. 카카오 키 직접 입력 파일 준비 (2026-12-01)

- 무엇을: 사용자 요청으로 실제 설정 파일이 없음을 확인하고 `env/dev.json`, `android/social.properties`, `ios/Flutter/Secrets.xcconfig`를 각 예시에서 새로 생성했다. 카카오 키 칸은 비워 두었다.
- 왜: 사용자가 키를 채팅으로 보내지 않고 편집기에서 직접 입력하도록 준비했다. 실제 키 파일의 내용은 읽거나 출력하지 않았다.
- 검증: 세 경로 모두 git 제외 확인, 새 파일은 처음부터 권한 600으로 생성. 앱 코드 변경 및 커밋/푸시 없음. 입력 후 앱·서버 재실행과 실제 로그인 검증은 별도 진행한다.


## 19. dev.json 네이버 항목만 추가 (2026-12-01)

- 무엇을: 사용자 요청으로 `dev.json`에 NAVER_CLIENT_ID, NAVER_CLIENT_SECRET, NAVER_CLIENT_NAME, NAVER_URL_SCHEME의 없는 항목만 추가했다. 실제 키와 스킴은 비워 두고 이름 기본값은 하루칩이다.
- 왜: 사용자가 전체 설정 통합을 중단하고 JSON의 네이버 항목 추가만 요청했다. Android/iOS 네이티브 키 읽기 방식은 그대로이며 네이버 실제 로그인에는 기존 네이티브 설정도 필요하다.
- 검증: 비밀값을 출력하지 않고 JSON 문법 및 기존 모든 값 보존을 확인했다. 기존 Google Client ID는 원래 코드/예시에서 가져온 값이며 사용자 콘솔 소유권은 확인되지 않았다. 이번에는 변경하지 않았다. 앱 코드 변경 및 커밋/푸시 없음. 화면 확인용 Chrome 실행 명령을 안내했다.


## 20. 시작 시 로그인 필수 흐름 (2026-12-01)

### 무엇을 / 왜

- 사용자 지시: 앱을 시작할 때 로그인해야 다음 단계로 넘어가도록 한다.
- 미인증 시작 경로를 스플래시 → 로그인으로 변경했다. 기존 서버 미연결 시 게스트로 진행하던 분기를 제거하고 오류 안내 후 로그인 화면에 머물게 했다.
- 로그인 버튼을 선택하면 가입에 필요한 필수 약관을 명시적으로 확인한다. 약관을 취소하거나 소셜 인증/서버 로그인이 실패하면 다음 화면으로 이동하지 않는다. 로그인 성공 후 권한 안내 → 카테고리 선택으로 이어진다.
- 권한 안내 화면을 직접 열어도 미인증 상태에서는 카테고리 대신 로그인 화면으로 연결한다. 로그인 성공 콜백도 실제 인증 세션이 있을 때만 실행한다. 기존 유효 세션의 로그인 유지·홈 진입은 유지했다.
- 화면 색상/레이아웃과 도메인 기능은 유지했고, CLAUDE.md의 온보딩 순서를 새 요구에 맞췄다. 실제 키 파일은 열람/수정하지 않았다.

### 검증 결과

- 로그인 관련 화면 테스트 9개 통과: 최초 로그인 화면, 서버 미연결 우회 차단, 권한 화면 우회 차단, 약관 취소, 인증 실패, 서버 인증 성공 후 다음 단계. 기존의 게스트 통과를 기대하던 테스트는 새 요구에 맞게 차단을 검증하도록 수정했으며 삭제/skip하지 않았다.
- Flutter 전체 **409 통과/44 실패**. 기존 실패 이름 44개와 동일, 새 실패 0.
- 백엔드 **66/66**, 실제 서버 시뮬레이션 **97/97** 통과. 검증용 서버는 종료했고 MariaDB는 유지했다. 시뮬레이션 데이터는 삭제하지 않았다.
- Flutter analyze 에러 0. 기존 material.dart 안내 및 기존 테스트 unused import 경고 유지, 새 경고 없음.
- OWASP 자체 점검: 비인증 UI 우회 제거 및 이동 직전 세션 재확인, 인증 실패/취소 시 차단, 약관 자동 동의 없음, 서버 API의 기존 권한 검증 유지. 시크릿/암호화/SQL/외부 호출·의존성 설정 변경 없음.
- 실제 소셜 키로 휴대폰 로그인 성공은 P4에 남아 있다. 커밋/푸시 없음. 실행 중 Flutter는 대문자 R로 재시작하면 최초 흐름을 다시 확인할 수 있다.


## 21. 작업 보관용 커밋·푸시 요청 (2026-12-02)

- 사용자 요청: “일단 이거 push 해두자.” 현재 Firebase 제거/백엔드 전환, 로그인 3종, UUID/사진 접근 제어, 앱 ID, 배포/마이그레이션 및 로그인 필수 흐름을 새 feature 브랜치에 보관한다. main에 직접 커밋/푸시하지 않는다.
- 브랜치: `feature/haruchip-backend-auth-20261202`. 실제 키 파일, 운영/리허설 비밀파일, 업로드/DB 백업, IDE 컴파일 산출물(bin/), 개인 루트 .vscode 설정은 포함하지 않는다. 백엔드 bin/ 제외 규칙을 추가했다.
- 검증: 마지막 앱 코드 기준 백엔드 66/66, 실제 서버 시뮬레이션 97/97, Flutter 409 통과/기존 실패 44개 동일. 이번 보관 준비는 제외 규칙/기록만 변경했고, 키 파일 내용은 읽거나 출력하지 않았다. 커밋 대상에 금지 파일이 없으며 비밀키/인증 토큰 패턴 검사 및 소스 diff 형식 검사를 통과했다. 자동 생성 SQL의 후행 공백과 공식 gradlew.bat의 CRLF는 보존했다. 이미 리허설 DB에 적용한 Flyway V1은 체크섬 보존을 위해 공백도 변경하지 않았다.
- 남은 제한: Chrome용 카카오 로그인은 구현되지 않았다. 설치된 SDK 2.1.0에서 현재 모바일용 loginWithKakaoAccount 호출은 웹 미지원이다. 실제 소셜 로그인에는 사용자 키/플랫폼 등록 및 Android/iOS 검증이 필요하고 기존 Google Client ID의 사용자 콘솔 소유권도 아직 미확인이다. 본 스냅샷은 운영 출시 승인이나 실제 서버 배포가 아니다.


### §21 후속: 푸시 대상 변경 (2026-12-02)

- 로컬 커밋 `10be291` 생성 후 origin(kimsoyoung000/Haruchip) 푸시는 GitHub 403으로 거부됐다. 로그인 계정 ssoeun-y에 원본 저장소의 push 권한이 없음은 연결된 GitHub 메타데이터에서도 확인했다.
- 사용자가 대체 대상 `https://github.com/ssoeun-y/Haruchip_soeun`을 명시적으로 지정했다. 해당 저장소의 push 권한을 확인했다. 원래 origin은 유지하고 soeun 원격을 추가해 같은 feature 브랜치로 보관한다. 기존 main은 덮어쓰거나 강제 푸시하지 않는다.
- 실제 키·데이터·백업 제외와 기존 검증 결과는 그대로다. 루트 .vscode는 개인 설정으로 미포함.

## 22. Windows PC 환경 준비 + 팀 결정 기록 + main 교체 (2026-12-02)

- 무엇을:
  - 로컬 `main`을 `feature/haruchip-backend-auth-20261202`로 교체 (소은 지시: "어차피 이걸로 update"). 폴더 구조가 달라(`Haruchip-main/Haruchip-main/`) 일반 merge는 충돌 수십 건이라 중단 후 교체. 교체 전 main(`c1d0f72`)은 태그 `backup/main-before-overwrite-20261202`로 보존하며 `origin/integrate/kim-ui`에도 남아 있다. `c1d0f72`의 계정 데이터 저장 파일(user_session, user_data_remote, user_scoped_local_store)이 새 구조에 있음을 확인.
  - Windows PC에 JDK 21, MariaDB 13.1(서비스, **3306**), Android Studio 설치. 빈 `haruchip` DB와 계정, 이 PC용 키 파일 3개(git 제외) 생성. 백엔드 기동 확인. 에뮬레이터는 BIOS 가상화(SVM) 꺼짐으로 미기동.
  - 소은 지시: 앞으로 작업 기록·결정은 **soyung.md에만** 남긴다 (HANDOFF.md는 수정하지 않음).
  - 팀 결정 (HANDOFF §5의 미정 항목, 2026-12-02 소은 확정):

    | 항목 | 결정 | 구현 상태 |
    |---|---|---|
    | 탈퇴한 방장의 방 | 현행 유지 — 가장 먼저 들어온 멤버에게 위임, 없으면 방 삭제 | 구현됨 (`AccountCleanupService`) |
    | 탈퇴 회원 데이터 영구 파기 | 탈퇴 **15일 이후** 영구 파기 | 미구현 — 파기 배치 필요 |
    | 같은 이메일 소셜/이메일 계정 | **자동 연결** | 미구현 (`AuthService`). 계정 탈취 방지를 위해 양쪽 모두 제공자가 인증한 이메일일 때만 연결, 테스트 2개 이상 (CLAUDE.md §9) |
    | 로그인 기록 보관 | **30일** | 미구현 — 삭제 배치 필요 |

  - 범위 결정: 위젯은 **해야 함**. 외부 캘린더 연동은 **Google, Naver** 두 가지.
  - 다음 우선순위: 로그인 확인 → 카테고리·일정·휴지통 CRUD API (서버 `haruchip-backend`에 추가 + 앱 연동) → 서버 배포 → TASK.md A/B/C.
- 왜: 다른 PC에서도 개발을 이어가기 위해, 그리고 미정 정책을 확정해 다음 구현 범위를 정하기 위해.
- 검증 결과: 코드 변경 없음(문서만). 백엔드 기동·DB 테이블 16개 생성 확인. 실제 소셜 로그인은 아직 미확인(기기 없음). 정책 4건 중 3건(15일 파기, 자동 연결, 30일 보관)은 아직 미구현.
- 정정: 처음에 "카테고리·일정 API가 없어 데이터가 폰에만 남는다"고 보고했으나 틀렸다. §23-1 참고.

## 23. 현재 상태 감사 리포트 — 고친 것 / 못 고친 것 (2026-12-02)

TASK.md §1 형식. 분류: **[구현됨] [부분구현] [미구현] [버그]**. 코드를 직접 읽고 판정했다(이 PC에서 실기기 실행은 못 함).

### 23-1. 데이터 저장 (카테고리·일정·휴지통)

| 항목 | 상태 | 근거 |
|---|---|---|
| 로그인 계정에 데이터 저장·복원 | **[구현됨]** | 앱이 목록 전체를 JSON 한 덩어리로 `PUT /api/users/me/app-data/{key}`에 저장 (`lib/services/storage/user_data_remote.dart`, 키: `haruchip.categories.v1`, `haruchip.plans.v1`, `haruchip.trash.v1` 등). 다른 기기 로그인 시 복원됨 |
| 항목별 DB 테이블 (`categories`, `schedule_items`, `trash_items`) | **[부분구현]** | 엔티티·Repository만 있고 API·앱 연동 없음 → 테이블은 비어 있음 |
| 두 기기 동시 수정 | **[버그 위험]** | 덩어리 저장이라 나중에 저장한 기기가 목록 전체를 덮어씀 |
| 종류별 용량 | 제한 | 900KB 초과 시 서버 저장을 건너뜀 (로컬엔 남음) |

→ 소은 지시: **항목별 API로 바꿀 수 있는 건 바꾼다.** 계획은 §23-6.

### 23-2. A. 설정

| 항목 | 상태 | 근거 / 메모 |
|---|---|---|
| 계정 연동 상태 표시 | **[구현됨]** | 실제 로그인한 방식만 '연동됨' (카카오·네이버·구글, 애플 제거) — `settings_screen.dart` |
| 연동 **해제** | **[미구현]** | 표시만 있음 |
| 캘린더 동기화 주기 | **[부분구현]** | 주기 옵션(실시간/1시간/앱 실행 시/수동) 모델만 있음 |
| 수동 동기화 버튼 | **[버그]** | 0.9초 기다린 뒤 "성공적으로 동기화되었습니다"를 표시하지만 실제로는 아무것도 보내지 않음 (`settings_screen.dart` `_triggerManualSync`) |
| 백업/복원 | **[구현됨]** | JSON 클립보드 복사·파일 저장·붙여넣기 복원 |
| 푸시 알림 시간 (하루 브리핑) | **[부분구현]** | 시간 선택 UI만. 알림 패키지(`flutter_local_notifications` 등) 없음 → 실제 알림 안 옴 |
| 휴지통 30일 복구 | **[구현됨]** (앱) / 서버 자동 파기 **[미구현]** | `lib/features/trash/*`, 서버 `TrashItemRepository`엔 조회만 |
| 숨김 카드 복구 | **[구현됨]** | `hidden_categories_screen.dart` |
| 탈퇴 안내 문구 | **[버그]** | "즉시 영구 삭제되며 복구할 수 없습니다"라고 안내하지만, 서버는 Soft Delete만 하고, 확정 정책은 **15일 후 파기** → 문구와 정책 불일치 |

### 23-3. B. 위젯

| 항목 | 상태 | 근거 |
|---|---|---|
| 앱 안 위젯 미리보기 (잠금 1x1 / 홈 2x2 / 홈 4x2) | **[구현됨]** | `lib/features/widgets/screens/widget_simulator_screen.dart` (540줄) — 앱 화면 속 모형 |
| **실제 홈·잠금화면 위젯** | **[미구현]** | `home_widget` 패키지 없음, Android `AppWidgetProvider`·`res/xml` 위젯 정의 없음, iOS WidgetKit 확장 없음 |
| 위젯 아이콘/사진 사용자 지정 | **[미구현]** | 소은 요청: 아이콘을 사용자가 고르고, 사진도 가능하게 |

필요한 네이티브 작업:
- Flutter: `home_widget` 패키지로 앱 → 위젯 데이터 전달 (D-Day 목록, 선택 아이콘 키, 사진 파일 경로)
- Android: `AppWidgetProvider` + 레이아웃 XML (2x2, 4x2). 잠금화면 위젯은 Android에 표준이 없음 → iOS 전용
- iOS: WidgetKit 확장 타깃 + App Group (Mac·Xcode 필요). 잠금화면은 iOS 16+ accessory 위젯
- 사진: 앱에서 고른 사진을 위젯이 읽을 수 있는 공유 폴더에 축소 저장 (서버 사진은 로그인 인증이 필요해서 위젯이 직접 못 받음 → 로컬 사본 사용)
- 아이콘: 기존 하루칩 아이콘 117개(`assets/icons/simple`, `line`, SVG) 재사용. 네이티브 위젯은 SVG를 직접 못 그려서 PNG로 변환해 넣거나 앱이 그려서 이미지로 넘김

### 23-4. C. 외부 캘린더 (구글·네이버 — 소은 확정)

| 항목 | 상태 | 근거 |
|---|---|---|
| 구글/네이버 전송 | **[버그]** | `lib/services/calendar/external_calendar_push_service.dart` — 실제 API를 호출하지 않고 payload를 로그로 찍은 뒤 가짜 이벤트 ID로 **"성공적으로 자동 전송되었습니다"**를 반환. 사용자는 전송된 줄 앎 |
| 날짜·반복·알림 변환 로직 | **[부분구현]** | 종일/시간 분기, KST 포맷, RRULE, 구글 reminders.overrides 매핑은 코드에 있음 (단위 테스트 여부 별도 확인 필요) |
| OAuth 토큰·만료 갱신 | **[미구현]** | 캘린더용 권한(scope) 요청·토큰 저장·refresh 없음 |
| 대상 서브 캘린더 선택 | **[부분구현]** | 모델만 (`GoogleCalendarTarget`, `NaverCalendarTarget`) |

필요한 작업: 구글은 로그인 시 Calendar scope 추가 권한 요청 → Calendar v3 API 호출. 네이버는 캘린더 API 별도 신청·권한 필요. 키·콘솔 설정은 소은이 직접.

### 23-5. 아이콘 출처

- 지금 들어 있는 117개 SVG(`assets/icons/`)는 2026-11-25~26 김소영 커밋으로 추가됨. 단순한 손그림 형태 SVG이고 **라이선스·출처 표기 파일이 없음** → 출처 확인 필요 (직접 만든 거면 문제 없음).
- 무료·상업 이용 가능한 공개 아이콘 세트 (추가 후보):

  | 세트 | 라이선스 | 특징 |
  |---|---|---|
  | Lucide | ISC (표기 거의 불필요) | 라인 아이콘 1,500+, 현재 `line` 스타일과 비슷 |
  | Tabler Icons | MIT | 라인 5,000+ |
  | Phosphor | MIT | 라인/채움/듀오톤 등 6가지 굵기 |
  | Material Symbols | Apache 2.0 | 구글 공식, Flutter 기본 지원 |
  | Microsoft Fluent Emoji | MIT | 3D·플랫 이모지, 파스텔 `simple` 스타일과 어울림 |
  | OpenMoji / Twemoji | CC BY-SA / CC BY | **출처 표기 필수** (OpenMoji는 수정본 공유 조건도 있음) |

### 23-6. 고친 것 / 못 고친 것 (2026-12-02 기준)

| 구분 | 내용 |
|---|---|
| ✅ 고친 것 | main을 새 구조로 교체·push (§22), Windows PC에서 서버·DB 실행 환경 구축, 키 파일 형식 오류(`.env`에 JSON 붙여넣기) 수정, 팀 정책 4건 확정 기록 |
| ❌ 못 고친 것 (막힘) | 실제 카카오·구글 로그인 확인 — 이 PC BIOS 가상화 꺼짐 + 폰 없음. 소은이 BIOS에서 SVM 켜야 함 |
| ⏳ 미구현 (정책 확정, 구현 대기) | 탈퇴 15일 후 파기, 같은 이메일 계정 자동 연결(인증된 이메일만), 로그인 기록 30일 삭제 — 소은 지시로 이번엔 보류 |
| 🐞 발견한 버그 (아직 안 고침) | 외부 캘린더 가짜 성공 메시지, 수동 동기화 가짜 성공, 탈퇴 안내 문구 불일치 |
| 📋 다음 구현 계획 (소은 요청) | ① 항목별 API: 서버에 카테고리·일정·휴지통 CRUD + 변경분 동기화 API 추가(테스트 포함) → 앱은 기존 덩어리 저장 대신 항목별 저장으로 전환, 기존 덩어리 데이터는 첫 로그인 때 항목별로 옮김 ② 위젯: `home_widget` + Android 위젯 2종(2x2, 4x2), 아이콘 117개에서 선택 + 사진 선택 기능. iOS WidgetKit은 Mac에서 ③ 외부 캘린더 실제 연동 (구글 먼저) |
| 🔄 진행 (§24) | ① 중 **서버 API 완료**, 앱 전환은 아직. 외부 캘린더 "실제 전송 안 됨" 테스트로 확정 |

## 24. 항목별 API(서버) + 외부 캘린더 실제 전송 검증 (2026-12-02)

### 24-1. 무엇을

서버에 카테고리·일정·휴지통 **항목별 동기화 API**를 추가했다. 앱 모델의 `toJson()` 문서를 그대로 주고받는다. 모두 로그인 필수이고, URL에 uid를 받지 않아 **항상 토큰 주인의 것만** 다룬다.

| 메서드 | 경로 | 설명 | 응답 |
|---|---|---|---|
| GET | `/api/users/me/categories` | 내 카테고리 전체 (`isDeleted` 포함, 앱 목록 그대로) | `[CategoryModel 문서]` |
| PUT | `/api/users/me/categories/{id}` | 1개 저장 (없으면 생성, 있으면 전체 교체) | 저장된 문서 |
| PUT | `/api/users/me/categories` | 여러 개 저장 (최대 500개 — 기존 덩어리 데이터 이전용) | 204 |
| DELETE | `/api/users/me/categories/{id}` | 목록에서 완전히 제거 (없어도 204) | 204 |
| GET | `/api/users/me/schedules[?from=&to=]` | 내 일정 전체, 또는 기간과 겹치는 일정 (캘린더 월 보기) | `[PlanItem 문서]` |
| PUT/PUT/DELETE | `/api/users/me/schedules[/{id}]` | 위와 같음 | |
| GET | `/api/users/me/trash` | 휴지통 (최근 삭제순) | `[TrashItem 문서]` |
| PUT/PUT/DELETE | `/api/users/me/trash[/{id}]` | 위와 같음. 복구·영구삭제 시 DELETE | |

- 일정: 날짜·카테고리 등 조회용 값만 컬럼에 꺼내고 **문서 원본은 `detail` JSON에 통째로 보관** → 앱이 나중에 필드를 추가해도 손실 없음.
- 날짜: Dart `toIso8601String()` 그대로 받음. 로컬 시각은 그대로, `Z`/오프셋 표기는 그 표기의 시각으로 저장 — **시간대 변환을 하지 않아 날짜가 하루 밀리지 않음.** 응답도 Dart 형식(`2026-12-02T09:30:00.000`).
- 새 에러 코드: `D001` 다른 사용자가 이미 쓰는 항목 ID(409), `D002` 일괄 저장 500개 초과(400).
- **DB 구조 변경 없음** (기존 `categories`/`schedule_items`/`trash_items` 테이블 그대로) → Flyway 마이그레이션·승인 불필요.
- 파일: `global/common/ClientDocs.java`(검증·날짜 변환), `domain/{category,schedule,trash}/{controller,service}/*`, 엔티티 `replace*` 메서드, Repository 조회 메서드 추가.

### 24-2. 보안 점검 (CLAUDE.md §9)

| 항목 | 대응 |
|---|---|
| 1. 접근 제어 | uid를 URL·본문에서 받지 않음. 조회·삭제는 `findByIdAndUserId`. **항목 ID는 전체 테이블에서 유일**하므로, 다른 사용자가 같은 ID로 PUT하면 덮어쓰지 않고 409 (테스트로 확인) |
| 3. 인젝션 | JPA 파라미터 바인딩만 |
| 입력 검증 | ID 형식(영문·숫자·`._:-` 64자), 문자열 길이(컬럼 크기), 날짜 형식, 휴지통 종류(13종) → 잘못되면 500이 아니라 400 |
| 크기 제한 | 기존 JSON 본문 1MB 제한 + 일괄 500개 제한 |
| 9. 로그 | 문서 내용을 로그에 남기지 않음 |

### 24-3. 외부 캘린더 실제 전송 테스트

- 새 테스트 `test/services/calendar/external_calendar_real_send_test.dart`: 앱의 모든 네트워크 요청이 지나가는 `HttpClient`를 가로채 기록하고, 요청은 밖으로 나가지 않게 막는다.
- **결과 (`--run-skipped`로 실행): 구글·네이버 모두 "성공"을 반환했지만 네트워크 요청 0건 → 실제로 아무것도 전송하지 않음 확정.** 추가로 `isGoogleConnected`/`isNaverConnected`가 기본값 `true`라 OAuth 없이도 항상 "연결됨"으로 동작한다.
- 기존 테스트(`external_calendar_push_service_test.dart`)는 "성공을 반환하는지"만 봐서 가짜 성공에도 통과하고 있었다.
- 새 테스트는 `skip` 상태로 커밋 (지금 켜면 실패 → 기존 실패 44개 기준선을 넘기지 않기 위함). **실제 연동 구현 후 skip을 지우면 그대로 검증 테스트가 된다.**

### 24-4. 검증 결과

| 항목 | 결과 |
|---|---|
| 백엔드 `./gradlew test` | **71 / 71 통과** (기존 66 + 새 5: 카테고리 CRUD·격리, 타인 ID 덮어쓰기 차단, 일정 원본 보존·기간 조회·UTC 날짜, 휴지통, 입력 검증) |
| 실제 MariaDB에서 호출 | 이 PC 로컬 서버로 가입 → 카테고리·일정·휴지통 저장/조회/기간 검색 정상, JSON 컬럼 `json_valid=1`. 테스트 계정·데이터는 로컬 DB에 남겨 둠 |
| Flutter `flutter test` | **409 통과 / 44 실패 / 2 skip(새 테스트)** — 실패 44개는 `flutter-test-baseline-2026-12-01.json`과 **이름까지 동일**, 새 실패 0 |
| 실기기·에뮬레이터 | 미실행 (이 PC 가상화 꺼짐) |

### 24-5. 아직 안 한 것

- ~~**앱 전환**~~ → §25에서 완료.
- 외부 캘린더 실제 연동, 가짜 성공 메시지 제거.
- 서버 휴지통 30일 자동 파기 배치 (사람 확인 후).

## 25. 앱 전환 — 카테고리·일정·휴지통을 항목별 API로 동기화 (2026-12-02)

### 25-1. 무엇을

- 새 파일 `lib/services/storage/item_sync_remote.dart` — `ItemSyncUserDataRemote` (+ `ApiItemSyncTransport`). `main.dart`에서 기존 `ApiUserDataRemote`를 감싸도록 연결.
- **화면·Provider 코드는 바꾸지 않았다.** Provider들은 지금처럼 목록 전체를 로컬에 저장하고, 서버로 보내는 층만 바뀌었다.

| 키 | 서버 저장 방식 |
|---|---|
| `haruchip.categories.v1` | `/api/users/me/categories` 항목별 |
| `haruchip.plans.v1` | `/api/users/me/schedules` 항목별 |
| `haruchip.trash.v1` | `/api/users/me/trash` 항목별 |
| 커플·캘린더 표시·글꼴 설정 | 기존 `app-data` 덩어리 그대로 |

동작:
1. **저장:** 직전에 서버와 맞춘 상태와 비교해 **바뀐/새 항목만 PUT, 빠진 항목만 DELETE**. 서버 반영이 끝난 뒤에만 기준 상태를 바꿔, 실패하면 다음 저장 때 다시 비교해 재전송. 같은 키의 저장이 겹치면 순서대로 처리.
2. **첫 로그인 이전:** 서버에 이전 표시(`app-data`의 `haruchip.itemsync.v1`)가 없는 키에 기존 덩어리 데이터가 있으면 항목별로 올리고 표시를 남김. **덩어리 데이터는 되돌리기용으로 지우지 않음.**
3. 표시가 있으면 서버 항목 목록이 기준 → **전부 지운 사용자에게 옛 데이터가 되살아나지 않음.**
4. 저장한 적 없는 새 계정은 키를 비워 둬서 앱이 예전처럼 기본값으로 시작.
5. 200개 / 700KB씩 나눠 전송 (서버 500개·1MB 한도 안쪽). 묶음이 400/409로 거절되면 하나씩 다시 보내고 **거절된 항목만 건너뜀** → 항목 하나 때문에 로그인 데이터 이전 전체가 막히지 않음 (건너뛴 항목은 로컬과 덩어리 원본엔 남음).
6. 로그인 직후 서버 불러오기가 실패한 상태(오프라인)에서의 저장은 기존 덩어리로 보내고 이전 표시를 남기지 않음 → 다음 로그인 때 그 덩어리를 옮김.
7. 서버가 항목별 API가 없는 버전(404)이면 그 로그인 동안 기존 덩어리 저장으로 동작.

### 25-2. 검증 결과

| 항목 | 결과 |
|---|---|
| 새 단위 테스트 `test/services/item_sync_remote_test.dart` | **11개 통과** — 이전+표시, 변경분만 전송, 전부 삭제 후 부활 없음, 새 계정 기본값, 리소스 분기, 200개 분할, 400 항목 건너뛰기, 오프라인 저장, 404 대체, 계정 간 격리, 로그인→카테고리 화면 통합 |
| 기존 로그인 동기화 테스트 `user_session_test.dart` | 통과 (변경 없음) |
| Flutter 전체 | **420 통과 / 44 실패 / 2 skip** — 실패 44개는 기준선과 이름까지 동일, 새 실패 0 |
| `flutter analyze` (새·수정 파일) | 문제 없음 |
| **실제 서버 연동** (이 PC 로컬 서버 + 실제 `ApiItemSyncTransport`, 임시 테스트 후 삭제) | 예전 덩어리 저장 → 로그인 이전: 카테고리 1개 이전(50자 초과 1개는 건너뜀), 일정의 모르는 필드 보존, 이후 저장 시 서버 일정이 정확히 교체, 이전 표시 저장 확인 |
| 실기기·에뮬레이터 화면 확인 | 미실행 (이 PC 가상화 꺼짐) |

### 25-3. 알려진 한계

- 두 기기에서 **같은 항목**을 동시에 고치면 나중 저장이 이긴다 (덩어리 때는 목록 전체가 덮였으니 범위는 줄었다).
- 오프라인에서 고친 내용은 다음 로그인 때 서버 값이 우선 (기존과 같은 한계).
- 서버 카테고리 `createdAt`은 서버 기록 시각으로 바뀐다. 앱은 카테고리 createdAt을 화면 계산에 쓰지 않음을 확인.
- 옛 덩어리 데이터 정리(삭제)는 아직 안 함 — 한동안 문제없으면 별도로 정리.

## 26. 버그 3개 수정 + Android 홈 화면 위젯(아이콘·사진 꾸미기) (2026-12-02)

### 26-1. 버그 3개 (§23 감사에서 발견)

| 버그 | 무엇이 문제였나 | 고친 내용 |
|---|---|---|
| 외부 캘린더 가짜 성공 | 실제 요청 0건인데 "구글/네이버 캘린더에 성공적으로 자동 전송되었습니다" 반환. 연결 상태도 기본 `true`라 OAuth 없이 항상 "연결됨" | 실제 API 구현 전(`realApiImplemented = false`)엔 **"아직 준비 중이에요. 일정은 하루칩에 저장됐어요"**(isSuccess=false). 연결 상태 기본값 `false`. 날짜·반복·알림 변환 코드는 그대로 둠 (`external_calendar_push_service.dart`) |
| 수동 동기화 가짜 완료 | 설정·프로필 설정 두 화면에서 0.9초 기다린 뒤 "동기화 완료" | 사실대로 "구글·네이버 캘린더 연동은 아직 준비 중이에요. 하루칩 일정은 계정에 자동 저장되고 있어요" (`settings_screen.dart`, `profile_settings_screen.dart`) |
| 탈퇴 안내 문구 | "즉시 영구 삭제" (서버는 Soft Delete, 확정 정책은 15일 후 파기) | 두 화면 모두 "계정 즉시 비활성화 + 데이터는 **15일 후** 영구 삭제" |

- 테스트: 가짜 성공을 기대하던 기존 테스트 1개(`external_calendar_push_service_test.dart`)를 "준비 중 반환"으로 바로잡음(지우거나 skip 하지 않음). §24에서 skip 해 둔 실제 전송 검증 테스트 2개를 **켰다** → 이제 "요청 없이 성공" 회귀를 막는다.
- ⚠️ 남은 일: 탈퇴 15일 후 실제 파기 배치는 아직 없다(§22). 문구가 약속한 대로 지워지게 **출시 전 배치 구현 필수**.

### 26-2. Android 홈 화면 위젯

| 위젯 | 내용 |
|---|---|
| 2x2 `HaruchipDdayWidget` | 대표 D-Day 1개 + 고른 아이콘(하루칩 아이콘 117개 또는 내 사진) + 배경 사진(선택) |
| 4x2 `HaruchipListWidget` | 다가오는 D-Day 최대 4개 + 고른 아이콘 |

- **꾸미기 화면** `lib/features/widgets/screens/home_widget_settings_screen.dart` — 위젯 시뮬레이터 오른쪽 위 "내 위젯 꾸미기"에서 진입. 보여줄 D-Day(자동=가장 가까운 것 / 직접 선택), 아이콘(기존 `showHaruChipIconPicker` 재사용 → 아이콘 탭·사진 탭 둘 다), 2x2 배경 사진(앨범, 800px로 줄여 저장), 미리보기.
- **자동 갱신**: `main.dart`에서 일정·위젯 설정이 바뀔 때마다 위젯 갱신 (Android에서만, 같은 내용이면 건너뜀). 위젯엔 날짜(`yyyy-MM-dd`)를 넘기고 **네이티브가 직접 D-Day 계산** + 1시간마다 갱신 → 앱을 안 열어도 자정 지나면 숫자가 바뀜.
- **아이콘**: 네이티브 위젯은 SVG를 못 그려서 앱이 PNG로 렌더링해 넘김. 사진은 기존 샌드박스 경로 검증(`HaruChipIconSandbox`, 경로 조작 차단)을 통과한 파일만. 레지스트리에 없는 키는 기본 칩.
- **설정 저장**: 이 기기에만 (`haruchip.device.homeWidget.v1`, 계정 동기화 키 목록에 넣지 않음 — 사진 경로는 기기마다 다름).
- **네이티브 파일**: `android/app/src/main/kotlin/com/haruchip/app/Haruchip{Dday,List}Widget.kt`, `HaruchipWidgetSupport.kt`(D-Day 계산, 큰 사진 축소 로딩), `res/layout/haruchip_widget_*.xml`, `res/xml/haruchip_widget_*_info.xml`, `res/drawable/haruchip_widget_{bg,scrim}.xml`(코너 20dp, primaryMuted), `res/values/haruchip_widget.xml`, `AndroidManifest.xml` receiver 2개(exported=false).
- **공유 파일 변경 알림**: `pubspec.yaml`에 `home_widget: ^0.10.0` 추가. `pubspec.lock`은 home_widget 항목만 반영해 커밋(이 PC Flutter 버전 때문에 생긴 `test_api`/`listen` 변동은 제외).
- 잠금화면 위젯: Android엔 표준이 없음 → iOS 전용. **iOS WidgetKit은 Mac·Xcode 필요라 아직 없음** (꾸미기 화면에 "iPhone 위젯은 준비 중" 안내).

### 26-3. 검증 결과

| 항목 | 결과 |
|---|---|
| 새 위젯 테스트 `test/features/widgets/home_widget_test.dart` | **9개 통과** — 자동 선택·지난 일정/N일째 제외·4개 제한, 고른 일정·삭제 시 자동 복귀, 빈 목록, 아이콘/사진 키 화이트리스트(경로 조작 차단), 설정 왕복, SVG→PNG/사진 경로/중복 전송 생략, 샌드박스 밖 사진 차단, 플러그인 없는 환경, 꾸미기 화면 선택·저장·기본값 복원 |
| 테스트가 잡은 UI 버그 | 꾸미기 화면 카드 배경이 ListTile 터치 물결을 가림 → Material 카드로 수정 |
| Flutter 전체 | **431 통과 / 44 실패 / 0 skip** — 실패 44개 기준선과 이름까지 동일, 새 실패 0 |
| `flutter analyze` | 오류 0 |
| **Android 빌드 (Kotlin 컴파일·리소스)** | **통과** — `app-debug.apk` 생성, 최종 Manifest에 위젯 receiver 2개 포함 확인. 단 아래 26-4의 **임시** 빌드 설정으로만 확인 |
| 실제 홈 화면 표시 | 미확인 (에뮬레이터 안 켜짐 — BIOS 가상화) |

### 26-4. ⚠️ 원래부터 Android 빌드가 안 되는 상태 (위젯과 무관, 아직 안 고침)

이 PC(Flutter 3.47.6)에서 `flutter build apk`가 위젯 추가 **전부터** 실패하는 설정이었다. Mac(Flutter 3.50.1)도 같을 가능성이 높다 (HANDOFF: 실기기 빌드는 한 번도 안 해 봄).

| 항목 | 지금 프로젝트 | Flutter가 요구하는 최소 |
|---|---|---|
| Gradle (`android/gradle/wrapper/gradle-wrapper.properties`) | 8.3 | 8.14 |
| Android Gradle Plugin (`android/settings.gradle`) | 8.1.0 | 8.11.1 |
| Kotlin (`android/settings.gradle`) | 1.8.22 | 2.2.20 |
| 빌드용 Java | Flutter가 Android Studio 내장 Java 25 사용 → Gradle 8.3과 호환 안 됨 | Java 21 권장 |

- 위젯 코드 확인은 **커밋하지 않는 임시 변경**(Gradle 8.14.3 / AGP 8.11.1 / Kotlin 2.2.20, Java 21로 `./gradlew assembleDebug`)으로 했고, 확인 후 원래대로 되돌렸다.
- 이 PC 전용 조치(커밋 대상 아님): Windows 개발자 모드 켬(소은 승인), Android SDK `platforms/android-37` → `android-37.0` 연결(새 SDK 이름 형식을 예전 빌드 도구가 못 찾아서).
- **결정 필요**: 위 3개 버전 업그레이드를 커밋할지 (팀 전체 Android 빌드 설정이 바뀜 — 공유 파일이라 김소영에게도 알려야 함). Flutter의 Java 설정(`flutter config --jdk-dir`)은 전역 설정이라 손대지 않음.
- **→ 결정 (2026-12-02, 소은 "이렇게 해서 push"): 업그레이드 반영.** Gradle 8.14.3 / AGP 8.11.1 / Kotlin 2.2.20 커밋 (`gradle-wrapper.properties`, `settings.gradle` 두 파일만, `gradle.properties` 변경 없음). Java 21로 `./gradlew assembleDebug` 다시 통과 확인.
  - **김소영에게 알릴 것**: Android 빌드 설정이 바뀌었다. 처음 빌드 때 Gradle 8.14.3을 새로 내려받는다.
  - Gradle 8.14는 **Java 25에서 못 돈다.** `flutter build apk`가 Android Studio 내장 Java 25를 쓰면 실패하므로, 각 PC에서 `flutter config --jdk-dir=<Java 21 경로>`를 한 번 실행해야 한다 (전역 설정이라 Claude는 실행하지 않음). 이 PC의 Java 21: `C:\Program Files\Eclipse Adoptium\jdk-21.0.13.10002-hotspot`.

## 27. GitHub 최신 merge + Android 빌드 설정 정리 + 군대 시트 에러 수정 (2026-12-08)

### 27-1. GitHub 최신(origin/main) merge

- 원본 저장소 main의 최신 커밋 `ff83d1c`("버전 수정 후 안드로이드 스튜디오 작동까지 할 수 있음")를 feature 브랜치에 merge했다 (merge 커밋 `9ee1ee8`). 우리 커밋 `10be291`, `7d8c1dc`는 그대로 유지.
- 충돌 4개 파일(`android/app/build.gradle`, `android/settings.gradle`, `macos/Flutter/GeneratedPluginRegistrant.swift`, `pubspec.lock`)은 소은 결정에 따라 **GitHub 쪽 버전**으로 해결.
- 유지한 빌드 버전(GitHub 쪽에서 맞춘 것): compileSdk 36 / AGP 8.9.1 / Kotlin 2.2.20 / Gradle 8.11.1 / `gradle.properties` 설정 / `permission_handler: 11.3.1`.

### 27-2. merge 후 우리 코드와 안 맞던 부분 수정 (커밋 `d75a69f`)

GitHub 쪽 `build.gradle`이 Firebase 시절 설정이라 백엔드 전환 코드와 안 맞았다. 버전은 건드리지 않고 아래만 고쳤다.

| 문제 | 수정 |
|---|---|
| 패키지 이름이 `com.example.haruchip` → Kotlin 파일(`com/haruchip/app/MainActivity.kt` 등)과 불일치, 실행 시 크래시 위험 | `namespace`·`applicationId`를 `com.haruchip.app`으로 (김소영 확인: app으로) |
| Firebase 플러그인(`com.google.gms.google-services`) 적용, 그런데 `google-services.json` 없음·앱 코드에 Firebase import 없음 → 빌드 실패 | `android/app/build.gradle`에서 플러그인 한 줄 제거 (`settings.gradle`의 `apply false` 선언은 그대로) |
| `AndroidManifest.xml`의 `${kakaoNativeAppKey}`, `${naverClientId}` 등을 채우는 코드가 빠짐 → 매니페스트 병합 실패 | `social.properties`/환경변수에서 읽는 `manifestPlaceholders` 복구 |
| `pubspec.lock`이 Firebase 기준(dio·flutter_secure_storage 없음) | `flutter pub get`으로 다시 생성, `GeneratedPluginRegistrant.swift`도 갱신 |

- 같은 커밋에 Flutter가 자동으로 바꾼 iOS 파일(UIScene 방식 전환: `AppDelegate.swift`, `Info.plist`, `project.pbxproj`, `Podfile.lock`, `Runner.xcscheme`, `swiftpm/Package.resolved`)도 포함. 실제 키 값은 없고 `$(NAVER_CLIENT_ID)` 같은 변수 참조만 있다.
- 푸시: `ssoeun-y/Haruchip_soeun`의 `feature/haruchip-backend-auth-20261202`.

### 27-3. "복무 정보 설정" 등 군대 바텀시트 에러 수정

- 증상: `A TextEditingController was used after being disposed`.
- 원인: `lib/features/military/widgets/military_category_view.dart`의 시트 함수들이 `await showModalBottomSheet(...)` 직후 컨트롤러를 dispose했다. 시트는 닫히는 애니메이션 동안 다시 그려지므로, 그때 이미 dispose된 컨트롤러를 쓰게 된다.
- 같은 구조의 시트 3개를 모두 고쳤다. 시트 내용을 별도 `ConsumerStatefulWidget`으로 빼서 컨트롤러·FocusNode를 `initState()`에서 만들고, `dispose()`에서 FocusNode를 먼저 정리한 뒤 컨트롤러를 dispose한다.

| 시트 | 새 위젯 | 추가한 `mounted` 확인 |
|---|---|---|
| 복무 정보 설정 (`showMilitaryProfileEditSheet`) — 닉네임·단축일수 | `_MilitaryProfileEditSheet` | 입대일·전역일 선택 후, 저장 버튼 |
| 출타 일정 등록/수정 (`showMilitaryLeaveModal`) — 제목 | `_MilitaryLeaveSheet` | 시작일·종료일 선택 후, 등록 버튼 |
| 곰신·군인 실시간 공유 (`showMilitaryGomshinShareModal`) — 초대 코드 | `_MilitaryGomshinShareSheet` | 서버 연결(`connectPartnerRoom`) 응답 후 |

- 화면 모양·동작·함수 이름(호출하는 쪽)은 그대로. diff가 큰 건 시트 내용을 위젯 안으로 옮기면서 들여쓰기가 바뀌어서다.

### 27-4. 검증 결과

| 항목 | 결과 |
|---|---|
| `flutter analyze lib/features/military` | 오류·경고 0 (기존 material.dart deprecated 안내만) |
| `test/responsive/modal_sweep_test.dart` | 군대 시트 3개 문제 0건. 테스트 자체는 **기존** 공용 날짜 피커(`common_date_time_picker.dart:1024`) 넘침 3건(320/344/360+큰 글씨)으로 실패 — 이번 수정과 무관, 안 고침 |
| Android 빌드 | **이 Mac(Flutter 3.50.1)에서 확인 불가.** Flutter 3.50.1은 Gradle 9.3.1 이상을 요구하고, 검사를 건너뛰어도 AGP 8.9.1과 API가 안 맞아 실패. 버전은 팀이 맞춘 대로 유지하기로 해서 손대지 않음 → 김소영 PC(에뮬레이터 실행 확인됨)와 같은 Flutter 버전에서 확인 필요 |
| 실제 앱에서 시트 열고 닫기 | 미확인 |

### 27-5. 커밋하지 않은 것 / 남은 일

- **로그인 우회(테스트용, 로컬 전용·커밋 금지)**: `splash_screen.dart`, `app_permission_screen.dart`의 로그인 이동을 주석 처리(`TODO(임시 로그인 우회)`로 검색). `lib/main.dart`의 `SKIP_LOGIN`(디버그 + `--dart-define=SKIP_LOGIN=true`일 때만 통과)도 미커밋. 끝나면 되돌릴 것.
- `.bak` 파일 3개, 루트 `.vscode/`, 빌드 때마다 바뀌는 `android/build/reports/problems/problems-report.html`은 미포함.
- **⚠️ 원본 저장소 main에 비밀값이 커밋돼 있음**: `ff83d1c`에 `Haruchip-main/Haruchip-main/.env`(DB 비밀번호, JWT 시크릿, 구글/카카오 ID)와 `android/social.properties`가 들어 있다. 저장소가 공개라면 DB 비밀번호·JWT 시크릿 교체 필요 (CLAUDE.md §3 위반). 같은 커밋에 프로젝트 통째 중복 폴더(`Haruchip-main/Haruchip-main/Haruchip-main/`, 616개 파일)와 빌드 산출물도 있다 — 소은 결정으로 이번엔 그대로 둠.
- 원본 저장소(kimsoyoung000/Haruchip)로 합치려면 PR이 필요하다.

## 28. main ↔ feature 합치기 + 노출된 비밀값 교체 (2026-12-09, Windows PC)

### 28-1. 합치기

- `main`(Windows PC 작업 §24~26: 항목별 API, 앱 전환, 위젯, 버그 3개, Gradle 업그레이드)과 `feature/haruchip-backend-auth-20261202`(Mac 작업 §27)가 서로를 포함하지 않고 갈라져 있었다 → `main`에 feature를 merge (`af6ecc5`).
- 소은 결정: **충돌은 최신(feature, 12-08) 쪽으로** (`git merge -X theirs`). 양쪽이 모두 바꾼 파일은 4개: `android/settings.gradle`, `android/gradle/wrapper/gradle-wrapper.properties`, `pubspec.yaml`, `pubspec.lock`.
  - Android 빌드 설정은 Mac/김소영 값으로: Gradle **8.11.1** / AGP **8.9.1** / Kotlin 2.2.20 (§26-4에서 올린 8.14.3 / 8.11.1은 되돌아감). `permission_handler: 11.3.1`.
  - `pubspec.lock`이 Mac 쪽(위젯 패키지 없음)으로 들어와 `home_widget`이 빠졌다 → 그 항목만 다시 넣음 (`ddec8a0`).
- 합치기 전 main은 태그 `backup/main-before-merge-feature-20261209`.
- Windows 작업(위젯, 항목별 동기화, 외부 캘린더 "준비 중", 서버 API)은 모두 남아 있음을 확인.

### 28-2. ⚠️ 비밀값 노출 대응 (§27-5에서 발견한 것)

- `ff83d1c`의 `Haruchip-main/Haruchip-main/.env`는 **이 Windows PC의 백엔드 `.env`와 값이 같았다**(해시 비교, 값은 출력 안 함). `dev.json`(앱 루트), `android/social.properties`도 함께 커밋됨. **두 저장소(ssoeun-y/Haruchip_soeun, kimsoyoung000/Haruchip) 모두 공개.**
- 조치 (`86b0d96`):
  1. 세 파일 git 추적 해제 (로컬 파일 유지). `.gitignore`에 `.env`, `**/.env`, `/dev.json` 추가 → 어느 폴더에 둬도 다시 커밋 안 됨.
  2. **이 PC의 DB 비밀번호·JWT 서명 키를 새 값으로 교체** (`ALTER USER` + 백엔드 `.env`). 새 비밀번호로 DB 접속 확인. 노출된 값은 이제 쓸모없음. 기존 로그인 토큰은 무효 → 다시 로그인.
  3. 앱 폴더의 `.env` 복사본(옛 값)은 삭제.
- 위험도: DB 계정은 이 PC 안에서만 접속 가능(`localhost`/`127.0.0.1`)이라 낮음. 카카오 앱 ID·네이티브 키, 구글 클라이언트 ID는 원래 앱에 들어가는 공개 식별자.
- **남은 결정**: 비밀값이 **git 이력**(`ff83d1c`)에는 여전히 있다. 이력에서 지우려면 이력 재작성 + 강제 push가 필요하고, 원본 저장소(kimsoyoung000)는 김소영 계정으로 해야 한다. 값은 이미 교체해서 급하진 않음.
- 카카오 **JavaScript 키**도 노출됨 — 웹에서 쓰려면 카카오 콘솔에 등록된 도메인에서만 동작하지만, 신경 쓰이면 콘솔에서 재발급.

### 28-3. 검증 결과

| 항목 | 결과 |
|---|---|
| 백엔드 `./gradlew test` | 71 / 71 통과 |
| `flutter analyze` | 오류 0 |
| Flutter 전체 | **431 통과 / 44 실패** — 실패 44개 기준선과 이름까지 동일. 처음엔 45개였는데, 1개는 §26에서 내가 쓴 위젯 테스트가 "오늘 날짜"에 의존한 버그(일주일 지나 D-day → D+7)라 기준 날짜를 받도록 고침 |
| Android 빌드 | 이 PC(Flutter 3.47.6)는 AGP 8.11.1 이상을 요구 → Mac/김소영 버전(8.9.1)으로는 **이 PC에서 빌드 불가**. Mac(3.50.1)도 불가(§27-4). 김소영 PC에서만 확인됨 → **팀 Flutter 버전 통일 필요** |

### 28-4. 정리할 것

- `soyung.md`가 두 개: 이 파일(앱 폴더, 최신)과 `Haruchip-main/soyung.md`(§26까지, 옛 위치). 이 파일에 이어 쓴다. 옛 파일 정리는 소은 확인 후.
- 중복 폴더 `Haruchip-main/Haruchip-main/Haruchip-main/`(616개), `Haruchip-main/Haruchip-main/haruchip-backend/`(174개)는 §27-5 결정대로 그대로 둠.

## 29. 보관 기간 영구 삭제 — 탈퇴 15일 · 로그인 기록 30일 · 휴지통 30일 (2026-12-09)

### 29-1. 무엇을

| 정책 (§22 팀 결정) | 동작 |
|---|---|
| 탈퇴 15일 후 영구 파기 | 탈퇴(`users.is_deleted`)한 지 15일 지난 계정을 **사용자 행까지 완전 삭제** (소은 결정 2026-12-09) |
| 로그인 기록 30일 | `login_histories.created_at`이 30일 지난 행 삭제 |
| 휴지통 30일 | `trash_items.deleted_at` 30일 지난 행 + 휴지통에 들어간(`is_deleted`) 카테고리·일정 원본 중 30일 지난 것 삭제 |

- 매일 **04:30(KST)** 자동 실행 (`RetentionService`). 리프레시 토큰 정리(04:00) 다음.
- **기본은 꺼짐** — 영구 삭제는 실제로 돌리기 전 사람 확인 대상(CLAUDE.md ⑤). 켜려면 서버 환경변수 `HARUCHIP_RETENTION_ENABLED=true` (`.env.example`에 키 추가). 일수는 `application.yml`의 `haruchip.retention.*`.
- 탈퇴자 1명 삭제 순서 (`WithdrawnUserPurger`, 1명씩 별도 트랜잭션 — 한 명 실패해도 나머지는 계속, 다음 날 재시도):
  1. 이 사람이 방장인 방 = 탈퇴 때 남은 사람이 없어 삭제 처리된 방 → 방과 그 안의 댓글·일정·초대코드·가능시간·멤버
  2. 다른 사람 방에 남긴 댓글·일정·초대코드·가능시간·멤버십
  3. 친구 관계(양방향)
  4. 커플·군대 공유방: 혼자 남은 방은 삭제, 다른 사람이 있으면 멤버에서만 제외
  5. 업로드 사진 — DB 행 삭제, **디스크 파일은 DB 삭제가 커밋된 뒤** 지움(롤백 시 파일 보존)
  6. 리프레시 토큰, 로그인 기록, 앱 데이터, 카테고리, 일정, 휴지통
  7. 사용자 행
- **안전장치**: 다른 사람이 쓰는 방의 방장으로 남아 있으면(탈퇴 때 위임이 안 된 비정상 상태) 남의 방을 지우지 않도록 그 사람은 건너뛰고 경고 로그.
- 다른 사람 방에 남긴 댓글·일정도 지운다 → 그 방 사람들에겐 해당 글이 사라진다 (완전 삭제 결정에 따름).
- DB 구조 변경 없음. 새 파일: `domain/retention/{RetentionService,WithdrawnUserPurger}.java`, `global/config/RetentionProperties.java`. `FileStorageService.deleteQuietly` 추가(파일명 화이트리스트·경로 검증 동일).

### 29-2. 검증 결과

| 항목 | 결과 |
|---|---|
| 새 통합 테스트 `RetentionIntegrationTest` (3개) | 통과 — ① 14일엔 보존, 16일엔 계정·카테고리·일정·휴지통·앱데이터·토큰·로그인기록·친구·댓글·멤버십·혼자 방 모두 삭제, 함께 쓰던 방은 남고 방장은 상대, 상대의 댓글·데이터 보존 ② 로그인 기록·휴지통·삭제 표시 카테고리 30일 경계, 휴지통 아닌 카테고리 보존 ③ 비정상 방장 탈퇴자 건너뜀, 기본 설정에선 자동 실행 안 함 |
| 백엔드 전체 | **74 / 74 통과** (기존 71 + 3) |
| 실제 MariaDB에서 실행 | 안 함 — 영구 삭제라 켜기 전 확인 원칙. 테스트는 H2(MariaDB 모드) |

### 29-3. 남은 것

- **운영에서 켜는 결정** (`HARUCHIP_RETENTION_ENABLED=true`). 켜기 전 운영 DB 백업 권장 (`deploy/backup.sh`).
- 커플·군대 공유방 중 탈퇴자가 owner가 아닌 방은 탈퇴 시점의 `leave` 처리에 의존(파트너방은 탈퇴 때 처리됨).
- 앱 휴지통 화면의 30일 카운트다운은 기존대로 앱이 계산. 서버 삭제 후 다음 로그인 때 목록에서도 사라진다.

## 30. 구글 캘린더 실제 연동 (2026-12-09)

### 30-1. 발견한 가짜 동작 (모두 교체)

| 위치 | 예전 동작 |
|---|---|
| 캘린더 연동 화면 `_handleCloudOAuthToggle` | 임시 클라이언트 ID(`haruchip-google-calendar-oauth-client`)로 브라우저를 열고, **열리기만 하면** "연동됨" |
| 프로필 설정 구글/네이버 토글 | 누르기만 하면 "연동됨" (권한 요청 없음) |
| `ExternalCalendarPushService` | §26에서 "준비 중"으로 바꿔 둠 (실제 전송 없음) |
| 화면의 구글 캘린더 목록 "개인 일정/업무" | 실제 구글 캘린더 ID가 아닌 지어낸 값 |
| 종일 일정 변환 | end.date 를 시작일과 같게 → 구글 규칙(종료일 미포함)상 **400 거절** |

### 30-2. 무엇을

- **연결**: 기존 구글 로그인 패키지(google_sign_in 7.2)의 권한 요청으로 `calendar.events` 범위(일정 추가·수정·삭제만)를 받는다. **토큰을 실제로 받았을 때만** 연결됨으로 표시. 취소·실패면 꺼진 채 안내 (`GoogleAuthService.calendarAccessToken`, `ExternalCalendarPushService.connectGoogle`).
- 두 화면(캘린더 연동, 프로필 설정)이 같은 `toggleExternalCalendar`(`lib/features/calendar/services/external_calendar_connector.dart`)를 쓴다. **네이버는 "준비 중"** 안내 (가짜 브라우저 안 엶).
- **전송**: 일정 저장 시(`pushPlanItem`, 일정 등록 화면에서 이미 호출 중) 권한 화면 없이 토큰을 받아 `POST https://www.googleapis.com/calendar/v3/calendars/primary/events` (`GoogleCalendarApi`).
  - 같은 일정을 다시 저장하면 **새로 만들지 않고 PATCH** — 하루칩 일정 ID ↔ 구글 이벤트 ID를 이 기기에 저장(`GoogleEventIdStore`, `haruchip.device.googleEventIds.v1`, 계정 동기화 안 함).
  - 구글에서 사용자가 지운 일정(404/410)이면 새로 만든다. 401이면 토큰을 버리고 "다시 연결" 안내.
  - 허용한 적 없으면 보내지 않고 "설정에서 구글 캘린더 연결" 안내. 성공이라고 하지 않는다.
- **대상 캘린더는 기본 캘린더(primary) 고정** — 다른 캘린더를 고르려면 캘린더 목록 권한(추가 범위)이 필요해 이번엔 안 함. 화면의 "개인/업무"를 골라도 기본 캘린더로 간다.
- **변환 수정**: 종일 일정 end.date = 마지막 날 **다음 날**, 시간 일정 종료 없으면 +1시간. KST(+09:00), 반복 RRULE, 알림 overrides 는 기존 그대로.
- **보안 (§9)**: 요청은 `www.googleapis.com` 고정·리다이렉트 안 따라감, 토큰은 메모리에서만(저장·로그 안 함), 실패 로그에 일정 제목 등 원문 대신 오류 종류만.
- main.dart 에서 Android·iOS 일 때만 실제 클라이언트 연결 (웹·데스크톱·테스트는 "준비 중").

### 30-3. 소은이 할 일 (구글 콘솔 — 앱 ID가 쓰는 프로젝트 `932846129523`, haruchip-6a5aa)

1. **API 및 서비스 → 라이브러리 → Google Calendar API → 사용**
2. **OAuth 동의 화면 → 범위 추가**: `.../auth/calendar.events` (민감 범위). 앱이 "테스트" 상태면 **테스트 사용자**에 실제로 써 볼 구글 계정 추가.
3. 출시 전: 민감 범위라 구글 앱 검증 신청 필요 (개인정보처리방침 URL 등).

### 30-4. 검증 결과

| 항목 | 결과 |
|---|---|
| 새 테스트 `google_calendar_sync_test.dart` (8개) | 통과 — 첫 전송은 기본 캘린더에 추가 + ID 기억, 재전송은 수정(중복 없음), 구글에서 지운 일정은 새로 생성, 권한 없음/401 시 안 보내고 재연결 안내, 오류 메시지에 제목 없음, 종일 end=다음 날·시간 +1h·KST, 연결 버튼 성공/취소, **실제 클라이언트가 `POST www.googleapis.com/calendar/v3/calendars/primary/events` 요청을 실제로 만든다**(테스트에서 전송 차단) |
| 화면 테스트 | 가짜 연결을 기대하던 3개를 "권한 동의 성공 시에만 켜짐"으로 바로잡고(지우거나 skip 안 함), "동의 실패 시 꺼진 채" 테스트 1개 추가 |
| Flutter 전체 | **441 통과 / 43 실패** — 새 실패 0, 기존 실패 1개("카드를 탭하면 선택 상태로 바뀐다")가 통과로 바뀜 |
| `flutter analyze` | 오류 0 |
| 실제 구글 계정으로 전송 | **미확인** — 기기·에뮬레이터 없음 + 위 콘솔 설정 필요 |

### 30-5. 남은 것

- 하루칩에서 일정을 **삭제**할 때 구글 일정도 지우기 (`GoogleCalendarApi.deleteEvent`는 준비됨, 일정 삭제 경로에 연결 필요).
- 일정 등록 화면이 전송 결과를 보여주지 않음(기존부터 결과 무시) — 실패 안내 스낵바 필요.
- 구글 캘린더 선택(기본 외), 네이버 캘린더 실제 연동.

## 31. 캘린더 달력 왼쪽 아래 "구글" 연동 토글 (2026-12-09)

- 소은 요청: 설정까지 안 들어가고 캘린더에서 바로 구글 연동을 켜고 끄게, **달력 왼쪽 아래**에 토글.
- 월간 보기에서 달력 바로 아래 **날짜 제목 줄의 맨 왼쪽**에 "● 구글" 칩 (`lib/features/calendar/widgets/google_calendar_toggle_chip.dart`). 새 줄을 만들지 않아 기존 Zero-Scroll(한 화면에 달력+날짜+일정 버튼) 유지.
- 동작은 설정 토글과 같은 `toggleExternalCalendar`: 켤 때 **구글 권한 동의 성공 시에만 켜짐**, 다시 누르면 바로 꺼짐. 권한 화면이 떠 있는 동안 중복 탭 방지(로딩 표시). 켜짐 = 구글 파랑, 꺼짐 = 회색. 화면읽기용 라벨·툴팁 포함.
- 새 디자인 토큰 `AppColors.googleBlue`(#4285F4, 구글 브랜드색) — 색은 토큰으로만 추가 규칙.
- 검증: 새 테스트 `google_calendar_toggle_chip_test.dart` 3개 통과(달력 아래·왼쪽 위치, 동의 성공 시 켜짐·재탭 시 꺼짐, 실패 시 꺼진 채 안내, 320px + 큰 글씨 1.3 넘침 없음). 반응형 점검에서 캘린더 화면 넘침 0건. Flutter 전체 **444 통과 / 43 실패**(새 실패 0). analyze 오류 0.
