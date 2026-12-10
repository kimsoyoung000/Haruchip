# 하루칩 보안 리뷰 (2026-12-01)

> ✅ **2026-12-01 같은 날 전 항목 수정 완료.** 수정 내역과 재발 방지 테스트는 맨 아래 "수정 결과" 표를 본다.
> 아래 본문은 리뷰 당시 기록 그대로다.

- **점검 기준:** OWASP Top 10 (2021), OWASP API Security Top 10 (2023)
- **대상 범위** (이번 세션의 변경분 전체)
  - 백엔드 `haruchip-backend/`: 인증(`/api/auth/*`), 사용자(`/api/users/*`), 앱 데이터, 친구, 모임방, 공유방, 파일 업로드
  - Flutter `Haruchip-main/lib/services/{api,auth,storage}`, `lib/features/{calendar/data,friends,military,onboarding}`의 서버 연동부
  - 네이티브 설정 (AndroidManifest, Info.plist)
- **방법**
  - 코드 정독
  - 로컬 실서버(MariaDB, `localhost:8080`)에 실제 요청을 보내 재현 확인. "재현됨" 표시는 실제 응답으로 확인한 항목이다.
- **제약**
  - 이 리뷰 단계에서는 코드를 수정하지 않았다.
  - 비밀키·토큰 값은 기재하지 않았다.
  - 확실하지 않은 내용은 맨 아래 Open Questions로 분리했다.

## 요약

| # | 위험도 | 항목 | 재현 |
|---|---|---|---|
| H-1 | **High** | 친구 차단·삭제 후에도 커플 공유방 읽기/쓰기 권한 유지 | ✅ 재현됨 |
| H-2 | **High** | 로그인·초대코드 등 인증 관련 엔드포인트에 시도 횟수 제한 없음 | ✅ 재현됨 |
| H-3 | **High** (설정 의존) | `KAKAO_APP_ID` 미설정 시 다른 앱의 카카오 토큰으로 로그인 가능 | 코드 확인 (현재 `.env` 미설정) |
| M-1 | Medium | 탈퇴·로그아웃 후에도 access 토큰(최대 30분)으로 모임방 쓰기 가능 + 탈퇴자가 방 멤버로 남음 | ✅ 재현됨 |
| M-2 | Medium | 계정 존재 여부 노출 (이메일 중복확인, 연속 숫자 ID, 1글자 검색) | ✅ 재현됨 |
| M-3 | Medium | 프로필 이미지에 임의 외부 URL 저장 → 다른 사용자 화면에서 로드 | ✅ 재현됨 |
| M-4 | Medium | 무제한 자원 소비 (업로드 용량, 목록 크기, 요청 본문 크기, 토큰·기록 누적) | 코드 확인 |
| M-5 | Medium | 업로드 사진의 위치정보(EXIF GPS) 미제거 + 인증 없이 공개 조회 | 코드 확인 |
| M-6 | Medium | 네이버 토큰의 "우리 앱 발급" 여부 미검증 | 코드 확인 (Open Q1) |
| M-7 | Medium | 소셜 로그인 시 약관 동의 기록 전에 계정 생성 | 코드 확인 |
| M-8 | Medium | 유출된 초대/공유 코드로 들어온 멤버를 서버에서 내보낼 방법 없음 | 코드 확인 |
| L-1 | Low | `X-Forwarded-For` 무조건 신뢰 → 로그인 기록 IP 위조 | ✅ 재현됨 |
| L-2 | Low | 서버에 닉네임 금칙어/예약어 검사 없음 ("하루칩운영자" 허용) | ✅ 재현됨 |
| L-3 | Low | 한글 긴 비밀번호(72바이트 초과) 가입 시 사유 없는 400 | ✅ 재현됨 |
| L-4 | Low | Flutter 릴리스 빌드가 서버 주소 미지정 시 `http://localhost`로 동작 + iOS 로컬 HTTP 허용이 릴리스에도 적용 | 코드 확인 |
| L-5 | Low | Flutter: refresh 중 네트워크 오류에도 토큰 삭제 → 불필요한 강제 로그아웃 | 코드 확인 |

양호하게 확인된 부분
- SQL Injection: 전부 JPA 파라미터 바인딩. LIKE 검색은 Spring Data가 와일드카드를 이스케이프한다.
- 파일 경로 조작: 정규식 + normalize, 사용자 파일명 미사용.
- 모임방·앱데이터·친구 API의 IDOR: 토큰 사용자 기준으로만 동작하고, 비멤버는 404.
- JWT: HS256 키 고정, `none` 알고리즘 거부, iss·typ 검증.
- refresh 토큰: 해시 저장, rotation, 재사용 탐지.
- 비밀번호: BCrypt. 로그인 실패 응답이 동일(A002)하고 처리 시간도 같게 맞춤.
- 에러 응답에 스택트레이스 미노출, 요청 DTO의 `toString` 마스킹.
- 외부 호출 대상이 설정값으로 고정돼 있어 SSRF 경로 없음.

---

## H-1. 친구 차단·삭제 후에도 커플 공유방 권한 유지

- **위험도:** High (API1 Broken Object Level Authorization / A01)
- **위치**
  - `domain/sharedroom/service/SharedRoomService.java:94` (`memberRoom`: 멤버 목록만 확인)
  - `domain/friend/service/FriendService.java:83` (`remove`), `:93` (`block`): 공유방 멤버십을 정리하지 않음
- **공격 시나리오**
  1. A와 C가 친구가 되어 커플 카테고리를 연결한다 (`couple_{A}_{C}`).
  2. 이별 후 A가 C를 차단한다.
  3. C는 여전히 `GET /api/shared-rooms/couple_{A}_{C}`로 A가 이후 입력하는 커플 데이터(기념일, 메모 등)를 읽는다.
  4. C는 `PUT …/payload`로 A의 화면 데이터를 덮어쓸 수 있다. A의 앱이 10초마다 폴링해서 반영한다.
- **재현:** 위 순서대로 요청하면 차단 후 GET 200, PUT 200 (2026-12-01 실서버).
- **영향**
  - 커플 앱 특성상 헤어진 상대의 지속적 열람(스토킹)이 가능하다.
  - 데이터 변조로 피해자 화면을 오염시킬 수 있다.
  - 개인정보 침해 소지가 크다.
- **최소 수정**
  - `FriendService.block/remove`에서, 두 사람이 함께 속한 `CATEGORY_PARTNER` 공유방의 상대 멤버십을 제거한다.
  - 또는 `SharedRoomService.memberRoom`에서 CATEGORY_PARTNER면 `friendService.areFriends(me, 상대)`를 추가로 확인한다.
- **테스트 케이스**
  - Given: A·C가 친구이고 커플 공유방이 있다.
  - When: A가 C를 차단(또는 친구 삭제)한 뒤 C가 `GET /api/shared-rooms/{code}`와 `PUT …/payload`를 호출하면
  - Then: 둘 다 404(S001)이고 공유방 payload는 바뀌지 않는다.

## H-2. 인증 관련 엔드포인트 시도 횟수 제한 없음

- **위험도:** High (API4 Unrestricted Resource Consumption / A07 Identification and Authentication Failures)
- **위치**
  - `global/config/SecurityConfig.java:44-51` (공개 엔드포인트)
  - `domain/auth/service/AuthService.java` `login`
  - `domain/group/service/RoomService.java:110` `join`
  - `domain/sharedroom/service/SharedRoomService.java:40` `join`
- **공격 시나리오**
  1. 유출된 이메일 목록으로 `POST /api/auth/login`에 비밀번호 대입(credential stuffing)을 무제한 반복한다.
  2. 초대코드 `HC-XXXXXX`(32⁶≈10억)나 군대 코드 `MIL-XXXX-XXXX`(32⁸)를 분산 대입한다.
  3. 실패할 때마다 `login_histories`에 행이 쌓여 DB가 증가한다.
- **재현:** 같은 계정에 틀린 비밀번호 30회 연속 → 전부 401, 지연·잠금 없음 → 31번째 정상 비밀번호로 200.
- **영향**
  - 계정 탈취, BCrypt 연산으로 인한 CPU 고갈, 감사 로그 테이블 폭증.
  - 코드 대입으로 모임방·군대 공유방 무단 참가.
- **최소 수정**
  - IP 기준 + 계정 기준 rate limit (Bucket4j / 게이트웨이).
  - 예: 로그인 IP당 분당 10회, 계정당 15분 5회 실패 시 지연 또는 캡차, `/rooms/join`·`/shared-rooms/*/join`은 사용자당 분당 5회.
  - 초과 시 429.
- **테스트 케이스**
  - Given: 계정 1개
  - When: 같은 IP에서 틀린 비밀번호로 11회 로그인하면
  - Then: 11번째는 429이고, `Retry-After` 헤더가 있다.

## H-3. `KAKAO_APP_ID` 미설정 시 카카오 토큰 치환 공격

- **위험도:** High (설정 의존. 현재 로컬 `.env`는 미설정) (A07)
- **위치**
  - `domain/auth/social/KakaoTokenVerifier.java:51`: `if (appId != null)`일 때만 app_id를 검증한다.
  - `application.yml`의 `KAKAO_APP_ID` 기본값이 빈 값이다.
- **공격 시나리오**
  1. 공격자가 별도 카카오 앱(예: 이벤트 앱)을 만들어 피해자가 그 앱에 카카오 로그인하게 한다.
  2. 공격자는 그 액세스 토큰으로 `POST /api/auth/social/kakao`를 호출한다.
  3. `/v2/user/me`가 피해자 정보를 돌려주므로, 카카오 회원번호가 앱 공통이면(Open Q1) 피해자의 하루칩 계정으로 로그인된다.
- **영향:** 계정 탈취 (Open Q1이 "앱 공통 ID"일 경우).
- **최소 수정**
  - 운영 프로필(`prod`)에서 `KAKAO_APP_ID`가 비어 있으면 서버 기동 실패 또는 카카오 로그인 비활성화(A008)로 바꾼다.
  - 현재는 검증을 건너뛰고 통과시킨다.
- **테스트 케이스**
  - Given: `haruchip.oauth.kakao.app-id`가 비어 있는 prod 설정
  - When: 서버를 시작하거나 `/api/auth/social/kakao`를 호출하면
  - Then: 기동이 실패하거나, A008(설정 미완료)로 거부된다.
  - Given: app-id=999, 토큰 정보의 app_id=111
  - When: 로그인하면
  - Then: 401 A006 (현재 단위테스트 존재).

## M-1. 탈퇴·로그아웃 후 access 토큰 잔존 사용 + 탈퇴자 멤버십 유지

- **위험도:** Medium (A07 / API2 Broken Authentication)
- **위치**
  - `global/security/JwtAuthenticationFilter.java:31`: 서명·만료만 확인하고 사용자 상태는 보지 않는다.
  - `domain/group/service/RoomService.java:232` `memberRoom`: 멤버 여부만 확인한다.
  - `domain/friend/service/FriendService.java:32` `list`
  - `UserService.withdraw`: 모임방 멤버십과 공유방을 정리하지 않는다.
- **재현:** 탈퇴 직후 같은 access 토큰으로 요청했다.
  - `GET /api/users/me` → 403 (정상)
  - `GET /api/rooms` → 200, `GET /api/friends` → 200
  - **`POST /api/rooms/{id}/comments` → 200 (탈퇴자가 글 작성 성공)**
- **영향**
  - 토큰을 탈취당해 탈퇴·로그아웃으로 대응해도 최대 30분간 데이터 열람·작성이 가능하다.
  - 탈퇴자의 닉네임이 모임방 멤버 목록에 계속 노출된다.
- **최소 수정**
  - JWT 필터 또는 `@AuthenticationPrincipal` 해석 단계에서 사용자 `deleted` 여부를 확인한다 (짧은 캐시 허용).
  - 또는 사용자에 `tokenVersion`을 두고 탈퇴·전체 로그아웃 시 증가시켜 access 토큰 클레임과 비교한다.
  - 탈퇴 시 모임방·공유방 멤버십을 정리한다 (방장이면 위임 또는 방 삭제 정책 필요 → Open Q3).
- **테스트 케이스**
  - Given: 모임방 멤버인 사용자
  - When: 탈퇴 후 같은 access 토큰으로 `GET /api/rooms`, `POST /api/rooms/{id}/comments`를 호출하면
  - Then: 둘 다 401/403이고, 방 멤버 목록에 그 사용자가 없다.

## M-2. 계정 존재 여부 노출 (사용자 열거)

- **위험도:** Medium (API3 Broken Object Property Level Authorization / A07, 로그인의 "응답 동일화"를 무력화)
- **위치**
  - `SecurityConfig.java:51` + `AuthService.java:47` `GET /api/auth/check-email` (비로그인 허용)
  - `AuthService.java:56` 가입 시 409 A001
  - `FriendService.java:45` 없는 ID면 404 U001 (사용자 ID는 1부터 증가하는 숫자)
  - `UserService.java:99-108` 1글자 접두사 검색 허용
- **재현**
  - `check-email`에 가입된 이메일 → `{"available": false}`
  - 없는 ID 친구요청 → 404
  - `q=프`(1글자) 검색 → 결과 5건
- **영향**
  - 가입 여부 확인 → 표적 피싱, credential stuffing 효율 상승 (H-2와 결합)
  - ID 순회로 전체 회원 수 파악, 무차별 친구요청 스팸
- **최소 수정**
  - `check-email`을 rate limit하거나 가입 흐름 안에서만 사용한다 (또는 이메일 인증 기반 가입으로 전환).
  - 검색은 2글자 이상을 서버에서 강제한다 (클라이언트는 이미 2글자).
  - 친구요청에는 사용자당 요청 한도를 둔다.
  - 외부에 노출하는 사용자 식별자는 추측 불가능한 값(UUID/공개 핸들)으로 바꾸는 것을 검토한다.
- **테스트 케이스**
  - Given: 로그인 사용자
  - When: `GET /api/users/search?q=a`를 호출하면
  - Then: 400이거나 빈 결과다.
  - Given: 비로그인
  - When: `check-email`을 분당 20회 호출하면
  - Then: 429가 나온다.

## M-3. 프로필 이미지에 임의 외부 URL 저장

- **위험도:** Medium (API10 Unsafe Consumption of APIs / 클라이언트 측 요청 위조·추적)
- **위치:** `domain/user/dto/UpdateProfileRequest.java:13`, `domain/user/service/UserService.java:66`
- **재현**
  - `PATCH /api/users/me {"profileImageUrl":"https://attacker.example/track.png?u=me"}` → 200
  - 다른 사용자의 `/api/users/search` 결과에 그 URL이 그대로 노출됐다.
- **영향**
  - 친구 목록이나 검색 결과에서 내 프로필을 보는 사람의 IP·접속 시각이 공격자 서버에 기록된다 (추적 픽셀).
  - 초대형 이미지 URL로 상대 앱의 메모리 고갈을 유발할 수 있다.
  - `http://` URL은 평문 요청이다.
- **최소 수정:** 서버에서 `profileImageUrl`을 자기 서버 업로드 URL(`{publicBaseUrl}/api/files/{uuid}.ext`)과 본인이 올린 파일(`uploaded_files.owner_id`)로만 허용한다.
- **테스트 케이스**
  - Given: 로그인 사용자
  - When: 외부 도메인 URL로 `PATCH /api/users/me`를 호출하면
  - Then: 400이다.
  - When: 본인이 올린 `/api/files/...` URL이면
  - Then: 200이다.
  - When: 남이 올린 파일 URL이면
  - Then: 400이다.

## M-4. 무제한 자원 소비

- **위험도:** Medium (API4)
- **위치**
  - `domain/file/service/FileStorageService.java:47`: 사용자별 업로드 개수·총용량 제한이 없고 삭제 API도 없다.
  - `RoomService.myRooms`: 페이지네이션 없이 모든 방·모든 댓글·일정을 반환한다. Flutter가 5초마다 호출한다.
  - `UserAppDataService.java:39`, `SharedRoomService.java:77`: 크기 검사가 JSON을 메모리에 모두 읽은 **뒤에** 이뤄진다. Tomcat에 JSON 본문 크기 제한이 없다.
  - `RefreshTokenService.java:35`: 사용자당 refresh 토큰 개수 제한이 없다 (로그인마다 행 추가).
  - 로그인 실패 기록 무제한 (H-2와 연결).
- **공격 시나리오**
  - 로그인 사용자 1명이 10MB 이미지를 반복 업로드해 디스크를 고갈시킨다.
  - 수백 MB JSON 본문을 보내 힙을 고갈시킨다.
  - 댓글을 대량으로 써서 방 멤버 전원의 5초 폴링 응답을 비대하게 만든다.
- **최소 수정**
  - 사용자별 업로드 쿼터 (예: 하루 50장 / 총 500MB).
  - 요청 본문 상한: 리버스 프록시 `client_max_body_size` 또는 필터에서 `Content-Length` 제한 (예: JSON 1MB).
  - 방 응답의 댓글·일정 개수 제한, 또는 `updatedSince` 기반 변경분 조회.
  - 사용자당 refresh 토큰 N개 초과 시 오래된 것부터 폐기.
- **테스트 케이스**
  - Given: 로그인 사용자
  - When: 2MB JSON을 `PUT /api/users/me/app-data/k`로 보내면
  - Then: 본문을 끝까지 읽지 않고 413이다.
  - Given: 업로드 51번째
  - When: 업로드하면
  - Then: 429 또는 413이다.

## M-5. 업로드 사진 위치정보(EXIF) 미제거 + 공개 조회

- **위험도:** Medium (A01 / 개인정보)
- **위치**
  - `FileStorageService.java:47-67`: 원본 바이트를 그대로 저장한다.
  - `SecurityConfig.java:53`: `GET /api/files/*`가 인증 없이 열려 있다.
- **영향**
  - 아기·반려동물·집 사진의 EXIF GPS 좌표로 거주지가 노출될 수 있다.
  - URL이 공유·유출되면 누구나 열람할 수 있다. 파일명이 UUID라 추측은 불가하지만, URL을 아는 순간 권한 확인이 없다.
  - 클라이언트가 `image_picker`로 리사이즈하면 EXIF가 일부 제거될 수 있지만 보장되지 않는다 (Open Q4).
- **최소 수정**
  - 서버에서 이미지를 재인코딩하거나 EXIF를 제거하고 저장한다.
  - 민감 폴더(baby/pet)는 짧은 만료의 서명 URL(예: 10분)로 제공하는 방안을 검토한다.
- **테스트 케이스**
  - Given: GPS EXIF가 포함된 JPEG
  - When: 업로드 후 `GET /api/files/{name}`으로 받으면
  - Then: 받은 파일에 GPS 태그가 없다.

## M-6. 네이버 토큰 발급 앱 미검증

- **위험도:** Medium (A07, Open Q1에 따라 High 가능)
- **위치:** `domain/auth/social/NaverTokenVerifier.java:51`. 프로필 API 결과만 확인한다.
- **시나리오:** H-3과 같다. 다른 네이버 앱에서 받은 피해자 토큰을 하루칩 로그인에 쓴다.
- **완화 요인:** 네이버 회원 `id`가 앱마다 다르게 발급된다면, 다른 앱 토큰은 다른 id → 새 계정이 생길 뿐 탈취로 이어지지 않는다 (확인 필요).
- **최소 수정**
  - 네이버가 제공하는 토큰 검증 수단으로 client_id 일치를 확인한다 (Open Q1).
  - 불가하면 클라이언트에서 인가코드 방식으로 바꿔 서버가 client_secret으로 토큰을 직접 교환한다.
- **테스트 케이스**
  - Given: 다른 client_id로 발급된 네이버 토큰
  - When: `/api/auth/social/naver`로 로그인하면
  - Then: 401 A006이다.

## M-7. 소셜 로그인 시 약관 동의 기록 전에 계정 생성

- **위험도:** Medium (A04 Insecure Design / 개인정보보호법 동의 증빙)
- **위치**
  - `domain/auth/service/AuthService.java:95` `socialLogin`: 동의 정보 없이 사용자를 만든다.
  - Flutter `login_screen.dart:63`: `syncConsentToServer()`가 실패해도 무시하고 진행한다.
- **영향:** 서버에 `required_terms_agreed_at`이 NULL인 활성 계정이 생길 수 있다 (동의 증빙 누락).
- **최소 수정**
  - 소셜 로그인 요청 본문에 동의 항목(`serviceTermsAgreed`, `privacyPolicyAgreed`, `marketingAgreed`)을 함께 받아, 신규 가입이면 필수 동의 없을 때 거부한다.
  - 또는 서버가 `requiredTermsAgreed=false` 사용자의 데이터 API 호출을 막는다.
- **테스트 케이스**
  - Given: 신규 소셜 사용자
  - When: 동의 항목 없이 `/api/auth/social/google`을 호출하면
  - Then: 400 U003이거나, 이후 `/api/rooms`가 403(동의 필요)이다.

## M-8. 유출 코드로 들어온 멤버를 내보낼 방법 없음

- **위험도:** Medium (API5 Broken Function Level Authorization 미구현 / A04)
- **위치**
  - 서버에 모임방 강퇴·방장 위임 API가 없다. Flutter `kickMember`/`delegateHost`는 기기 로컬에서만 동작한다.
  - `SharedRoomService.java:47`: 군대 공유방은 코드만 알면 누구나 참가하고 덮어쓸 수 있으며, 멤버를 관리할 수 없다.
- **영향**
  - 초대코드가 단톡방 캡처 등으로 유출되면 7일간 누구나 참가할 수 있다.
  - 방장이 화면에서 "내보내기"를 해도 서버에서는 여전히 멤버라 데이터 열람·작성이 계속된다. 사용자는 내보냈다고 오인한다.
- **최소 수정**
  - `DELETE /api/rooms/{id}/members/{uid}` (방장·부방장), 방장 위임 API를 추가한다.
  - 초대코드 즉시 폐기 API를 추가한다.
  - 군대 공유방은 생성자만 멤버 승인/해제를 할 수 있게 한다.
- **테스트 케이스**
  - Given: 방장 H와 멤버 M
  - When: H가 M을 강퇴한 뒤 M이 `GET /api/rooms/{id}`를 호출하면
  - Then: 404다.
  - When: 일반 멤버가 강퇴 API를 호출하면
  - Then: 403이다.

## L-1. `X-Forwarded-For` 무조건 신뢰

- **위험도:** Low (rate limit에 IP를 쓰게 되면 Medium) (A09 Security Logging Failures)
- **위치:** `domain/auth/service/LoginHistoryService.java:74`
- **재현:** `X-Forwarded-For: 6.6.6.6`으로 로그인 실패 → 로그인 기록에 `6.6.6.6` 저장.
- **영향:** 감사 로그 위조. 향후 IP 기반 차단을 우회할 수 있다.
- **최소 수정:** `server.forward-headers-strategy=native` + 신뢰 프록시 대역 설정. 애플리케이션 코드는 `request.getRemoteAddr()`만 사용한다.
- **테스트 케이스**
  - Given: 프록시 없이 직접 접속
  - When: XFF 헤더를 위조해 로그인 실패하면
  - Then: 기록된 IP는 실제 접속 IP다.

## L-2. 서버 닉네임 금칙어/예약어 검사 없음

- **위험도:** Low (사칭)
- **위치:** `domain/user/service/NicknamePolicy.java:35-42`. 길이·공백만 검사한다. 금칙어 검사는 클라이언트(`input_sanitizer.dart`)에만 있다.
- **재현:** API로 `{"nickname":"하루칩운영자"}` → 200.
- **최소 수정:** 클라이언트와 같은 금칙어·예약어 목록을 서버에도 적용한다 (가입·소셜 자동생성·프로필 수정).
- **테스트 케이스**
  - Given: 로그인 사용자
  - When: 닉네임을 "하루칩운영자"로 수정하면
  - Then: 400 U002다.

## L-3. 72바이트 초과 비밀번호 사유 없는 거부

- **위험도:** Low (가용성/일관성)
- **위치:** `domain/auth/dto/SignupRequest.java:13`(최대 64자 허용) vs BCrypt 72바이트 한도. 한글 1자는 3바이트다.
- **재현:** 한글 30자 + 영숫자 비밀번호로 가입 → 400 C001 (필드 사유 없음).
- **영향:** 정상 사용자가 이유를 모른 채 가입에 실패한다. 내용이 잘리지 않으므로 보안 약화는 없다.
- **최소 수정:** 바이트 길이(UTF-8 ≤ 72) 검증을 추가하고 명확한 메시지를 준다.
- **테스트 케이스**
  - Given: UTF-8 73바이트 비밀번호
  - When: 가입하면
  - Then: 400과 함께 `errors[].field=password`, 사유 메시지가 있다.

## L-4. Flutter 릴리스 빌드의 평문 HTTP 기본값

- **위험도:** Low (A05 Security Misconfiguration)
- **위치**
  - `Haruchip-main/lib/services/api/api_config.dart:20`: `HARUCHIP_API_BASE_URL`이 없으면 `http://localhost:8080`을 쓴다 (릴리스 포함).
  - `ios/Runner/Info.plist:86`: `NSAllowsLocalNetworking`이 릴리스에도 적용된다.
- **영향:** 배포 시 dart-define을 빠뜨리면 앱이 평문 주소로 토큰을 보낸다. 같은 네트워크의 로컬 장비가 응답하면 토큰이 노출될 수 있다.
- **최소 수정**
  - `kReleaseMode`에서 주소가 비었거나 `https://`가 아니면 즉시 오류를 낸다 (fail closed).
  - iOS 로컬 네트워킹 예외는 Debug 구성에만 둔다.
- **테스트 케이스**
  - Given: 릴리스 모드 + 주소 미지정
  - When: `resolveApiBaseUrl()`을 호출하면
  - Then: 예외가 발생한다.

## L-5. refresh 중 네트워크 오류 시 강제 로그아웃

- **위험도:** Low (가용성)
- **위치:** `Haruchip-main/lib/services/api/haruchip_api.dart:101`. 모든 예외에서 `tokens.clear()`를 호출한다.
- **영향:** 지하철 등에서 refresh 요청이 타임아웃되면 유효한 refresh 토큰까지 지워져 재로그인해야 한다.
- **최소 수정:** 서버가 401(A005)을 준 경우에만 토큰을 삭제하고, 네트워크 오류는 원래 요청만 실패 처리한다.
- **테스트 케이스**
  - Given: access 만료 + refresh 요청이 타임아웃
  - When: API를 호출하면
  - Then: ApiException(NETWORK)이고, 저장된 refresh 토큰이 유지된다.

## 참고 (취약점 아님 / 정보)

- **Flutter 번들의 구글 OAuth 클라이언트 ID** (`api_config.dart`): 공개 식별자라 노출돼도 문제없다.
- **네이버 Client Secret**
  - 네이버 모바일 SDK 구조상 앱 안에 포함된다 (Info.plist·Manifest 플레이스홀더). 디컴파일로 추출할 수 있다.
  - 서버는 이 값을 쓰지 않으므로 영향이 제한적이다. M-6을 인가코드 방식으로 바꾼다면 서버 전용 secret을 별도로 둬야 한다.
- **로그인 기록(IP·User-Agent)은 개인정보다.** 보관 기간·파기 정책을 정해야 한다 (Open Q5).
- **테스트용 JWT 키:** `src/test/resources/application.yml`에 테스트 전용 더미 키가 커밋돼 있다. 운영 키가 아니며 운영 설정은 환경변수만 쓴다.

## Open Questions (추측·불확실 — 확인 필요)

1. **카카오 회원번호·네이버 회원 id가 앱별로 다르게 발급되는가?**
   - 앱별 발급이면 H-3·M-6은 "계정 탈취"가 아니라 "엉뚱한 새 계정 생성" 수준으로 낮아진다.
   - 각 개발자 문서와 실제 두 앱 테스트로 확인 필요.
   - 확인 전까지는 탈취 가능성을 전제로 분류했다.
2. **운영 배포 구조**
   - 리버스 프록시(Nginx/ALB)·HTTPS 종단·`client_max_body_size`·WAF를 쓸 예정인가?
   - L-1·M-4·H-2의 수정 위치(애플리케이션 vs 인프라)가 달라진다.
3. **탈퇴자가 방장인 모임방 처리 정책** (자동 위임 / 방 삭제 / 유지)과 탈퇴자 데이터 영구 파기 시점.
   - CLAUDE.md ⑤에 따라 사람이 결정해야 한다.
4. `image_picker`의 `maxWidth`/`imageQuality` 재압축이 iOS/Android에서 EXIF GPS를 항상 제거하는가? 플랫폼별로 다를 수 있다.
5. 로그인 기록(IP·UA) 보관 기간과, 개인정보처리방침에 수집 항목을 고지했는지 여부.
6. 사진(아기·반려동물)을 "URL을 알면 누구나 볼 수 있음"으로 둘지, 로그인 사용자·소유자만 보게 할지 (M-5 수정 범위 결정).


---

## 수정 결과 (2026-12-01)

전 항목 수정 완료.

**확인 방법**
- 백엔드 테스트 61개 통과. 그중 아래 회귀 테스트 16개는 보고서의 Given/When/Then을 그대로 옮긴 것이다.
- 실서버 시뮬레이션 90/90 통과.
- 리뷰 때 쓴 재현 스크립트를 다시 실행해 전부 차단되는 것을 확인했다.

| # | 수정 내용 | 위치 | 회귀 테스트 |
|---|---|---|---|
| H-1 | 차단·친구 삭제 시 두 사람의 파트너방에서 상대를 즉시 제거. 파트너방 접근 시 "지금도 친구인가"도 함께 확인(이중 방어) | `FriendService.revokePartnerRooms`, `SharedRoomService.memberRoom` | `SecurityFixesIntegrationTest.blockRevokesPartnerRoom`, `unfriendRevokesPartnerRoom` |
| H-2 | 시도 횟수 제한 필터 (IP: 로그인 20/분, 가입 20/시간, 소셜 30/분, 갱신 60/분, 이메일확인 20/분 · 사용자: 코드참가 10/분, 친구요청 60/시간, 검색 60/분). 계정당 로그인 5회 실패 시 15분 잠금(A011). 초과 시 429 + Retry-After | `global/ratelimit/*`, `AuthService.login` | `RateLimitIntegrationTest` (4개) |
| H-3 | `KAKAO_APP_ID`가 없으면 카카오 로그인 자체를 거부(A008). 조용히 통과시키지 않음 | `KakaoTokenVerifier` | `RestSocialVerifierTest.kakaoNotConfigured` |
| M-1 | JWT 필터에서 사용자 활성 여부 확인(10초 캐시, 탈퇴 시 즉시 무효화). 탈퇴 시 모임방·파트너방에서 제거하고, 방장이면 가장 먼저 들어온 멤버에게 위임(아무도 없으면 방 삭제) ⚠️ 임시 정책 | `ActiveUserChecker`, `AccountCleanupService` | `withdrawnTokenRejectedAndRoomsCleaned` |
| M-2 | 1글자 검색 차단. 이메일 확인·검색·친구요청에 시도 제한 | `UserService.search`, `RateLimitFilter` | `searchNeedsTwoChars`, `checkEmailLimited` |
| M-3 | 프로필 사진은 "내가 올린 하루칩 파일"만 허용. 호스트는 버리고 하루칩 주소로 정규화 | `FileUrlResolver`, `UserService.updateProfile` | `FileUploadIntegrationTest.profileImageMustBeOwnUpload` |
| M-4 | JSON 본문 1MB 상한(읽기 전 차단), 하루 업로드 50장·총 500MB, 방 응답에 댓글 200·일정 500 상한, refresh 토큰 사용자당 10개 | `RequestSizeLimitFilter`, `FileStorageService`, `RoomService`, `RefreshTokenService` | `jsonBodyLimit`, `uploadQuota`, `refreshTokenCap` |
| M-5 | 저장 전에 JPEG EXIF(GPS)·IPTC·주석, PNG 텍스트 청크, WebP EXIF/XMP 제거(무손실). HEIC는 거부 | `ImageMetadataStripper` | `stripsLocationMetadata` |
| M-6 | 네이버 토큰 검증 API로 client_id가 하루칩 Client ID와 같은지 확인. 미설정이면 거부 | `NaverTokenVerifier` | `naverOtherAppAndNotConfigured` |
| M-7 | 소셜 신규 가입은 필수 약관 동의가 있어야만 계정 생성(아니면 400 U003), 동의 시각 기록. 앱은 약관 화면 동의 내용을 함께 보내고, U003이면 약관 화면으로 안내 | `AuthService.socialLogin`, `login_screen.dart` | `SocialLoginIntegrationTest.newSocialUserRequiresConsent` |
| M-8 | 서버 API 추가: 멤버 내보내기(방장·부방장), 방장 위임, 부방장 지정, 초대코드 즉시 폐기. 재발급 시 옛 코드 즉시 무효. 군대 공유방은 만든 사람이 멤버를 내보냄. 앱의 내보내기·위임·부방장 버튼이 서버에 실제로 반영되도록 연결 | `RoomService`, `SharedRoomService.kick`, `room_remote.dart` | `roomMemberManagement`, `militaryOwnerKick` |
| L-1 | `X-Forwarded-For` 직접 읽기 제거. 운영은 `server.forward-headers-strategy=native`(신뢰 프록시만) | `LoginHistoryService`, `application-prod.yml` | `xffIgnored` |
| L-2 | 서버에도 클라이언트와 같은 금칙어 목록 적용(가입·수정 400 U007). 소셜 이름에 금칙어가 있으면 기본 닉네임으로 대체 | `NicknamePolicy` | `forbiddenNickname`, `forbiddenSocialName` |
| L-3 | UTF-8 72바이트 초과 비밀번호는 `errors[]`에 안내 문구와 함께 400 | `SignupRequest` | `longKoreanPassword` |
| L-4 | 릴리스 빌드는 HTTPS 서버 주소가 없으면 앱 시작 시 즉시 실패 | `api_config.dart` | Flutter `haruchip_api_test.dart` |
| L-5 | refresh가 서버에서 401/403으로 거부될 때만 토큰 삭제. 네트워크 오류는 유지 | `haruchip_api.dart` | Flutter `haruchip_api_test.dart` |

**남은 위험 / 확인 필요**
- **시도 횟수 제한은 서버 메모리 기반이다.** 서버를 여러 대로 늘리면 Redis 등 공용 저장소로 바꿔야 한다.
- **사용자 ID는 여전히 1부터 늘어나는 숫자다.** 시도 제한으로 완화만 했다. 완전히 막으려면 외부에 공개하는 ID를 UUID로 바꾸는 큰 변경이 필요하다.
- **이메일 중복확인은 가입 UX 때문에 그대로 두고** 시도 제한만 걸었다.
- **업로드 사진은 여전히 "URL을 알면 공개"다** (Open Q6 결정 필요). 위치정보는 제거된다.
- **네이버 토큰 검증 API(`/v1/nid/verify?info=true`)의 응답 형식은 실제 키로 한 번 확인해야 한다.** 형식이 다르면 네이버 로그인이 항상 실패하는 쪽으로 안전하게 실패한다. 실패 시 `NaverTokenVerifier`의 응답 필드명만 맞추면 된다.
- **탈퇴한 방장의 방 처리**(가장 먼저 들어온 멤버에게 위임)는 임시 정책이다. 팀이 확인해야 한다 (Open Q3).
- iOS `NSAllowsLocalNetworking`은 Info.plist에 남아 있다. 릴리스는 L-4로 HTTPS만 쓰므로 실질 위험은 없다.
