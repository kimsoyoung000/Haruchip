/// 사용자가 소셜 로그인 창을 닫거나 취소했을 때 — 화면에서는 조용히 무시한다.
class AuthCancelledException implements Exception {
  const AuthCancelledException();

  @override
  String toString() => '로그인을 취소했어요.';
}

/// 소셜 SDK 설정(앱 키 등)이 빠졌거나 지원하지 않는 플랫폼일 때.
class AuthUnavailableException implements Exception {
  const AuthUnavailableException(this.message);

  final String message;

  @override
  String toString() => message;
}
