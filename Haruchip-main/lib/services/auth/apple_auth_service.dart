import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

import 'social_auth_errors.dart';

/// Apple 인증 코드와 ID 토큰은 서버에서 검증하고 즉시 교환한다.
/// Apple 비밀키 및 refresh token 원문은 앱에 보관하지 않는다.
class AppleAuthService {
  AppleAuthService._();
  static final instance = AppleAuthService._();

  static bool get supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  Future<Map<String, dynamic>> obtainCredential() async {
    if (!supported || !await SignInWithApple.isAvailable()) {
      throw const AuthUnavailableException('이 기기에서는 Apple 로그인을 사용할 수 없어요.');
    }
    final random = Random.secure();
    final nonce = sha256.convert(List<int>.generate(32, (_) => random.nextInt(256))).toString();
    try {
      final credential = await SignInWithApple.getAppleIDCredential(
        scopes: [AppleIDAuthorizationScopes.email, AppleIDAuthorizationScopes.fullName],
        nonce: nonce,
      );
      final token = credential.identityToken;
      if (token == null || token.isEmpty || credential.authorizationCode.isEmpty) {
        throw const AuthUnavailableException('Apple 인증 정보를 받지 못했어요.');
      }
      final rawName = [credential.familyName, credential.givenName]
          .whereType<String>()
          .where((v) => v.trim().isNotEmpty)
          .join()
          .replaceAll(RegExp(r'\s+'), '');
      final name = rawName.length > 10 ? rawName.substring(0, 10) : rawName;
      return {
        'idToken': token,
        'authorizationCode': credential.authorizationCode,
        'nonce': nonce,
        if (name.length >= 2) 'nickname': name,
      };
    } on SignInWithAppleAuthorizationException catch (e) {
      if (e.code == AuthorizationErrorCode.canceled) throw const AuthCancelledException();
      throw const AuthUnavailableException('Apple 로그인에 실패했어요. Apple 계정과 앱 설정을 확인해주세요.');
    }
  }
}
