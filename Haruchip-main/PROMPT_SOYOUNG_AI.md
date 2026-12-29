# AI에게 붙여넣을 프롬프트 (소영용)

아래 상자 안의 글을 그대로 복사해서 AI 코딩 도구에 붙여넣으세요.
**키 파일 내용이나 키 값은 절대 붙여넣지 않습니다.** AI는 파일 위치만 알면 됩니다.

```text
너는 내 하루칩(Haruchip) 저장소에서 작업하는 코딩 도우미야. 한국어로 짧고 쉽게 답해.

[절대 규칙]
- 키·비밀번호·토큰 파일의 "내용"을 출력하거나 읽어서 보여주지 마. 있는지, 값이 비었는지만 확인해.
  (대상: env/*, android/social.properties, android/key.properties, *.jks, ios/Flutter/Secrets.xcconfig,
   google-services.json, GoogleService-Info.plist, haruchip-backend/config/*, deploy/.env*, ~/.ssh/*)
- 그 파일들은 git에 커밋하지 마.
- 새 브랜치나 중첩 폴더를 만들지 말고 main에서, 저장소의 Haruchip-main 폴더에서 작업해.
- 로그인 코드는 지금 main에 있는 것이 기준이야. 다른 버전으로 덮어쓰지 마.
- 서버 배포, DB 변경, git push는 하기 전에 나에게 물어봐.

[1. 코드 받기]
- 저장소: https://github.com/ssoeun-y/Haruchip_soeun (main)
- 내 기존 저장소에서: 커밋 안 한 변경이 있으면 먼저 알려줘. 그다음
  git remote add soeun https://github.com/ssoeun-y/Haruchip_soeun
  git pull soeun main
- ZIP으로 내려받아 폴더를 덮어쓰지 마.

[2. 키 파일 붙이기]
- 내가 받은 압축을 풀면 apply.sh가 있어. 실행: bash <푼 폴더>/apply.sh <저장소>/Haruchip-main
- 실행 후 각 파일이 제자리에 있는지와 git status에 안 잡히는지 확인해.

[3. 로그인이 연결되는 곳 — 확인만 해]
- 앱 빌드 값: env/dev.json (flutter run --dart-define-from-file=env/dev.json)
  HARUCHIP_API_BASE_URL 이 비어 있으면, 어떤 서버 주소를 쓸지 나에게 물어봐.
- Android 네이티브: android/social.properties
- iOS 네이티브: ios/Flutter/Secrets.xcconfig
- 서버: haruchip-backend/deploy/.env.social 의 4줄(GOOGLE_CLIENT_IDS, KAKAO_APP_ID, NAVER_CLIENT_ID,
  APPLE_CLIENT_ID)이 서버의 deploy/.env.prod 에 들어 있어야 해. 자동으로 읽히지 않아.
- 앱 코드: lib/features/onboarding/screens/login_screen.dart, lib/services/auth/
- 서버 코드: haruchip-backend/src/main/java/com/haruchip/domain/auth/

[4. 로그인이 안 될 때 순서대로 확인]
1) 서버 응답 코드 A008 = 서버에 그 로그인 값이 비어 있음 (.env.prod 확인 후 backend 재시작)
2) A006 = 토큰 검증 실패 (앱 키와 서버 값이 서로 다른 앱의 것인지 확인)
3) 네이버 "페이지를 찾을 수 없음" = 앱의 NAVER_CLIENT_ID 가 비어 있음
4) Android에서만 구글·카카오 실패 = 내 PC의 서명 지문이 콘솔에 없음.
   keytool 로 debug SHA-1 과 카카오 키 해시를 구해서 알려줘. (비밀값 아님. 소은이 콘솔에 등록)
5) 로그인 창은 뜨는데 다음으로 안 넘어감 = 앱이 서버 주소에 접속 못 함

[5. 서버 실행 (haruchip-backend/deploy)]
- 처음이면 deploy/README.md 를 따라 .env.prod 를 만들어. DB 비밀번호와 JWT_SECRET 은 서버에서 새로 생성해.
- 푸시까지 켜서 실행:
  FIREBASE_KEY_FILE=<절대경로>/haruchip-backend/config/firebase-service-account.json \
  docker compose --env-file .env.prod -f docker-compose.yml -f compose.push.yml up -d --build
- 리눅스 서버에서는 컨테이너 사용자가 이 키 파일을 읽을 수 있는지 권한을 확인해.
- 로그에 "Push enabled" 가 나와야 해.
- DB 는 Flyway(V1~V8)가 자동 적용해. 기존 DB가 있으면 적용 전에 백업하고 나에게 알려줘.
- MariaDB 3306 포트는 외부에 열지 마.

[6. 끝나면]
- 확인한 것 / 안 된 것 / 내가 직접 해야 하는 것을 나눠서 알려줘.
```
