import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint;

import '../../models/user/app_user.dart';
import '../api/haruchip_api.dart';
import 'apple_auth_service.dart';
import 'google_auth_service.dart';
import 'kakao_auth_service.dart';
import 'naver_auth_service.dart';

/// 로그인 결과 — [isNewUser] 가 true 면 방금 가입한 계정 → 온보딩(카테고리 선택)으로.
class AuthResult {
  const AuthResult({required this.user, required this.isNewUser});

  final AppUser user;
  final bool isNewUser;
}

/// 소셜 로그인으로 처음 가입할 때 함께 보내는 약관 동의 (서버는 신규 가입 시 필수 동의가 없으면 400 U003)
class SignupConsent {
  const SignupConsent({
    required this.serviceTermsAgreed,
    required this.privacyPolicyAgreed,
    this.marketingAgreed = false,
  });

  final bool serviceTermsAgreed;
  final bool privacyPolicyAgreed;
  final bool marketingAgreed;

  Map<String, dynamic> toJson() => {
        'serviceTermsAgreed': serviceTermsAgreed,
        'privacyPolicyAgreed': privacyPolicyAgreed,
        'marketingAgreed': marketingAgreed,
      };
}

/// 하루칩 통합 인증 서비스 — Firebase Auth 를 하루칩 백엔드(JWT)로 교체 (2026-12-01).
///
/// 로그인 방식: 구글 · 카카오 · 네이버 (애플 제거).
/// 흐름: 소셜 SDK 로 토큰 받기 → `POST /api/auth/social/{provider}` → 서버가 검증 후 하루칩 토큰 발급
///       → [TokenStore](보안 저장소)에 저장 → [authStateChanges] 로 앱 전체에 알림.
/// 앱 재실행 시 [restoreSession] 이 저장된 토큰으로 `GET /api/users/me` 를 불러 로그인 상태를 복원한다.
class AuthService {
  AuthService._();

  static final AuthService instance = AuthService._();

  HaruchipApi? _api;
  Future<void> Function(String uid)? _onAccountDeleted;
  Future<void> Function(String? uid)? _onSignedOut;
  AppUser? _current;
  final StreamController<AppUser?> _changes = StreamController<AppUser?>.broadcast();

  /// main() 에서 API 클라이언트를 연결한다. 테스트에선 연결하지 않아 항상 비로그인.
  void configure(
    HaruchipApi api, {
    Future<void> Function(String uid)? onAccountDeleted,
    Future<void> Function(String? uid)? onSignedOut,
    void Function()? onSessionExpired,
  }) {
    _api = api;
    _onAccountDeleted = onAccountDeleted;
    _onSignedOut = onSignedOut;
    api.onSessionExpired = () {
      final wasLoggedIn = isLoggedIn;
      final prevUid = _current?.id;
      _set(null);
      if (wasLoggedIn) {
        unawaited(_quietly(() async => _onSignedOut?.call(prevUid)));
        onSessionExpired?.call();
      }
    };
  }

  HaruchipApi? get api => _api;

  /// 현재 로그인 사용자 (비로그인 null)
  AppUser? get currentUser => _current;

  bool get isLoggedIn => _current != null;

  /// 로그인 상태 스트림 — 구독하면 현재 값을 먼저 한 번 받는다.
  Stream<AppUser?> get authStateChanges async* {
    yield _current;
    yield* _changes.stream;
  }

  void _set(AppUser? user) {
    _current = user;
    _changes.add(user);
  }

  /// 서버 응답의 `email`이 비어 있을 때(예: 카카오 재로그인 미갱신·미인증 이메일),
  /// 카카오 SDK에서 보조로 계정 이메일을 읽어 표시 값을 보완한다.
  Future<AppUser> _enrichKakaoEmailIfEmpty(AppUser user) async {
    if (user.email.trim().isNotEmpty || user.provider != 'kakao') {
      return user;
    }
    final fallbackEmail =
        await KakaoAuthService.instance.fetchAccountEmailBestEffort();
    if (fallbackEmail == null || fallbackEmail.isEmpty) {
      return user;
    }
    return user.copyWith(email: fallbackEmail);
  }

  /// 앱 시작 시: 저장된 토큰이 있으면 내 정보를 불러와 로그인 상태 복원.
  /// 토큰이 무효(401/403)면 지우고 비로그인. 네트워크 오류면 토큰은 남겨두고 일단 비로그인으로 시작.
  Future<void> restoreSession() async {
    final api = _api;
    if (api == null) return;
    if (await api.tokens.readAccess() == null) {
      _set(null);
      return;
    }
    try {
      final me = await api.get<Map<String, dynamic>>('/api/users/me');
      if (me == null) {
        _set(null);
        return;
      }
      final parsed = await _enrichKakaoEmailIfEmpty(AppUser.fromJson(me));
      _set(parsed);
    } on ApiException catch (e) {
      if (e.status == 401 || e.status == 403) await api.tokens.clear();
      _set(null);
    } catch (_) {
      _set(null);
    }
  }

  /// 서버에서 내 정보를 다시 읽어 갱신 (프로필 수정 후 등)
  Future<AppUser?> reloadMe() async {
    final api = _api;
    if (api == null || _current == null) return _current;
    final me = await api.get<Map<String, dynamic>>('/api/users/me');
    if (me == null) return _current;
    final parsed = await _enrichKakaoEmailIfEmpty(AppUser.fromJson(me));
    final preserved = (parsed.email.isEmpty && _current!.email.isNotEmpty)
        ? parsed.copyWith(email: _current!.email)
        : parsed;
    _set(preserved);
    return preserved;
  }

  /// 서버 응답으로 받은 최신 사용자 정보를 반영 (PATCH /api/users/me 결과 등)
  void updateCurrentUser(AppUser user) {
    if (_current == null) return;
    final preserved = (user.email.isEmpty && _current!.email.isNotEmpty)
        ? user.copyWith(email: _current!.email)
        : user;
    _set(preserved);
  }

  Future<AuthResult> signInWithGoogle({SignupConsent? consent}) async {
    final idToken = await GoogleAuthService.instance.obtainIdToken();
    return _social('google', {
      'idToken': idToken,
      'nickname': generateRandomNickname(),
      ...?consent?.toJson(),
    });
  }

  Future<AuthResult> signInWithKakao({SignupConsent? consent}) async {
    final accessToken = await KakaoAuthService.instance.obtainAccessToken();
    debugPrint(
      '[KAKAO_LOGIN_DEBUG] AuthService.signInWithKakao calling backend '
      '(hasAccessToken=${accessToken.isNotEmpty})',
    );
    return _social('kakao', {
      'accessToken': accessToken,
      'nickname': generateRandomNickname(),
      ...?consent?.toJson(),
    });
  }

  Future<AuthResult> signInWithNaver({SignupConsent? consent}) async {
    final accessToken = await NaverAuthService.instance.obtainAccessToken();
    return _social('naver', {
      'accessToken': accessToken,
      'nickname': generateRandomNickname(),
      ...?consent?.toJson(),
    });
  }

  Future<AuthResult> signInWithApple({SignupConsent? consent}) async {
    final credential = await AppleAuthService.instance.obtainCredential();
    return _social('apple', {
      ...credential,
      'nickname': generateRandomNickname(),
      ...?consent?.toJson(),
    });
  }

  /// 이메일 로그인/가입 (서버 API 는 준비돼 있음 — 로그인 화면에는 소셜 3종만 노출)
  Future<AuthResult> signInWithEmail(String email, String password) =>
      _authCall('/api/auth/login', {'email': email, 'password': password});

  Future<AuthResult> signUpWithEmail({
    required String email,
    required String password,
    required String nickname,
    bool marketingAgreed = false,
  }) =>
      _authCall('/api/auth/signup', {
        'email': email,
        'password': password,
        'nickname': nickname,
        'serviceTermsAgreed': true,
        'privacyPolicyAgreed': true,
        'marketingAgreed': marketingAgreed,
      });

  Future<AuthResult> _social(String provider, Map<String, dynamic> body) =>
      _authCall('/api/v1/auth/login/$provider', body);

  Future<AuthResult> _authCall(String path, Map<String, dynamic> body) async {
    final api = _requireApi();
    debugPrint('[KAKAO_LOGIN_DEBUG] AuthService._authCall POST $path');
    final res = await api.post<Map<String, dynamic>>(path, data: body, auth: false);
    if (res == null ||
        res['user'] is! Map ||
        res['accessToken'] is! String ||
        res['refreshToken'] is! String) {
      debugPrint(
        '[KAKAO_LOGIN_DEBUG] AuthService._authCall invalid response shape: '
        'keys=${res?.keys.toList()}',
      );
      throw ApiException(0, 'INVALID_RESPONSE', '로그인 응답 형식이 올바르지 않아요.');
    }
    debugPrint(
      '[KAKAO_LOGIN_DEBUG] AuthService._authCall ok (keys=${res.keys.toList()}, isNewUser=${res['isNewUser']})',
    );
    final rawUser = AppUser.fromJson(Map<String, dynamic>.from(res['user'] as Map));
    final user = await _enrichKakaoEmailIfEmpty(rawUser);
    await api.replaceSession(
      access: res['accessToken'] as String,
      refresh: res['refreshToken'] as String,
    );
    _set(user);
    return AuthResult(user: user, isNewUser: res['isNewUser'] as bool? ?? false);
  }

  /// 로그아웃 직전, 아직 로그인 상태일 때 할 일 (푸시 기기 등록 해제)
  Future<void> Function()? beforeSignOut;

  /// 로그아웃 — 서버의 refresh 토큰 폐기 + 기기 토큰/로컬 캐시/위젯/알림 정리 + 소셜 SDK 세션 정리
  Future<void> signOut() async {
    final api = _api;
    final uid = _current?.id;
    final provider = _current?.provider;
    await _quietly(() async => beforeSignOut?.call());
    if (api != null) {
      final refresh = await api.tokens.readRefresh();
      if (refresh != null) {
        try {
          await api.post<void>('/api/v1/auth/logout', data: {'refreshToken': refresh}, auth: false);
        } catch (_) {
          // 오프라인이어도 기기에서는 로그아웃한다
        }
      }
      await api.clearSession();
    }
    _set(null);
    await _quietly(() async => _onSignedOut?.call(uid));
    await _signOutProvider(provider);
  }

  /// 회원 탈퇴 — 푸시 등록 해제 + 서버 삭제 성공 후 토큰/로컬 캐시/위젯/알림 일괄 제거.
  Future<void> deleteAccount() async {
    final api = _requireApi();
    final uid = _current?.id;
    final provider = _current?.provider;
    if (uid == null) throw StateError('로그인이 필요합니다.');
    await _quietly(() async => beforeSignOut?.call());
    await api.delete<void>('/api/v1/users/me');
    await api.clearSession();
    _set(null);
    await _quietly(() async => _onSignedOut?.call(uid));
    await _quietly(() async => _onAccountDeleted?.call(uid));
    await _signOutProvider(provider);
  }

  Future<void> _signOutProvider(String? provider) async {
    // Apple SDK에는 별도 signOut 메서드가 없다. 서비스 토큰을 지우면 로그인 해제된다.
    switch (provider) {
      case 'google':
        await _quietly(GoogleAuthService.instance.signOut);
      case 'kakao':
        await _quietly(KakaoAuthService.instance.signOut);
      case 'naver':
        await _quietly(NaverAuthService.instance.signOut);
    }
  }

  HaruchipApi _requireApi() {
    final api = _api;
    if (api == null) throw StateError('HaruchipApi 가 연결되지 않았습니다 (AuthService.configure).');
    return api;
  }

  static Future<void> _quietly(Future<void> Function() f) async {
    try {
      await f().timeout(const Duration(seconds: 5));
    } catch (_) {}
  }
}
