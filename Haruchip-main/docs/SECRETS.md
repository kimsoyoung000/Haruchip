# Git 에 올리지 않는 파일

새 PC에서 시작하는 사람은 아래 파일을 직접 만들어야 합니다. 실제 값은 저장소가 아닌 비공개 경로로 전달받습니다.
경로는 `Haruchip-main/` 기준입니다.

## 1. 소셜 로그인 (원본 하나만 채우면 됩니다)

```sh
cp env/social-auth.properties.example env/social-auth.properties   # 값 입력
cp haruchip-backend/config/application-secrets.properties.example \
   haruchip-backend/config/application-secrets.properties          # DB/JWT/Apple 값 입력
dart run tool/sync_social_config.dart
```

| 파일 | 내용 | 만드는 방법 |
|---|---|---|
| `env/social-auth.properties` | 구글·카카오·네이버 발급값 | 직접 입력 |
| `env/dev.json` | 앱 공개 식별자, 서버 주소 | 동기화 명령 |
| `android/social.properties` | Android SDK 키 | 동기화 명령 |
| `ios/Flutter/Secrets.xcconfig` | iOS SDK 키 | 동기화 명령 |
| `haruchip-backend/config/application-secrets.properties` | DB 비밀번호, JWT, Apple 설정 | 직접 입력 |

발급 절차는 `AUTH_SETUP.md` 를 봅니다. 그 문서의 `../haruchip-backend` 는 예전 구조이며, 지금은 `haruchip-backend/` 입니다.

## 2. 서버 접속 · 배포 (저장소 밖에만 보관)

| 항목 | 보관 위치 |
|---|---|
| 서버 SSH 개인 키 | 각자의 `~/.ssh/` (`chmod 600`) |
| Apple `AuthKey_*.p8` | 저장소 밖, 경로만 설정에 입력 |
| Android 서명 키 `*.jks`, `key.properties` | 저장소 밖 |
| 운영 환경변수 (`haruchip-backend/deploy/.env.prod.example` 참고) | 서버 |
| DB 자격 증명, DB 덤프 | 저장소 밖 |

SSH 키는 공유하지 않습니다. 새 사람은 자기 키를 만들고 **공개 키(`.pub`)만** 서버 관리자에게 전달합니다.

```sh
ssh-keygen -t ed25519 -f ~/.ssh/haruchip
```
