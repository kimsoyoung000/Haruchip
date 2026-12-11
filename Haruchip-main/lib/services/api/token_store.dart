import 'dart:developer' as developer;

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// 하루칩 서버가 발급한 Access/Refresh 토큰 보관소.
/// 실제 앱은 OS 보안 저장소(iOS Keychain / Android Keystore) — CLAUDE.md §9-7.
/// SharedPreferences 같은 평문 저장소에는 절대 넣지 않는다.
abstract class TokenStore {
  Future<String?> readAccess();
  Future<String?> readRefresh();
  Future<void> save({required String access, required String refresh});
  Future<void> clear();
}

class SecureTokenStore implements TokenStore {
  SecureTokenStore([FlutterSecureStorage? storage])
      : _storage = storage ?? const FlutterSecureStorage();

  static const _kAccess = 'haruchip.auth.access';
  static const _kRefresh = 'haruchip.auth.refresh';
  static const _ioTimeout = Duration(seconds: 2);

  final FlutterSecureStorage _storage;

  @override
  Future<String?> readAccess() => _safeRead(_kAccess);

  @override
  Future<String?> readRefresh() => _safeRead(_kRefresh);

  Future<String?> _safeRead(String key) async {
    try {
      return await _storage.read(key: key).timeout(_ioTimeout);
    } catch (e) {
      // Android Keystore 복호화 오류(재설치/백업 복원)나 지연으로 부팅이 멈추지 않게 한다.
      developer.log('secure storage read failed ($key): $e', name: 'Haruchip.TokenStore');
      return null;
    }
  }

  @override
  Future<void> save({required String access, required String refresh}) async {
    await _storage.write(key: _kAccess, value: access).timeout(_ioTimeout);
    await _storage.write(key: _kRefresh, value: refresh).timeout(_ioTimeout);
  }

  @override
  Future<void> clear() async {
    try {
      await _storage.delete(key: _kAccess).timeout(_ioTimeout);
      await _storage.delete(key: _kRefresh).timeout(_ioTimeout);
    } catch (e) {
      developer.log('secure storage clear failed: $e', name: 'Haruchip.TokenStore');
    }
  }
}

/// 테스트용 — 메모리에만 보관
class InMemoryTokenStore implements TokenStore {
  String? _access;
  String? _refresh;

  @override
  Future<String?> readAccess() async => _access;

  @override
  Future<String?> readRefresh() async => _refresh;

  @override
  Future<void> save({required String access, required String refresh}) async {
    _access = access;
    _refresh = refresh;
  }

  @override
  Future<void> clear() async {
    _access = null;
    _refresh = null;
  }
}
