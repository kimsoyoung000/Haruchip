import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../api/api_config.dart';
import 'social_auth_errors.dart';

/// 구글 로그인 — 구글 SDK 로 idToken 만 받아오고, 검증·계정 처리는 하루칩 서버가 한다.
/// (Firebase Auth 제거, 2026-12-01)
///
/// - Android: [SocialKeys.googleServerClientId](웹 클라이언트 ID)를 serverClientId 로 넘겨야
///   서버가 aud 를 검증할 수 있는 idToken 이 나온다.
/// - iOS: GoogleService-Info.plist 대신 [SocialKeys.googleIosClientId] 를 clientId 로 넘긴다.
///   (Info.plist 의 URL 스킴 = 역순 클라이언트 ID 는 그대로 유지)
/// - 웹: google_sign_in v7 은 웹에서 authenticate() 를 지원하지 않는다(전용 버튼 렌더링 필요) → 안내 후 중단.
class GoogleAuthService {
  GoogleAuthService._();

  static final GoogleAuthService instance = GoogleAuthService._();

  Future<void>? _initFuture;

  bool get _hasRequiredClientIds {
    if (SocialKeys.googleServerClientId.isEmpty) return false;
    if (defaultTargetPlatform == TargetPlatform.iOS &&
        SocialKeys.googleIosClientId.isEmpty) {
      return false;
    }
    return true;
  }

  Future<void> _ensureInitialized() async {
    if (!_hasRequiredClientIds) {
      throw const AuthUnavailableException(
        '구글 로그인 클라이언트 ID가 설정되지 않았어요 (--dart-define-from-file=env/dev.json 확인).',
      );
    }
    final future = _initFuture ??= GoogleSignIn.instance.initialize(
      clientId: defaultTargetPlatform == TargetPlatform.iOS
          ? SocialKeys.googleIosClientId
          : null,
      serverClientId: SocialKeys.googleServerClientId,
    );
    try {
      await future;
    } catch (_) {
      // 초기화 실패를 영구 캐시하지 않고 다음 로그인에서 재시도한다.
      if (identical(_initFuture, future)) _initFuture = null;
      rethrow;
    }
  }

  /// 구글 계정 선택 → idToken 반환. 취소하면 [AuthCancelledException].
  Future<String> obtainIdToken() async {
    if (kIsWeb) {
      throw const AuthUnavailableException('웹에서는 아직 구글 로그인을 지원하지 않아요. 앱에서 이용해주세요.');
    }
    try {
      await _ensureInitialized();
      final account = await GoogleSignIn.instance.authenticate();
      final idToken = account.authentication.idToken;
      if (idToken == null) {
        throw const AuthUnavailableException('구글 로그인 설정을 확인해주세요 (serverClientId).');
      }
      return idToken;
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) throw const AuthCancelledException();
      // 원인 파악용: 구글이 준 짧은 사유(예: [28444] Developer console is not set up correctly)를 함께 보여준다.
      // 토큰·계정 정보는 들어 있지 않다.
      final detail = (e.description ?? '').replaceAll(RegExp(r'\s+'), ' ').trim();
      final shortDetail = detail.length > 120 ? '${detail.substring(0, 120)}…' : detail;
      throw AuthUnavailableException(
        '구글 로그인 설정 또는 인증을 확인해주세요 (${e.code.name}${shortDetail.isEmpty ? '' : ': $shortDetail'}).',
      );
    }
  }

  /// 구글 캘린더 일정 쓰기 권한 (일정 추가·수정·삭제만, 캘린더 목록·설정은 안 건드림).
  static const calendarScopes = ['https://www.googleapis.com/auth/calendar.events'];

  /// 구글 캘린더 API 용 access token (soyung.md §30).
  /// - [interactive] false: 이미 허용했으면 화면 없이 토큰을 받는다. 허용한 적 없으면 null.
  /// - [interactive] true: 권한 동의 화면을 띄운다 (설정의 "구글 캘린더 연결" 버튼에서만). 취소하면 [AuthCancelledException].
  /// 토큰은 메모리에서만 쓰고 저장·로그하지 않는다. 만료 갱신은 구글 SDK가 한다.
  Future<String?> calendarAccessToken({required bool interactive}) async {
    if (kIsWeb) return null;
    if (!interactive && !_hasRequiredClientIds) return null;
    await _ensureInitialized();
    final client = GoogleSignIn.instance.authorizationClient;
    try {
      final authz = interactive
          ? await client.authorizeScopes(calendarScopes)
          : await client.authorizationForScopes(calendarScopes);
      return authz?.accessToken;
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) throw const AuthCancelledException();
      rethrow;
    }
  }

  /// 서버가 401 을 준 토큰을 SDK 캐시에서 지워, 다음 요청 때 새 토큰을 받게 한다.
  Future<void> clearCalendarToken(String accessToken) async {
    if (kIsWeb || !_hasRequiredClientIds) return;
    await _ensureInitialized();
    await GoogleSignIn.instance.authorizationClient.clearAuthorizationToken(accessToken: accessToken);
  }

  Future<void> signOut() async {
    if (kIsWeb || _initFuture == null || !_hasRequiredClientIds) return;
    await _ensureInitialized();
    await GoogleSignIn.instance.signOut();
  }
}
