# 하루칩 인수인계 (2026-12-30, 소은 → 소영)

## 코드 받는 법
소영 저장소의 마지막 커밋(`6d56fdd 오류 수정 최종 버전 1.1`)은 이미 이 main에 포함돼 있어요.

    git remote add soeun https://github.com/ssoeun-y/Haruchip_soeun
    git pull soeun main

**ZIP 다운로드는 쓰지 마세요.** `Haruchip_soeun-main/Haruchip-main/...`처럼 폴더가 겹칩니다.
저장소 안의 앱 폴더는 지금처럼 `Haruchip-main` 하나예요.

## 키 파일
git에 없어요. 소은이 AirDrop/USB로 주는 압축을 풀고 `apply.sh`를 실행하세요.
AI에게는 `PROMPT_SOYOUNG_AI.md`의 글만 붙여넣고, **키는 보내지 마세요.**

## 지금 바로 전부 시험하기
1. `git pull soeun main` 후 압축의 `apply.sh` 실행 ("이미 있음"이 나온 파일은 옛 값일 수 있으니 압축 것으로 바꾸세요)
2. Docker를 켜고 `sh haruchip-backend/deploy/run-local.sh` (서버·DB·푸시가 내 PC에서 실행)
3. Android 에뮬레이터: `flutter run --dart-define-from-file=env/dev.json`
   - Android 빌드는 Flutter 3.44.9 + Java 21
   - 키 파일이 있으면 debug도 릴리스 키로 서명돼서 **지문 등록 없이** 카카오·구글 로그인이 됩니다
   - 이전에 깔린 앱이 있으면 서명이 달라 먼저 삭제해야 합니다
4. Android 실기기: `adb reverse tcp:8080 tcp:8080` 후 3번 명령에 `--dart-define=HARUCHIP_API_BASE_URL=http://localhost:8080` 추가
5. 구글 로그인은 기기 설정에 구글 계정이 있어야 합니다

확인된 것: Android 에뮬레이터 카카오 로그인 성공, 네이버는 로그인 화면까지. **Android 구글 로그인은 아직 성공 확인 전**

## 우리가 한 일
- 로그인: 구글·카카오·네이버 키 연결, 서버 값 누락으로 안 되던 것 수정. 구글 로그인은 iOS 시뮬레이터에서 성공 확인
- 로그인 후 닉네임 설정 필수
- 친구: `#닉네임` 검색 → 요청 → 수락, 다시 알림(10분에 한 번). **요청이 서버로 안 가던 버그 수정**
- 푸시 알림(Android): 요청·다시 알림·수락. 앱이 꺼진 상태 수신을 에뮬레이터에서 확인
- DB: 명세서의 테이블과 추가 컬럼 반영 (Flyway V1~V8), 팔레트 36색·덕질 그룹 67팀·멤버 452명 입력
- 정산: 계산·표시·송금 화면 수정, 영수증 인식 확인
- 달력: 구글 캘린더 연동, 네이버 캘린더 연동 코드와 버튼
- 홈페이지·개인정보처리방침·이용약관: https://ssoeun-y.github.io/Haruchip_soeun/

## DB 상태
- 연결됨(앱이 저장하면 서버가 채움): 커플 관계·재회 이력, 다이어리·투두, 커스텀 태그, 덕질 프로필, 일정-모임 연결
  (`domain/projection/DomainProjection.java`. 원본은 기존 테이블이고 전용 테이블이 따라갑니다)
- 기존에 저장돼 있던 데이터는 다음에 다시 저장될 때 채워집니다
- 팔레트·덕질 카탈로그 4개: 값은 입력돼 있고, 앱은 아직 내장 목록을 씁니다
- `user_widget_configs`: 위젯 설정은 기기에만 저장하는 설계라 비워 둡니다
- 새 기기에서 다이어리·태그·여행 등이 내려오지 않던 버그를 고쳤습니다

## 남은 일 — 소영
- [ ] 코드 받기, 키 붙이기
- [ ] 서버 배포: `haruchip-backend/deploy/native/README.md` 순서대로 (Docker로 할 경우 `deploy/README.md` + `compose.push.yml`)
- [ ] HTTPS 주소 만들기 → `env/dev.json`의 `HARUCHIP_API_BASE_URL`에 넣기
- [ ] 서버 보안 점검 (3306 비공개, 백업)
- [ ] Android 실기기에서 로그인·푸시 확인 (Android 구글·네이버 로그인은 성공 확인 전)

## 남은 일 — 소은
- [ ] 키 압축 전달, 서버 IP·사용자 이름 확인해서 전달
- [x] Google 콘솔에 서명 SHA-1 등록 (릴리스, 소은 PC debug)
- [x] 카카오 콘솔에 키 해시 등록 (릴리스, 소은 PC debug)
- [ ] 네이버 캘린더를 실제 계정으로 시험
- [ ] Google·네이버 앱 검수 신청, Google 화면의 홈페이지/도메인 저장 확인
- [x] 앱 아이콘 적용 (Android·iOS), 스토어용 `assets/store/play_icon_512.png`
- [ ] Google Play 개발자 계정
- [ ] (아이폰 출시 시) Apple Developer 계정 → Apple 로그인·APNs 푸시

## 출시 빌드 (서버 주소가 생긴 뒤)
    export GRADLE_OPTS="-Dorg.gradle.java.home=/opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home"
    flutter build appbundle --release --dart-define-from-file=env/dev.json --dart-define=HARUCHIP_API_BASE_URL=https://실제주소

Android Studio 내장 Java 17로 빌드하면 Java가 중간에 죽어서 위 첫 줄이 필요합니다.
임시 주소로 빌드·실행은 확인했습니다. 결과물: `build/app/outputs/bundle/release/app-release.aab`

## 같이 정할 일
- 수익 분배를 문서로 남기기, 수익 받을 계좌
- 결제·광고는 아직 없음

## 알려진 상태
- 아이폰 푸시는 없음 (Apple 유료 계정 필요). 앱이 켜져 있을 때의 배너·알림센터는 동작
- 자동 테스트 46개는 이번 작업 전부터 실패 중 (새로 깨진 것 없음)
- 실기기 시험은 아직 안 함
