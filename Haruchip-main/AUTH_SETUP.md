# 하루칩 인증 개편: 설정 및 발급 체크리스트 (2026-12-09)

## 목표

- 구글·카카오·네이버·Apple 로그인 SDK에서 받은 인증 정보를 서버에서 검증한다.
- 서버가 발급한 하루칩 JWT Access/Refresh Token은 기존 FlutterSecureStorage에만 보관한다.
- 신규 API는 `POST /api/v1/auth/login/{provider}`, `DELETE /api/v1/users/me`를 목표로 한다.
  기존 앱과 호환되는 동안 기존 경로를 유지하고, 새 경로도 동일한 인증·요청 제한을 적용한다.
- 신규 탈퇴 정책: 확인 후 계정 및 개인 데이터 즉시 삭제. 타인이 소유한 공유 데이터는 삭제하지 않고 필요한 관계만 제거하거나 비식별화한다. Apple 가입자는 토큰 폐기까지 처리한다.

> 설정 파일 분리, iOS Apple 로그인, v1 인증 API, 즉시 탈퇴 로직을 구현했다. Apple 실제 로그인은 Apple Developer 설정/키 발급 및 Mac Xcode 빌드 확인이 필요하다. 기존 15일 보관 정책으로 이미 탈퇴했던 계정만 이전 보관 배치 대상으로 유지한다. 실제 개발/운영 DB에서 회원 삭제를 실행하지 않았다.

## 1. 파일 분리

### 발급값 한 곳에서 관리 (Google / Kakao / Naver)

실제 발급값은 앱 폴더의 `env/social-auth.properties`(Git 제외)에만 입력한다.
기존 로컬 설정으로 처음 파일을 만든 뒤, 이후에는 아래 명령으로 각 파일을 동기화한다.

```sh
dart run tool/sync_social_config.dart
```

명령 실행 시 Flutter `env/dev.json`, Android `social.properties`, iOS `Secrets.xcconfig`, 서버의 제공자 검증 ID가 동기화된다. 기존 Android 파일에서 네이버 시크릿을 처음 옮기는 경우에만 `dart run tool/sync_social_config.dart --import-naver-secret`을 사용한다. 비어 있는 필수 입력은 이름만 안내하며 실제 비밀값을 로그에 표시하지 않는다.

다른 PC·Mac에는 이 소셜 원본 파일만 안전한 비공개 경로로 전달하고 같은 명령을 실행한다. DB/JWT/Apple 키 등 서버 또는 기기별 비밀은 각자의 서버 설정으로 유지하며 소셜 파일에 복사하지 않는다. 실제 키가 들어 있는 파일은 Git에 올리지 않는다.

실행할 백엔드는 앱 폴더 안에 중복 저장된 `haruchip-backend`가 아니라 앱 폴더의 형제인 `../haruchip-backend`이다. 동일한 최신 소스를 Mac/Windows에서 사용해야 v1 API가 맞는다.

| 파일 (현재 앱 폴더 기준) | 용도 | Git |
|---|---|---|
| `../haruchip-backend/src/main/resources/application.yml` | 서버 공통 설정 및 환경변수 참조 | 포함 |
| `../haruchip-backend/src/main/resources/application-local.yml` | 로컬 프로필, 비밀 설정 파일 로드 | 포함 |
| `../haruchip-backend/config/application-secrets.properties.example` | 키 이름만 적은 예시 | 포함 |
| `../haruchip-backend/config/application-secrets.properties` | 실제 DB/JWT 및 소셜 서버 키·ID | **제외** |
| `env/dev.json` | Flutter SDK 공개 식별자 및 서버 주소 (컴파일 시 주입) | 제외 |
| `android/social.properties` | Android SDK에 필요한 카카오·네이버 설정 | 제외 |
| `ios/Flutter/Secrets.xcconfig` | iOS SDK에 필요한 카카오·네이버 설정 및 콜백 | 제외 |
| Apple `AuthKey_*.p8` | Apple 토큰 교환·폐기용 비공개 서명키 | **저장소 밖에 보관** |

운영 서버에서는 환경변수 또는 비밀 저장소를 사용한다. 기존 백엔드 .env는 호환을 위해 유지하며, 환경변수가 properties보다 우선한다. 같은 실행에서 두 방식의 서로 다른 값을 혼용하지 않는다.

`env/dev.json`의 HARUCHIP_API_BASE_URL을 비워 두면 Android 에뮬레이터는 10.0.2.2:8080, iOS 시뮬레이터와 로컬 웹은 localhost:8080을 사용한다. 실기기와 운영 배포는 해당 환경의 주소를 명시한다.

## 2. 콘솔에서 발급·등록할 항목

앱 ID/패키지: `com.haruchip.app`.

| 서비스 | 발급받을 값 | 입력 위치 |
|---|---|---|
| Google | Web OAuth Client ID, iOS OAuth Client ID | Flutter `env/dev.json`: GOOGLE_SERVER_CLIENT_ID, GOOGLE_IOS_CLIENT_ID / 서버 GOOGLE_CLIENT_IDS에 두 ID 쉼표 구분 |
| Google | Android OAuth Client ID 생성 시 Android 패키지와 서명 SHA-1 등록 | Google Cloud Console. 모바일 ID 토큰 로그인에서는 Web Client ID를 serverClientId로 사용 |
| Kakao | Native App Key | Flutter `env/dev.json`, Android `social.properties`, iOS `Secrets.xcconfig` |
| Kakao | JavaScript App Key (향후 웹 연동 시) | Flutter `env/dev.json` |
| Kakao | 앱 ID(숫자) | 서버 KAKAO_APP_ID |
| Kakao | Android 키 해시, iOS 번들 ID | Kakao Developers 플랫폼 설정 |
| Naver | Client ID, Client Secret, 앱 이름, iOS URL Scheme | Android `social.properties`, iOS `Secrets.xcconfig`; 서버에는 NAVER_CLIENT_ID |
| Naver | Android 패키지, iOS 번들 ID/URL Scheme | Naver Developers 앱 설정 |
| Apple | Team ID, Key ID, Sign in with Apple용 .p8 파일 | 서버 APPLE_TEAM_ID, APPLE_KEY_ID, APPLE_PRIVATE_KEY_PATH |
| Apple | Sign in with Apple 활성화, Xcode capability | Apple Developer App ID 및 Xcode Runner (구현 단계) |

Apple의 네이티브 iOS Client ID는 앱 Bundle ID이며, 웹 Apple 로그인까지 구현할 때는 별도 Services ID/도메인 설정이 필요하다. .p8 원문, DB_PASSWORD, JWT_SECRET, Apple 토큰 암호화 키는 모바일에 넣지 않는다. 네이버 네이티브 SDK가 요구하는 Client Secret은 배포 앱에서 추출될 수 있으므로 서버의 보안 비밀과 같은 보호 수준으로 가정하지 않는다.

Apple 토큰 암호화 키는 DB별로 `openssl rand -base64 32`로 생성해 APPLE_TOKEN_ENCRYPTION_KEY에 입력한다. 같은 DB를 여러 서버가 사용한다면 반드시 동일한 키를 사용한다. 이미 Apple 계정이 존재하면 이 키를 교체하거나 잃어버리면 기존 토큰을 폐기할 수 없으므로 보안 백업이 필요하다. Apple 설정이 비어 있으면 서버는 Apple 로그인을 거부하며 다른 로그인에는 영향을 주지 않는다. properties의 .p8 경로는 Windows에서도 슬래시(/)를 사용하거나 역슬래시를 이스케이프한다.

### 기존 MariaDB 스키마

Apple 로그인은 `users.apple_refresh_ciphertext` 컬럼과 Apple provider CHECK 제약을 필요로 한다. 운영 서버는 Flyway `V3__apple_auth.sql`을 적용한다. 로컬에서 기존 MariaDB를 쓰면 백업 후 동일한 V3 SQL을 로컬 DB에 1회 적용한다. 자동 ddl-auto=update에만 의존하면 기존 CHECK가 갱신되지 않을 수 있다. 실제 회원 삭제는 테스트 DB에서만 검증한다.

예시(Mac의 3307 포트를 쓰는 경우, 백엔드 폴더에서 실행):

```sh
mariadb -h 127.0.0.1 -P 3307 -u haruchip -p haruchip < src/main/resources/db/migration/V3__apple_auth.sql
./gradlew bootRun
```

Windows의 3306 등 실제 DB_URL의 포트를 사용한다. 마이그레이션은 별도의 MariaDB 테스트 인스턴스에 기존 Google 테스트 데이터와 새 Apple 테스트 데이터를 넣어 검증했다.

## 3. 완료·검증 순서

- [ ] 실제 콘솔/기기 검증: 구글·카카오·네이버의 iOS/Android 앱 ID, 서버 허용 ID, URL 콜백 설정 일치 확인.
- [x] Apple 코드 추가: `sign_in_with_apple: ^6.1.4`, iOS entitlement, 인증 코드/identity token 서버 전송, 서명·발급자·대상·만료·nonce 검증, 코드 교환과 provider 토큰의 암호화 보관.
- [x] JWT/API 경로 정리: v1 경로와 기존 요청 호환, 인증 실패/취소/네트워크/세션 복원.
- [x] iOS Keychain 권한: 모든 Runner 빌드 구성이 사용하는 Runner.entitlements에 FlutterSecureStorage용 keychain-access-groups를 추가했다.
- [x] 회원 탈퇴: 확인 팝업 → 본인 인증된 삭제 API → Apple provider token 폐기 및 개인 데이터 삭제 → 기존 토큰·현재 계정의 로컬 캐시 삭제 → 로그인 화면.
- [ ] Apple Developer 콘솔 활성화·키 발급 후 Mac 시뮬레이터에서 실계정 로그인 및 테스트 계정 탈퇴 검증.
- [ ] 심사 대비: 개인정보처리방침과 Google Play 제출용 외부 회원 탈퇴 요청 페이지.

## 참고

- [Investment 인증 구조](https://github.com/ssoeun-y/Investment/blob/main/backend/sowenixApi/src/main/java/se/sowl/sowenixApi/common/config/SecurityConfig.java): 서버 Spring OAuth2 세션 기반. 하루칩은 그 설정 분리 방식만 참고하고 모바일 서비스 JWT 인증은 유지한다.
- [Google iOS 설정](https://developers.google.com/identity/sign-in/ios/start-integrating), [Android SHA-1](https://developers.google.com/android/guides/client-auth)
- [Kakao 앱 설정](https://developers.kakao.com/docs/en/app-setting/app), [Naver 앱 등록](https://developers.naver.com/docs/common/openapiguide/appregister.md)
- [Apple 키 발급](https://developer.apple.com/help/account/capabilities/create-a-sign-in-with-apple-private-key), [Apple 탈퇴 및 토큰 폐기](https://developer.apple.com/documentation/technotes/tn3194-handling-account-deletions-and-revoking-tokens-for-sign-in-with-apple)
- [FlutterSecureStorage iOS 권한 설정](https://pub.dev/packages/flutter_secure_storage)
- [Google Play 계정 삭제 요구사항](https://support.google.com/googleplay/android-developer/answer/13327111)
