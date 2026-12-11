import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../models/user/app_user.dart';
import '../api/haruchip_api.dart';
import '../storage/local_store.dart';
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
  AppUser? _current;
  Future<void>? _pendingRestore;
  final StreamController<AppUser?> _changes = StreamController<AppUser?>.broadcast();

  // TODO(TEMP_DEV_LOGIN): 출시 전 삭제 — 시작
  static const String tempDevUserStoreKey = 'haruchip.temp_dev_user.v1';
  static const String tempDevProvider = 'dev_local';
  LocalStore? _devLocalStore;

  void attachDevLocalStore(LocalStore store) {
    if (!kDebugMode) return;
    _devLocalStore = store;
  }

  /// kDebugMode에서 저장된 임시 로컬 테스트 유저가 있으면 복원한다 (서버 호출 없음).
  bool _restoreTempDevSession() {
    if (!kDebugMode) return false;
    final raw = _devLocalStore?.readString(tempDevUserStoreKey);
    if (raw == null || raw.isEmpty) return false;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        final user = AppUser.fromJson(decoded);
        if (user.id.isNotEmpty && user.provider == tempDevProvider) {
          _set(user);
          return true;
        }
      }
    } catch (_) {}
    return false;
  }

  /// kDebugMode 전용: 서버 API 호출 없이 더미 유저 세션을 로컬에 저장하고 즉시 로그인 상태로 전환한다.
  Future<AuthResult> signInForDevTesting({LocalStore? localStore}) async {
    if (!kDebugMode) {
      throw StateError('임시 테스트 로그인은 디버그 모드에서만 사용할 수 있습니다.');
    }
    final store = localStore ?? _devLocalStore;
    if (store != null) _devLocalStore = store;

    final user = AppUser(
      id: 'dev_test_user',
      email: 'test@haruchip.local',
      provider: tempDevProvider,
      nickname: '소영테스트',
      tag: 'TEST',
      avatarIcon: 'simple_chick',
      createdAt: DateTime(2026, 12, 1),
    );
    await store?.writeString(tempDevUserStoreKey, jsonEncode(user.toJson()));
    _set(user);
    return AuthResult(user: user, isNewUser: false);
  }
  // TODO(TEMP_DEV_LOGIN): 출시 전 삭제 — 끝

  /// main() 에서 API 클라이언트를 연결한다. 테스트에선 연결하지 않아 항상 비로그인.
  void configure(HaruchipApi api, {Future<void> Function(String uid)? onAccountDeleted, void Function()? onSessionExpired}) {
    _api = api;
    _onAccountDeleted = onAccountDeleted;
    api.onSessionExpired = () {
      final wasLoggedIn = isLoggedIn;
      _set(null);
      if (wasLoggedIn) onSessionExpired?.call();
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

  /// 진행 중인 초기 세션 복원이 있으면 최대 [timeout]까지만 기다린다.
  Future<void> waitForRestore({Duration timeout = const Duration(seconds: 2)}) async {
    final pending = _pendingRestore;
    if (pending == null) return;
    try {
      await pending.timeout(timeout, onTimeout: () {});
    } catch (_) {}
  }

  /// 앱 시작 시: 저장된 토큰이 있으면 내 정보를 불러와 로그인 상태 복원.
  /// 토큰이 무효(401/403)면 지우고 비로그인. 서버 미응답·타임아웃·예외 시에도 절대 크래시하지 않고 비로그인으로 시작.
  Future<void> restoreSession({Duration timeout = const Duration(seconds: 2)}) {
    final running = _pendingRestore;
    if (running != null) return running;
    final future = _restoreSessionInternal(timeout);
    _pendingRestore = future;
    return future.whenComplete(() {
      if (identical(_pendingRestore, future)) _pendingRestore = null;
    });
  }

  Future<void> _restoreSessionInternal(Duration timeout) async {
    final api = _api;
    if (api == null) return;
    String? access;
    try {
      access = await api.tokens.readAccess().timeout(timeout, onTimeout: () => null);
    } catch (e) {
      developer.log('restoreSession token read failed: $e', name: 'Haruchip.Auth');
      _set(null);
      return;
    }
    if (access == null || access.isEmpty) {
      // TODO(TEMP_DEV_LOGIN): 출시 전 삭제 — 시작
      if (_restoreTempDevSession()) return;
      // TODO(TEMP_DEV_LOGIN): 출시 전 삭제 — 끝
      _set(null);
      return;
    }
    final cancelToken = CancelToken();
    try {
      final me = await api
          .get<Map<String, dynamic>>(
            '/api/users/me',
            timeout: timeout,
            cancelToken: cancelToken,
          )
          .timeout(timeout, onTimeout: () {
        if (!cancelToken.isCancelled) cancelToken.cancel('restoreSession timeout');
        return null;
      });
      if (me == null) {
        _set(null);
        return;
      }
      _set(AppUser.fromJson(me));
    } on ApiException catch (e) {
      if (e.status == 401 || e.status == 403) await api.tokens.clear();
      _set(null);
    } catch (e) {
      developer.log('restoreSession failed: $e', name: 'Haruchip.Auth');
      _set(null);
    }
  }

  /// 서버에서 내 정보를 다시 읽어 갱신 (프로필 수정 후 등)
  Future<AppUser?> reloadMe() async {
    final api = _api;
    if (api == null || _current == null) return _current;
    final me = await api.get<Map<String, dynamic>>('/api/users/me');
    final user = AppUser.fromJson(me!);
    _set(user);
    return user;
  }

  /// 서버 응답으로 받은 최신 사용자 정보를 반영 (PATCH /api/users/me 결과 등)
  void updateCurrentUser(AppUser user) {
    if (_current != null) _set(user);
  }

  Future<AuthResult> signInWithGoogle({SignupConsent? consent}) async {
    final idToken = await GoogleAuthService.instance.obtainIdToken();
    return _social('google', {'idToken': idToken, ...?consent?.toJson()});
  }

  Future<AuthResult> signInWithKakao({SignupConsent? consent}) async {
    final accessToken = await KakaoAuthService.instance.obtainAccessToken();
    return _social('kakao', {'accessToken': accessToken, ...?consent?.toJson()});
  }

  Future<AuthResult> signInWithNaver({SignupConsent? consent}) async {
    final accessToken = await NaverAuthService.instance.obtainAccessToken();
    return _social('naver', {'accessToken': accessToken, ...?consent?.toJson()});
  }

  Future<AuthResult> signInWithApple({SignupConsent? consent}) async {
    final credential = await AppleAuthService.instance.obtainCredential();
    return _social('apple', {...credential, ...?consent?.toJson()});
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
    final res = await api.post<Map<String, dynamic>>(path, data: body, auth: false);
    final user = AppUser.fromJson(Map<String, dynamic>.from(res!['user'] as Map));
    await api.replaceSession(access: res['accessToken'] as String, refresh: res['refreshToken'] as String);
    _set(user);
    return AuthResult(user: user, isNewUser: res['isNewUser'] as bool? ?? false);
  }

  /// 로그아웃 — 서버의 refresh 토큰 폐기 + 기기 토큰 삭제 + 소셜 SDK 세션 정리
  Future<void> signOut() async {
    final api = _api;
    final provider = _current?.provider;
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
    // TODO(TEMP_DEV_LOGIN): 출시 전 삭제 — 시작
    if (kDebugMode) {
      await _devLocalStore?.remove(tempDevUserStoreKey);
    }
    // TODO(TEMP_DEV_LOGIN): 출시 전 삭제 — 끝
    _set(null);
    await _signOutProvider(provider);
  }

  /// 회원 탈퇴 — 서버 삭제 성공 후에만 토큰/해당 계정 로컬 캐시를 제거한다.
  Future<void> deleteAccount() async {
    final api = _requireApi();
    final uid = _current?.id;
    final provider = _current?.provider;
    if (uid == null) throw StateError('로그인이 필요합니다.');
    await api.delete<void>('/api/v1/users/me');
    await api.clearSession();
    _set(null);
    await _onAccountDeleted?.call(uid);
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
