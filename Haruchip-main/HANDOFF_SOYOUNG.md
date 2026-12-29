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

## 우리가 한 일
- 로그인: 구글·카카오·네이버 키 연결, 서버 값 누락으로 안 되던 것 수정. 구글 로그인은 iOS 시뮬레이터에서 성공 확인
- 로그인 후 닉네임 설정 필수
- 친구: `#닉네임` 검색 → 요청 → 수락, 다시 알림(10분에 한 번). **요청이 서버로 안 가던 버그 수정**
- 푸시 알림(Android): 요청·다시 알림·수락. 앱이 꺼진 상태 수신을 에뮬레이터에서 확인
- DB: 명세서의 테이블과 추가 컬럼 반영 (Flyway V1~V8), 팔레트 36색·덕질 그룹 67팀·멤버 452명 입력
- 정산: 계산·표시·송금 화면 수정, 영수증 인식 확인
- 달력: 구글 캘린더 연동, 네이버 캘린더 연동 코드와 버튼
- 홈페이지·개인정보처리방침·이용약관: https://ssoeun-y.github.io/Haruchip_soeun/

## DB 상태 (중요)
아래 12개 테이블은 **만들어져 있지만 서버 코드가 아직 읽고 쓰지 않아요.** 해당 데이터는 지금
`user_app_data` 등 기존 방식으로 저장됩니다. 전용 테이블을 쓰려면 API를 새로 만들고 데이터를 옮겨야 해요.

`category_palette_swatches, category_default_themes, category_custom_tags, fandom_catalog_groups,
fandom_catalog_members, fandom_user_profiles, couple_relationships, couple_reunion_periods,
y2k_diary_days, y2k_diary_todos, schedule_item_room_links, user_widget_configs`

## 남은 일 — 소영
- [ ] 코드 받기, 키 붙이기
- [ ] 서버 배포: `.env.prod` 작성(`.env.social` 4줄 포함), 푸시 compose 함께 실행
- [ ] HTTPS 주소 만들기 → `env/dev.json`의 `HARUCHIP_API_BASE_URL`에 넣기
- [ ] 서버 보안 점검 (3306 비공개, 백업)
- [ ] Android 실기기에서 로그인·푸시 확인 (**Android 소셜 로그인은 아직 시험 전**)
- [ ] 소영 PC의 debug SHA-1 / 카카오 키 해시를 소은에게 전달

## 남은 일 — 소은
- [ ] 키 압축 전달, 서버 IP·사용자 이름 확인해서 전달
- [ ] Google(Android OAuth SHA-1)·카카오(키 해시) 콘솔에 지문 등록
- [ ] 네이버 캘린더를 실제 계정으로 시험
- [ ] Google·네이버 앱 검수 신청, Google 화면의 홈페이지/도메인 저장 확인
- [ ] 앱 아이콘 이미지 준비 (지금은 Flutter 기본 아이콘)
- [ ] Google Play 개발자 계정
- [ ] (아이폰 출시 시) Apple Developer 계정 → Apple 로그인·APNs 푸시

## 같이 정할 일
- 수익 분배를 문서로 남기기, 수익 받을 계좌
- 결제·광고는 아직 없음

## 알려진 상태
- 아이폰 푸시는 없음 (Apple 유료 계정 필요). 앱이 켜져 있을 때의 배너·알림센터는 동작
- 자동 테스트 46개는 이번 작업 전부터 실패 중 (새로 깨진 것 없음)
- 실기기 시험은 아직 안 함
