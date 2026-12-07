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

  Future<void> _ensureInitialized() {
    return _initFuture ??= GoogleSignIn.instance.initialize(
      clientId: defaultTargetPlatform == TargetPlatform.iOS ? SocialKeys.googleIosClientId : null,
      serverClientId: SocialKeys.googleServerClientId,
    );
  }

  /// 구글 계정 선택 → idToken 반환. 취소하면 [AuthCancelledException].
  Future<String> obtainIdToken() async {
    if (kIsWeb) {
      throw const AuthUnavailableException('웹에서는 아직 구글 로그인을 지원하지 않아요. 앱에서 이용해주세요.');
    }
    await _ensureInitialized();
    try {
      final account = await GoogleSignIn.instance.authenticate();
      final idToken = account.authentication.idToken;
      if (idToken == null) {
        throw const AuthUnavailableException('구글 로그인 설정을 확인해주세요 (serverClientId).');
      }
      return idToken;
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) throw const AuthCancelledException();
      rethrow;
    }
  }

  Future<void> signOut() async {
    if (kIsWeb) return;
    await _ensureInitialized();
    await GoogleSignIn.instance.signOut();
  }
}
