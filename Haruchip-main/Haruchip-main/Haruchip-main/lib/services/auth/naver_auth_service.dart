import 'package:flutter/foundation.dart';
import 'package:flutter_naver_login/flutter_naver_login.dart';
import 'package:flutter_naver_login/interface/types/naver_login_status.dart';

import 'social_auth_errors.dart';

/// 네이버 로그인 — 네이버 SDK 로 액세스 토큰을 받아 하루칩 서버에 넘긴다.
/// 클라이언트 ID/시크릿/앱 이름은 네이티브 설정(Android strings.xml, iOS Info.plist)에 둔다 — soyung.md 참고.
/// 웹은 네이버 SDK 미지원.
class NaverAuthService {
  NaverAuthService._();

  static final NaverAuthService instance = NaverAuthService._();

  Future<String> obtainAccessToken() async {
    if (kIsWeb) {
      throw const AuthUnavailableException('웹에서는 아직 네이버 로그인을 지원하지 않아요. 앱에서 이용해주세요.');
    }
    final result = await FlutterNaverLogin.logIn();
    switch (result.status) {
      case NaverLoginStatus.loggedIn:
        final fromResult = result.accessToken?.accessToken;
        if (fromResult != null && fromResult.isNotEmpty) return fromResult;
        final current = await FlutterNaverLogin.getCurrentAccessToken();
        if (current.accessToken.isEmpty) {
          throw const AuthUnavailableException('네이버 로그인 토큰을 받지 못했어요.');
        }
        return current.accessToken;
      case NaverLoginStatus.loggedOut:
        throw const AuthCancelledException();
      case NaverLoginStatus.error:
        final msg = result.errorMessage ?? '';
        if (msg.toLowerCase().contains('cancel')) throw const AuthCancelledException();
        throw AuthUnavailableException(msg.isEmpty ? '네이버 로그인에 실패했어요.' : '네이버 로그인에 실패했어요: $msg');
    }
  }

  Future<void> signOut() async {
    if (kIsWeb) return;
    try {
      await FlutterNaverLogin.logOut();
    } catch (_) {}
  }
}
