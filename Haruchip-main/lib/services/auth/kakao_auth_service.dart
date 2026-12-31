import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:kakao_flutter_sdk_user/kakao_flutter_sdk_user.dart';

import '../api/api_config.dart';
import 'social_auth_errors.dart';

/// 카카오 로그인 — 카카오 SDK 로 액세스 토큰을 받아 하루칩 서버에 넘긴다.
///
/// 카카오톡 앱이 있으면 카카오톡으로, 없거나 실패하면 카카오계정(웹뷰)으로 로그인한다.
/// 앱 키는 `--dart-define=KAKAO_NATIVE_APP_KEY=...` 로 주입하고, Android/iOS 네이티브 설정
/// (AndroidManifest 의 kakao{KEY} 스킴, Info.plist URL 스킴)도 같은 키로 맞춰야 한다 — soyung.md 참고.
class KakaoAuthService {
  KakaoAuthService._();

  static final KakaoAuthService instance = KakaoAuthService._();

  bool _initialized = false;

  /// main() 에서 한 번 호출. 키가 없으면 초기화하지 않는다(카카오 버튼을 누르면 안내).
  Future<void> init() async {
    if (_initialized) return;
    if (SocialKeys.kakaoNativeAppKey.isEmpty && SocialKeys.kakaoJavaScriptAppKey.isEmpty) return;
    await KakaoSdk.init(
      nativeAppKey: SocialKeys.kakaoNativeAppKey.isEmpty ? null : SocialKeys.kakaoNativeAppKey,
      javaScriptAppKey: SocialKeys.kakaoJavaScriptAppKey.isEmpty ? null : SocialKeys.kakaoJavaScriptAppKey,
    );
    _initialized = true;
  }

  Future<String> obtainAccessToken() async {
    if (kIsWeb) {
      throw const AuthUnavailableException('웹 카카오 로그인은 아직 준비 중이에요. 앱에서 이용해주세요.');
    }
    if (SocialKeys.kakaoNativeAppKey.isEmpty) {
      throw const AuthUnavailableException('카카오 네이티브 앱 키가 설정되지 않았어요.');
    }
    await init();
    if (!_initialized) {
      throw const AuthUnavailableException('카카오 앱 키가 설정되지 않았어요 (KAKAO_NATIVE_APP_KEY).');
    }
    try {
      OAuthToken token;
      if (await isKakaoTalkInstalled()) {
        try {
          token = await UserApi.instance.loginWithKakaoTalk();
        } catch (e) {
          // 카카오톡 로그인 화면에서 사용자가 취소한 경우엔 계정 로그인으로 넘어가지 않는다
          if (_isCancel(e)) rethrow;
          token = await UserApi.instance.loginWithKakaoAccount();
        }
      } else {
        token = await UserApi.instance.loginWithKakaoAccount();
      }
      return token.accessToken;
    } catch (e) {
      if (_isCancel(e)) throw const AuthCancelledException();
      rethrow;
    }
  }

  static bool _isCancel(Object e) =>
      (e is PlatformException && e.code == 'CANCELED') ||
      (e is KakaoClientException && e.reason == ClientErrorCause.cancelled) ||
      (e is KakaoAuthException && e.error == AuthErrorCause.accessDenied);

  /// 카카오 SDK에서 현재 로그인된 카카오 계정의 이메일을 보조 조회한다.
  ///
  /// 서버가 이메일 미인증/재로그인 미갱신 등으로 `email`을 비워 내려준 경우
  /// 프로필 표시를 보완하기 위한 용도이며, 동의 미설정·네트워크 오류 시 null 반환.
  Future<String?> fetchAccountEmailBestEffort() async {
    if (kIsWeb) return null;
    try {
      await init();
      if (!_initialized) return null;
      final user = await UserApi.instance.me();
      final email = user.kakaoAccount?.email?.trim();
      if (email != null && email.isNotEmpty) return email;
    } catch (_) {}
    return null;
  }

  Future<void> signOut() async {
    if (!_initialized) return;
    try {
      await UserApi.instance.logout();
    } catch (_) {
      // 카카오 쪽 토큰이 이미 만료된 경우 등 — 하루칩 로그아웃은 계속 진행
    }
  }
}
