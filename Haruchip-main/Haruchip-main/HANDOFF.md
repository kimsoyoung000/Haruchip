# HANDOFF — 하루칩 다음 세션 인계서

> 작성: 2026-12-01 · 담당: 소은
> **다음 세션은 이 파일부터 끝까지 읽고 시작한다.** 그다음 `Haruchip-main/CLAUDE.md`, 필요한 부분만 `soyung.md`를 읽는다.
> 이 파일에 적힌 규칙은 CLAUDE.md와 같은 효력이다. 둘이 다르면 **더 엄격한 쪽**을 따른다.

---

## 0. 다음 세션에 그대로 붙여 넣을 프롬프트

```
~/Desktop/haruchip/Haruchip-main/HANDOFF.md 를 끝까지 읽고 §1 규칙을 지켜.
§4 "다음 할 일"을 P1부터 순서대로 진행해. 끝난 항목은 HANDOFF.md 체크박스와
soyung.md(새 섹션)에 기록해. 규칙에 걸리는 결정은 멈추고 나한테 물어봐.
```

---

## 1. 절대 규칙 (어기면 작업 무효)

### 1-1. 건드리지 말 것

| 대상 | 이유 |
|---|---|
| `haruchip-backend/.env`, `env/dev.json`, `android/social.properties`, `ios/Flutter/Secrets.xcconfig` | 실제 키·비밀번호. **열람·출력·복사·커밋 금지.** 값이 필요하면 `set -a; source .env; set +a`로 환경변수로만 쓴다 |
| `/usr/local/mysql` (기존 MySQL, 3306 포트) | 이 Mac의 다른 프로젝트용. 끄기·삭제·설정 변경 금지 |
| `/opt/homebrew/etc/my.cnf.d/haruchip.cnf` | MariaDB 3307 포트 설정. 바꾸면 로컬 DB가 안 뜬다 |
| 로컬 DB `haruchip`의 데이터 | 시뮬레이션·로그인 기록이 쌓여 있다. `DROP`/`TRUNCATE`/전체 `DELETE` 금지. 스키마 변경은 `ALTER TABLE ... ADD`만, 먼저 사용자에게 알린다 |
| 기존 화면 디자인·도메인 로직 | TASK.md §0: 카테고리 상세, 커플 재회 계산, 생일 2열 그리드, 군대 진급/휴가, 반려동물, 한글 캘린더 피커, 4대 탭, 모임 시스템 등 **삭제·변경 금지** |
| 디자인 토큰 | 코너 16~20px, 파스텔 톤온톤, 폰트 유지. 새 색은 `lib/design_system/colors.dart`에 토큰으로만 추가 |
| `test/` 기존 실패 44개 | 원래 코드에서도 실패하던 것. **고치려고 테스트를 지우거나 skip 처리 금지.** 새 실패만 0개로 유지 |
| 전역 환경 (`flutter upgrade`, `brew upgrade`, 전역 설정) | 권한 정책상 금지. 필요하면 사용자에게 명령어만 알려 준다 |

### 1-2. 반드시 지킬 것

1. **git commit / push 금지.** 사용자가 명시적으로 "커밋해"라고 할 때만 한다. 커밋하게 되면 `main`이 아닌 새 브랜치에서 한다.
2. **Firebase 재도입 금지.** 패키지·설정 파일·`google-services.json`·`GoogleService-Info.plist`를 다시 추가하지 않는다.
3. **애플 로그인 재도입 금지.** 로그인은 구글·카카오·네이버 3종만 쓴다.
4. **비밀값을 출력하지 않는다.** 로그·답변·문서·테스트 코드 어디에도 실제 키, 토큰, 비밀번호를 쓰지 않는다. 예시 파일(`*.example`)에는 키 이름만 넣는다.
5. **영구 삭제 로직은 실행 전에 사람 확인.** 탈퇴 데이터 파기, 휴지통 30일 파기 배치 등은 만들기 전에 정책을 확인받는다 (CLAUDE.md ⑤).
6. **새 정책을 임의로 정하지 않는다.** 기획서·CLAUDE.md에 없는 규칙이 필요하면 멈추고 묻는다. 어쩔 수 없이 임시로 정했다면 §5 "팀 결정 대기"에 적는다.
7. **인증·타인 데이터 코드는 테스트 2개 이상.** CLAUDE.md §9 OWASP 체크리스트를 자체 점검한다.
8. **모든 변경은 `soyung.md`에 새 섹션으로 기록한다.** 형식은 "무엇을 / 왜 / 검증 결과"로 쓰고, 기존 섹션은 고치지 말고 뒤에 이어서 쓴다.
9. **운영(prod)에서 `ddl-auto: update` 금지.** 운영 스키마는 `validate`이고, 변경은 SQL 마이그레이션으로만 한다.
10. **끝낼 때 검증 3종을 모두 통과해야 "완료"라고 말한다** (§3-3). 실패하면 실패했다고 그대로 보고한다.
11. **백엔드 서버는 작업이 끝나면 끈다** (8080 포트). MariaDB는 켜 둔다.

### 1-3. 멈추고 사용자에게 물을 때

- 담당 폴더 밖 파일을 고쳐야 할 때. 담당 폴더는 `Haruchip-main/lib/*`, `Haruchip-main/test/*`, 네이티브 설정, `haruchip-backend/*`이다.
- DB 스키마를 바꿔야 할 때. 로컬 DB에 `ALTER`하기 전에 묻는다.
- 실제 소셜 키·계정이 필요할 때.
- 클라우드 서버나 유료 서비스(AWS, RDS 등)를 만들어야 할 때. **계정 생성·결제는 하지 않는다.**

---

## 2. 프로젝트 현재 상태 (2026-12-01 기준)

### 2-1. 구조

```
~/Desktop/haruchip/                 ← git 루트 (branch: main, 커밋 안 함)
└── Haruchip-main/
    ├── HANDOFF.md                  ← 이 파일
    ├── soyung.md                   ← 전체 작업 기록 (§0~§16)
    ├── TASK.md                     ← 원래 작업 지시서 (설정/위젯/캘린더)
    ├── Haruchip-main/              ← Flutter 앱 (CLAUDE.md 여기)
    └── haruchip-backend/           ← Spring Boot 백엔드
```

### 2-2. 기술 스택

| 영역 | 내용 |
|---|---|
| 백엔드 | Spring Boot 3.5.14, Java 21 (Gradle toolchain), Gradle 8.14.3, JPA/Hibernate 6, jjwt 0.12.6 |
| DB | MariaDB 13.1.2, **포트 3307**, DB `haruchip`, 계정 `haruchip` (`brew services`로 상시 실행) |
| 테스트 DB | H2 인메모리, MariaDB 모드. 컨텍스트마다 `haruchip-${random.uuid}` |
| 앱 | Flutter 3.50.1 (사용자가 직접 업그레이드). Dio, flutter_secure_storage, google_sign_in v7, kakao_flutter_sdk_user ^2.1.0, flutter_naver_login ^2.1.1 |
| 동기화 | Firestore 리스너 대신 폴링. 모임방 5초, 공유방 10초 |

### 2-3. 끝난 일

- [x] 원본 레포 clone, Firebase 사용처 전수 조사
- [x] 백엔드 신규 구축: 엔티티 16개 / 테이블 16개, 에러 규격, JWT 필터, CORS
- [x] 인증
  - 이메일 가입·로그인과 소셜(구글 JWKS, 카카오 앱ID, 네이버 client_id 검증)
  - Refresh 토큰은 해시로 저장하고, 쓸 때마다 교체하며, 재사용을 탐지한다
  - 로그인 기록(`login_histories`) 저장
- [x] API: 앱데이터, 친구, 모임방(내보내기·방장위임·부방장·초대코드 폐기), 공유방(커플/군대), 사진 업로드, 약관 동의, 탈퇴
- [x] **Firebase 완전 제거**: 패키지, 설정 파일, 코드, Xcode 참조 전부
- [x] **애플 로그인 제거, 네이버 추가**: 로그인 UI는 브랜드 버튼 3개
- [x] 로컬 MariaDB 설치(3307), 실서버 시뮬레이션 스크립트 작성 → 버그 수정
- [x] 보안 리뷰 16건 → **전부 수정 + 회귀 테스트** (`haruchip-backend/docs/security-review-2026-12-01.md`)
- [x] 소셜 키 발급 가이드 (soyung.md §15)
- [x] CLAUDE.md 갱신 (Firebase → 백엔드, 로그인 3종, 시크릿 파일 위치)

### 2-4. 마지막 검증 결과 (이 숫자가 기준선)

| 항목 | 결과 |
|---|---|
| 백엔드 테스트 `./gradlew test` | **66 / 66 통과** |
| 실서버 시뮬레이션 `simulate_auth.py` | **97 / 97 통과** |
| Flutter 테스트 | **409 통과 / 44 실패** (44개는 원래부터 실패 → 새 실패 0이 기준) |
| `flutter analyze` | 에러 0. 기존 material.dart 안내 등 243건 (기존 테스트의 unused import 경고 포함), 이번 변경의 새 경고 없음 |
| 웹 릴리스 빌드 | 성공 |

### 2-5. 현재 실행 상태

- MariaDB: **켜져 있음** (3307)
- 백엔드 서버: **꺼져 있음** (8080)

---

## 3. 자주 쓰는 명령어

### 3-1. 백엔드

```bash
cd ~/Desktop/haruchip/Haruchip-main/haruchip-backend
./gradlew test                                   # 단위·통합 테스트 (H2)
set -a; source .env; set +a; ./gradlew bootRun   # 서버 실행 (로컬 MariaDB)
python3 -I scripts/simulate_auth.py              # 서버 켠 상태에서 97개 시나리오
./gradlew exportSchema && cp build/generated-schema.sql docs/schema.sql   # 스키마 재생성
lsof -ti tcp:8080 | xargs kill                   # 서버 종료
```

### 3-2. 앱

```bash
cd ~/Desktop/haruchip/Haruchip-main/Haruchip-main
flutter pub get
flutter analyze
flutter test                                     # 402 / 44 가 기준
flutter run --dart-define-from-file=env/dev.json
```

### 3-3. "완료"라고 말하기 전 검증 3종

1. `./gradlew test` 전부 통과
2. 서버를 켜고 `simulate_auth.py`가 전부 통과하면 서버를 끈다
3. `flutter test`의 실패가 **44개를 넘지 않는다**. 실패 목록이 기준선과 같은지도 확인한다.

---

## 4. 다음 할 일 (우선순위 순)

### P1. 앱 ID 변경 → `com.haruchip.app`

- [x] Android namespace/applicationId 변경, MainActivity를 `kotlin/com/haruchip/app/`으로 이동
- [x] iOS 앱/RunnerTests Bundle Identifier 변경 (6곳)
- [x] macOS 앱/RunnerTests 변경, 회사/저작권 이름 정리
- [x] Linux APPLICATION_ID, Windows 회사/저작권 변경
- [x] 앱 소스·설정에서 기존 `com.example` 잔여 0건 확인 (키 파일·빌드 산출물 제외)
- [x] 카카오/네이버 URL 스킴은 키/개발자센터 설정 기반임을 확인. 앱 ID 변경 뒤 플랫폼 등록은 P4
- [x] soyung.md §17에 기록

### P2. 남겨 둔 위험 2건 정리

- [x] **공개 회원번호 UUID v4 적용**: users.public_id, 앱/친구/모임/공유방 응답과 입력, JWT sub를 전환. 내부 숫자 PK/FK와 기존 데이터는 유지.
- [x] 기존 로컬 DB를 먼저 백업하고, 26명에게 UUID를 채움. 16개 테이블의 행 개수가 모두 보존됨을 확인. 새 컬럼 NOT NULL/UNIQUE까지 적용.
  - 소은 승인: 처음에 데이터 보존 변경 승인, 제약 설정 설명 후 **“데이터 관리에 용이한대로”** 답변 (2026-12-01).
  - 이 승인은 이번 public_id 컬럼에만 해당. 앞으로 다른 스키마 변경은 다시 확인.
- [x] 기존 커플방 코드는 DB에 그대로 보존. 외부 경계에서 UUID 코드로 변환. 기존 일정 참여자의 숫자 UID도 응답에서 UUID로 변환.
- [x] **사진 접근은 로그인 + 매 요청 권한 검사**로 전환. 소은이 **“복사한 주소도 로그인·권한 확인 필수”**를 선택했으므로, 1시간 서명 링크 방식은 쓰지 않는다. FILE_URL_SECRET도 필요 없음.
- [x] 프로필 사진: 본인·현재 친구만. 비친구 검색 결과/관계 응답에서 사진 주소 숨김. URL을 알아도 서버에서 차단.
- [x] 일반 사진: 본인 또는 사진이 공유된 방의 현재 멤버만. 업로더만 자기 사진을 새로 공유할 수 있음. 탈퇴·차단·강퇴·방 나가기 후 다음 요청부터 접근 거부.
- [x] Flutter 이미지 요청을 인증 API로 통합. 만료 토큰 자동 갱신, 외부 호스트에 토큰 전송 금지, 리다이렉트 금지, 영구 이미지 캐시 미사용. 디자인 유지.
- [x] 보안 회귀 테스트 + 실서버 사진 접근 시나리오 추가, OWASP 자체 점검 기록 (`docs/security-public-ids-files.md`).

**영향:** 기존 숫자 sub 토큰은 무효이므로 다시 로그인해야 한다. 이미 전달·저장된 이미지 사본까지 원격 삭제하는 기능은 아니다.

### P3. 서버용(운영) DB

- [x] Flyway core/mysql 도입. `V1__init.sql`(기존 16개 테이블) + `V2__public_user_ids.sql`. prod만 활성화, Hibernate validate 유지. H2는 비활성화, local의 기존 update 설정은 유지.
- [x] 배포 Dockerfile/compose 작성. Java 21 non-root, MariaDB 11.4, DB 포트 미공개, 데이터/업로드 별도 볼륨, 앱 CRUD 계정과 DDL 계정 분리.
- [x] compose 정적 검사 및 초기화/백업 셸 문법 검사 통과.
- [x] **Docker 이미지 빌드·컨테이너 실행 검증**: MariaDB 11.4.14 + Java 21 non-root(UID 999), Flyway V1/V2 → validate → **97/97 통과**. 실제 백업 스크립트와 백업 압축 검사도 통과. 검증용 컨테이너 종료, 볼륨 보존.
- [x] 기존 3307 MariaDB에 **별도 `haruchip_prod_test`**와 앱/마이그레이션 계정 생성. 기존 DB와 분리.
- [x] prod 리허설: Flyway V1/V2 → Hibernate validate → 실제 API **97/97 통과**. 앱 계정에 DDL 권한 없음 확인.
- [x] 기존 로컬 DB도 자동 변경을 끈 validate 모드로 기동 → 실제 API **97/97 통과**.
- [x] 운영 체크리스트, 백업/새 DB 복원 방법 문서화: `haruchip-backend/deploy/README.md`.
- [x] 비밀값은 `.env.prod-test` 및 `deploy/.env.prod-rehearsal`에 권한 600으로 생성, git 제외. 원래 키 파일 4개는 열람/출력/수정하지 않음 (`.env`는 허용된 source 방식으로 서버 실행에만 사용).
- [ ] 실제 서버 선택·가입·결제·배포는 하지 않음. 소은이 서버를 정한 뒤 별도 진행.

### P4. 사용자가 직접 할 일 (Claude는 안내만)

- [ ] 키 발급: 카카오, 네이버, 구글 (soyung.md §15). **P1 앱 ID 변경이 끝난 뒤에** 등록한다.
- [ ] 키 파일 4개 채우기: `.env`, `env/dev.json`, `social.properties`, `Secrets.xcconfig`
- [ ] `cd ios && pod install`, 실기기에서 3종 로그인을 1회씩 해 본다. 네이버 verify 응답 형식이 맞는지 확인하는 목적이다.

### P5. 이후 백로그 (지시 있을 때만)

- TASK.md A/B/C: 설정 화면, 위젯, 외부 캘린더 연동. **감사 리포트를 먼저 쓰고 우선순위를 확인받은 뒤 구현한다** (TASK.md §1).
- 카테고리·일정·휴지통 CRUD API: 엔티티와 Repository만 있다.
- Firestore 기존 데이터 이관: `users.legacy_firebase_uid`로 매칭. 기존 데이터가 실제로 있는지부터 확인한다.
- 시도 횟수 제한을 Redis로 바꾼다 (서버 2대 이상일 때).
- `package:flutter/material.dart` → `material_ui` 전환 (Flutter 3.50 안내). 프로젝트 전체가 대상이라 별도 작업으로 한다.
- 공지·투표·정산: 지금은 기기 로컬이고, 서버 API가 없다.

---

## 5. 팀 결정 대기 (임의로 정하지 말 것)

| 항목 | 현재 임시 상태 | 바꿀 곳 |
|---|---|---|
| 탈퇴한 방장의 방 | 가장 먼저 들어온 멤버에게 방장 위임, 없으면 방 삭제 | `AccountCleanupService` |
| 탈퇴 회원 데이터 영구 파기 시점 | Soft Delete + 토큰 폐기만. 파기 배치 없음 | — |
| 휴지통 30일 자동 파기 | 조회 쿼리만 있고 배치 없음 | `TrashItemRepository` |
| 같은 이메일의 소셜/이메일 계정 자동 연결 | 연결 안 함 | `AuthService` |
| 로그인 기록 보관 기간 | 무기한 | — |
| 시도 횟수 제한 숫자 | 로그인 IP당 분당 20회, 계정당 5회 실패 시 15분 잠금 등 | `application.yml` `haruchip.rate-limit.*` |
| 사진 공개 범위 | **결정됨:** 프로필=본인/친구, 일반=본인/현재 공유방 멤버. 복사 URL도 인증 필수, 서명 URL 만료 방식 미사용 | `FileAccessService`, `SharedFileReferences`, Flutter `protected_image.dart` |

---

## 6. 알려진 함정 (이미 한 번 겪은 것)

- **포트 3306은 기존 MySQL**이 쓰고 있다. MariaDB는 반드시 3307이다. `application.yml`의 기본 URL은 3306이므로 꼭 `.env`를 불러온 뒤 실행한다.
- **JVM 시간대는 UTC** (`build.gradle`의 `user.timezone`, `JpaConfig`). 바꾸면 DB 시각이 9시간 밀린다.
- Refresh 재사용 폐기는 `RefreshTokenRevoker`(REQUIRES_NEW)에 있다. 일반 트랜잭션으로 합치면 롤백되어 폐기가 안 된다.
- 테스트 H2 URL은 `jdbc:h2:mem:haruchip-${random.uuid}`이다. 고정 이름으로 바꾸면 테스트끼리 ID가 꼬인다.
- Spring Security 기본 비밀번호 로그는 자동설정 제외로 막았다. 다시 켜지 않는다.
- 엔티티를 바꾸면 로컬 DB(`ddl-auto: update`)는 컬럼을 추가하지만 **NOT NULL 기존 행 문제**가 생길 수 있다 → 수동 `ALTER` 후 `docs/schema.sql`을 다시 생성한다.
- `flutter upgrade` 같은 전역 변경은 권한 정책에 막힌다. 사용자에게 요청한다.
- git 루트는 `~/Desktop/haruchip`이다 (`Haruchip-main` 위). 경로를 헷갈리지 않는다.


## 7. 이번 세션 검증·보존 메모 (2026-12-01)

- 최종 백엔드 66/66, 로컬 및 운영 DB 시뮬레이션 각 97/97.
- Flutter 404 통과/44 실패. 작업 전 직접 실행한 402/44와 실패 이름을 비교해 동일함을 확인. 테스트 삭제/skip 없음.
- `./gradlew bootJar`, `exportSchema` 성공. 실제 Android/iOS 실기기 빌드는 아직 P4.
- 기존 로컬 DB의 사전 백업: 백엔드 `backups/before-public-id-*.sql` (600, git 제외). 데이터가 들어 있으므로 출력/공유/커밋 금지.
- 시뮬레이션이 새 테스트 계정과 데이터를 추가했으며 삭제하지 않았다. 기존 데이터/3306 MySQL/3307 설정은 보존.
- 백엔드 8080은 작업 후 종료. 호스트 MariaDB 3307은 유지. 커밋/푸시 없음.
- Docker 실행/백업 검증까지 통과. 남은 순서: P4 키 발급/실기기 로그인 → 필요한 서버 선택. §5의 나머지 정책은 여전히 미정이며 이번 작업에서 바꾸지 않음.

- Flutter 기존 실패 44개의 이름은 `haruchip-backend/docs/flutter-test-baseline-2026-12-01.json`에 보존했다.
- Docker 리허설 프로젝트 `haruchip-deploy-verified`는 97/97 및 백업 검증 후 컨테이너 종료. 실패한 초기 리허설 프로젝트 `haruchip-deploy-check`, `haruchip-deploy-final`도 컨테이너만 종료했다. 세 프로젝트의 DB/업로드 볼륨은 삭제하지 않았다. 정리가 필요하면 데이터 삭제 승인을 별도로 받는다.

- Docker Desktop은 검증을 위해 잠시 실행한 뒤 작업 전처럼 종료했다. Docker 볼륨과 호스트 MariaDB 데이터/설정은 보존했다.

- 카카오 키 입력 지원(soyung.md §18): 실제 앱 키 파일 3개가 없어 예시로 새로 생성(600, git 제외)하고 편집기로 열었다. 카카오 키는 미입력. 실제 파일 내용 열람/출력 없이 사용자 직접 입력 방식. P4 키 입력/실기기 확인은 아직 미완료.

- soyung.md §19: 사용자 지시로 전체 키 설정 통합은 중단. dev.json에 네이버 입력 항목만 추가했으며 실제 SDK 연결은 기존 Android/iOS 네이티브 설정을 계속 사용한다. 기존 Google ID는 콘솔 소유권 미확인, 값은 보존했다.


## 8. 시작 시 로그인 필수 (2026-12-01, soyung.md §20)

- 사용자 확정: 스플래시 다음은 로그인. 서버 로그인 성공 전 권한/카테고리/홈으로 게스트 진행 금지.
- 가입 약관은 로그인 절차 중 명시적으로 동의받고, 성공 후 권한 안내 → 카테고리로 연결. 취소·실패·서버 미연결 시 로그인 화면 유지. 유효한 기존 로그인 세션은 유지.
- 로그인 화면 및 권한 화면의 비인증 진행 경로 차단. 디자인/도메인 변경 없음, 실제 키 파일 열람/수정 없음.
- 최종 검증: 백엔드 66/66, 서버 시뮬레이션 97/97, Flutter 409 통과/기존과 같은 실패 44개, 새 실패 0. analyze 에러 0. 서버 종료, MariaDB 유지, 커밋/푸시 없음.


## 9. 보관용 Git 푸시 (2026-12-02, soyung.md §21)

- 사용자가 현재 작업 push를 명시적으로 요청했다. `feature/haruchip-backend-auth-20261202`에 커밋하고 origin으로 푸시한다. main 직접 변경 금지 및 비밀파일 제외 규칙은 유지한다.
- 최근 검증 수치: 백엔드 66/66, 시뮬레이션 97/97, Flutter 409/기존 실패 44. IDE 산출물/개인 설정/키/업로드/백업은 제외.
- Chrome 카카오 로그인 미지원은 확인된 제한이며 이번 푸시에서 새로 웹 로그인 구현을 추가하지 않았다.

- 푸시 대상 변경: origin은 ssoeun-y 계정 쓰기 권한 없음으로 403 거부. 사용자가 ssoeun-y/Haruchip_soeun 저장소를 대체 대상으로 지정했고 push 권한을 확인했다. origin을 유지하고 soeun 원격에 같은 feature 브랜치로 보관한다. soyung.md §21 후속 참고.
