# haruchip-backend

하루칩 Spring Boot 백엔드 (Firebase Auth / Firestore 대체).
Spring Boot 3.5 · Java 21 · Spring Data JPA (Hibernate 6) · MariaDB 10.11/11.x (utf8mb4_unicode_ci) · JWT

자세한 변경 이력과 설계 설명은 상위 폴더의 [`../soyung.md`](../soyung.md)를 보세요.

## 실행

로컬 전용 키는 `config/application-secrets.properties.example`을
`config/application-secrets.properties`로 복사해 입력한다. local 프로필이 자동으로
읽으므로 `./gradlew bootRun`만 실행해도 된다. 기존 .env/환경변수 방식은 그대로 지원한다
(환경변수가 우선). 실제 properties 파일과 Apple .p8 파일은 커밋 금지.
신규 인증 설정 및 발급 목록은 [앱 인증 설정 안내](../Haruchip-main/AUTH_SETUP.md)를 참고.

```bash
# 1) MariaDB에 DB 만들기 (docs/schema.sql 상단의 CREATE DATABASE 참고)
# 2) 환경변수 설정 (.env.example 참고. 실제 값은 커밋 금지)
export DB_URL='jdbc:mariadb://127.0.0.1:3307/haruchip'
export DB_USERNAME=haruchip DB_PASSWORD=****
export JWT_SECRET="$(openssl rand -base64 48)"
export GOOGLE_CLIENT_IDS=...  NAVER_CLIENT_ID=...  KAKAO_APP_ID=...

# 3) 실행 (bootRun 은 local 프로필을 자동 지정: ddl-auto=update. 그 외 실행 방식은 SPRING_PROFILES_ACTIVE 를 직접 지정)
./gradlew bootRun
curl localhost:8080/api/health   # {"status":"UP"}
```

Java 21이 설치돼 있지 않아도 Gradle 툴체인(foojay)이 자동으로 내려받습니다.

## 명령어

| 명령 | 설명 |
|---|---|
| `./gradlew test` | 전체 테스트 (H2, MariaDB 모드) |
| `./gradlew exportSchema` | 엔티티 기준 MariaDB DDL 생성 → `build/generated-schema.sql` |
| `./gradlew bootJar` | 실행 jar 빌드 → `build/libs/` |

## 프로필

- `local`(bootRun 이 자동 지정; 운영 jar 에는 기본 프로필이 없다): `ddl-auto=update`, localhost CORS 허용
- `prod`: Flyway 마이그레이션 → `ddl-auto=validate`. 앱/마이그레이션 계정을 분리한다. [운영 DB 및 배포 안내](deploy/README.md)를 따른다.

## 공개 ID / 사진 권한

API의 회원 ID 및 JWT sub는 UUID v4다. 내부 숫자 PK/FK는 서버 안에 유지한다. 기존 숫자 기반 토큰은 더 이상 유효하지 않으므로 다시 로그인한다. 기존 커플방의 저장 코드는 유지하고 API 경계에서 UUID 코드로 변환한다.

`GET /api/files/{fileName}`은 Bearer 토큰과 현재 권한이 필요하다. URL을 복사해도 비로그인은 401, 권한이 없으면 404다. 프로필 사진은 본인·현재 친구만, 일반 사진은 본인 또는 사진이 공유된 방의 현재 멤버만 볼 수 있다. 다른 사람의 개인 사진을 공유방에 임의 등록할 수 없다. 응답은 `Cache-Control: no-store`이고 앱은 인증 API를 통해 이미지 바이트를 받는다. 만료 링크만으로 접근을 허용하는 방식은 사용하지 않는다.
