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

  Future<void> initialize() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await Firebase.initializeApp();
      final auth = AuthService.instance;
      auth.beforeSignOut = _unregister;
      FirebaseMessaging.onMessage.listen((_) => _foreground.add(null));
      FirebaseMessaging.instance.onTokenRefresh.listen((token) {
        _token = token;
        _registeredUid = null;
        _register(auth.currentUser?.id);
      });
      auth.authStateChanges.listen((user) => _register(user?.id));
      await _register(auth.currentUser?.id);
    } catch (e) {
      developer.log('push disabled: $e', name: 'Haruchip.Push');
    }
  }

  Future<void> _register(String? uid) async {
    final api = AuthService.instance.api;
    if (uid == null) {
      _registeredUid = null;
      return;
    }
    if (api == null || uid == _registeredUid) return;
    _registeredUid = uid;
    try {
      await FirebaseMessaging.instance.requestPermission();
      final token = _token ??= await FirebaseMessaging.instance.getToken();
      if (token == null) {
        _registeredUid = null;
        return;
      }
      if (kDebugMode) debugPrint('FCM token: $token');
      await api.put<void>('/api/devices', data: {'token': token});
    } catch (e) {
      _registeredUid = null; // 다음 로그인 상태 변화 때 다시 시도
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
