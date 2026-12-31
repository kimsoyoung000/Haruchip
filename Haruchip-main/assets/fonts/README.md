# HaruChip 커스텀 한글 글꼴 파일 안내

현재 앱의 글꼴 설정(`lib/core/theme/app_font_settings_provider.dart`)은 아래 5종의 글꼴 패밀리명과 OS 내장 폴백 패밀리를 함께 연결해 두었습니다.

실제 원폰트 파일을 번들링하려면 아래 무료 배포 폰트 파일을 이 폴더(`assets/fonts/`)에 넣고 `pubspec.yaml`의 `fonts:` 주석을 해제한 뒤 `flutter pub get`을 실행하세요.

| 설정 항목 | `fontFamily` | 파일명 |
| --- | --- | --- |
| 프리텐다드 | `Pretendard` | `Pretendard-Regular.otf`, `Pretendard-Bold.otf` |
| 나눔스퀘어라운드 | `NanumSquareRound` | `NanumSquareRoundR.ttf`, `NanumSquareRoundB.ttf` |
| 마루부리 | `MaruBuri` | `MaruBuri-Regular.ttf`, `MaruBuri-Bold.ttf` |
| 쿠키런 | `CookieRun` | `CookieRunRegular.ttf`, `CookieRunBold.ttf` |
| 지마켓산스 | `GmarketSans` | `GmarketSansTTFMedium.ttf`, `GmarketSansTTFBold.ttf` |
