import 'dart:async';
import 'dart:developer' as developer;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../auth/auth_service.dart';

/// 앱이 꺼져 있어도 오는 푸시 알림(FCM). 로그인하면 이 기기를 서버에 등록하고, 로그아웃하면 지운다.
///
/// 지금은 Android 만 켠다 — iOS 는 Apple Developer 유료 계정의 APNs 키가 있어야 한다.
/// `google-services.json` 이 없는 빌드에서는 조용히 꺼진다.
class PushService {
  PushService._();

  static final PushService instance = PushService._();

  final StreamController<void> _foreground = StreamController<void>.broadcast();

  /// 앱을 보고 있을 때 도착한 알림 (시스템 알림이 뜨지 않으므로 화면에서 처리한다)
  Stream<void> get foregroundMessages => _foreground.stream;

  String? _token;
  String? _registeredUid;
  bool _initialized = false;

  Future<void> initialize() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    if (_initialized) return;
    try {
      await Firebase.initializeApp();
      _initialized = true;
      final auth = AuthService.instance;
      auth.beforeSignOut = _unregister;
      FirebaseMessaging.onMessage.listen((_) => _foreground.add(null));
      FirebaseMessaging.instance.onTokenRefresh.listen((token) {
        _token = token;
        _registeredUid = null;
        _registerIfAuthorized(auth.currentUser?.id);
      });
      auth.authStateChanges.listen((user) => _registerIfAuthorized(user?.id));
      await _registerIfAuthorized(auth.currentUser?.id);
    } catch (e) {
      developer.log('push disabled: $e', name: 'Haruchip.Push');
    }
  }

  /// 온보딩 권한 안내 단계나 설정 화면에서 사용자가 알림을 켤 때만 OS 권한 팝업을 띄우고
  /// 허용된 경우에만 FCM 토큰을 서버에 등록한다.
  Future<bool> requestPermissionAndRegister() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return false;
    try {
      if (!_initialized) {
        await initialize();
      }
      if (!_initialized) return false;
      final settings = await FirebaseMessaging.instance.requestPermission();
      final authorized = _isAuthorizedStatus(settings.authorizationStatus);
      if (authorized) {
        await _registerIfAuthorized(
          AuthService.instance.currentUser?.id,
          force: true,
        );
      }
      return authorized;
    } catch (e) {
      developer.log('push permission request failed: $e', name: 'Haruchip.Push');
      return false;
    }
  }

  /// 온보딩 권한 화면(`permission_handler`) 등 외부 흐름에서 알림 권한을 이미 허용받은 직후
  /// 중복 팝업 없이 토큰만 서버에 등록한다.
  Future<void> syncRegistrationIfAuthorized() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      if (!_initialized) {
        await initialize();
      }
      if (!_initialized) return;
      await _registerIfAuthorized(
        AuthService.instance.currentUser?.id,
        force: true,
      );
    } catch (e) {
      developer.log('push sync failed: $e', name: 'Haruchip.Push');
    }
  }

  bool _isAuthorizedStatus(AuthorizationStatus status) =>
      status == AuthorizationStatus.authorized ||
      status == AuthorizationStatus.provisional;

  /// 로그인 직후 자동으로 OS 알림 권한 팝업을 띄우지 않는다.
  /// 이미 알림 권한이 허용된 기기에서만 조용히 FCM 토큰을 등록한다.
  Future<void> _registerIfAuthorized(String? uid, {bool force = false}) async {
    final api = AuthService.instance.api;
    if (uid == null) {
      _registeredUid = null;
      return;
    }
    if (!_initialized || api == null) return;
    if (!force && uid == _registeredUid) return;
    _registeredUid = uid;
    try {
      final settings =
          await FirebaseMessaging.instance.getNotificationSettings();
      if (!_isAuthorizedStatus(settings.authorizationStatus)) {
        _registeredUid = null;
        return;
      }
      final token = _token ??= await FirebaseMessaging.instance.getToken();
      if (token == null) {
        _registeredUid = null;
        return;
      }
      if (kDebugMode) debugPrint('FCM token: $token');
      await api.put<void>('/api/devices', data: {'token': token});
    } catch (e) {
      _registeredUid = null; // 다음 로그인 상태 변화 또는 권한 허용 시 다시 시도
      developer.log('push register failed: $e', name: 'Haruchip.Push');
    }
  }

  Future<void> _unregister() async {
    final api = AuthService.instance.api;
    final token = _token;
    _registeredUid = null;
    if (api == null || token == null) return;
    try {
      await api.delete<void>('/api/devices', data: {'token': token});
    } catch (_) {
      // 오프라인 로그아웃: 다른 계정이 로그인하면 서버에서 주인이 바뀐다
    }
  }
}
