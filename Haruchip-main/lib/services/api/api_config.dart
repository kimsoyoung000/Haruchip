import 'package:flutter/foundation.dart';

/// 하루칩 백엔드(Spring Boot) 주소.
///
/// 빌드 시 `--dart-define=HARUCHIP_API_BASE_URL=https://api.haruchip.com` 로 주입한다
/// (CLAUDE.md §3 — 환경별 값은 코드에 하드코딩하지 않는다). 비어 있으면 로컬 개발 서버:
/// - Android 에뮬레이터: 10.0.2.2 가 PC 의 localhost
/// - iOS 시뮬레이터 / macOS / 웹: localhost
const String _kDefinedBaseUrl = String.fromEnvironment('HARUCHIP_API_BASE_URL');
const String _kDefinedSiteBaseUrl =
    String.fromEnvironment('HARUCHIP_SITE_BASE_URL');

/// 개인정보처리방침·계정 삭제 안내 등 정적 정책 페이지 URL을 빌드 환경 변수 기준으로 조합한다.
/// (공개 저장소 보호를 위해 도메인을 코드에 하드코딩하지 않는다.)
Uri? resolvePublicSiteUri(String path) {
  final rawBase = _kDefinedSiteBaseUrl.trim().isNotEmpty
      ? _kDefinedSiteBaseUrl.trim()
      : _kDefinedBaseUrl.trim();
  if (rawBase.isEmpty) return null;
  final base = rawBase.endsWith('/')
      ? rawBase.substring(0, rawBase.length - 1)
      : rawBase;
  final normalizedPath = path.startsWith('/') ? path : '/$path';
  final uri = Uri.tryParse('$base$normalizedPath');
  if (uri == null || !(uri.isScheme('https') || uri.isScheme('http'))) {
    return null;
  }
  return uri;
}

String resolveApiBaseUrl({bool release = kReleaseMode}) {
  final defined = _kDefinedBaseUrl.endsWith('/')
      ? _kDefinedBaseUrl.substring(0, _kDefinedBaseUrl.length - 1)
      : _kDefinedBaseUrl;
  return pickApiBaseUrl(defined: defined, release: release);
}

/// 릴리스 빌드는 HTTPS 서버 주소가 반드시 주입돼야 한다 — 빠뜨리면 평문 localhost 로
/// 토큰을 보내게 되므로 시작 단계에서 바로 실패시킨다 (보안 리뷰 L-4, fail closed).
String pickApiBaseUrl({required String defined, required bool release}) {
  if (release) {
    if (!defined.startsWith('https://')) {
      throw StateError('릴리스 빌드에는 HTTPS 서버 주소가 필요합니다: --dart-define=HARUCHIP_API_BASE_URL=https://...');
    }
    return defined;
  }
  if (defined.isNotEmpty) return defined;
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    return 'http://10.0.2.2:8080';
  }
  return 'http://localhost:8080';
}

/// 소셜 SDK 키 — 전부 빌드 시 주입 (env/dev.json → --dart-define-from-file).
/// 카카오 네이티브 앱 키 / 네이버 클라이언트 ID·시크릿은 앱에 포함되는 값이라
/// 서버 비밀키와 달리 "공개 식별자"지만, 그래도 커밋하지 않고 환경 파일로 관리한다.
abstract final class SocialKeys {
  static const kakaoNativeAppKey = String.fromEnvironment('KAKAO_NATIVE_APP_KEY');
  static const kakaoJavaScriptAppKey = String.fromEnvironment('KAKAO_JAVASCRIPT_APP_KEY');

  /// 구글: Android 는 웹 클라이언트 ID(serverClientId) 가 있어야 백엔드가 검증할 idToken 이 나온다.
  static const googleServerClientId = String.fromEnvironment(
    'GOOGLE_SERVER_CLIENT_ID',
    defaultValue: '932846129523-thk0m57ug48ff3hbn5necvd78eqqpbu9.apps.googleusercontent.com',
  );

  /// 구글: iOS 클라이언트 ID (Firebase 제거로 GoogleService-Info.plist 대신 여기서 넘긴다)
  static const googleIosClientId = String.fromEnvironment(
    'GOOGLE_IOS_CLIENT_ID',
    defaultValue: '932846129523-k3t7n73798jvfkftrhdf5gn3cqho1k31.apps.googleusercontent.com',
  );
}
