import 'dart:convert';
import 'dart:developer' as developer;

import '../api/haruchip_api.dart';

/// 로그인한 사용자의 앱 데이터(카테고리/일정/휴지통 등)를 계정에 붙여 보관하는 원격 저장소.
///
/// 하루칩 백엔드 (`user_app_data` 테이블, 2026-12-01 Firestore 에서 이전):
/// ```
/// GET    /api/users/me/app-data         → { key: json문자열, ... }
/// PUT    /api/users/me/app-data/{key}   {"json": "..."}
/// DELETE /api/users/me/app-data/{key}
/// ```
/// URL 에 uid 를 받지 않는다 — 서버가 토큰의 사용자 기준으로만 읽고 쓴다(타인 데이터 접근 불가).
abstract class UserDataRemote {
  /// 로그인 직후 호출. (서버는 가입/로그인 시점에 이미 사용자 행을 만들고 마지막 로그인 시각을 기록한다)
  Future<void> ensureUserDoc({
    required String uid,
    String? name,
    String? email,
    String? provider,
  });

  /// 이 사용자의 저장된 데이터 전체 (`key → json 문자열`). 없으면 빈 맵.
  Future<Map<String, String>> loadAll(String uid);

  Future<void> save(String uid, String key, String value);

  Future<void> remove(String uid, String key);

  /// 회원 탈퇴 — 이 사용자의 저장 데이터와 사용자 문서를 모두 지운다.
  Future<void> deleteAll(String uid);
}

/// 서버 한도(900KiB)와 같은 크기. 넘으면 저장을 건너뛴다
/// (로컬에는 남아 있으므로 데이터가 사라지지는 않는다).
const int kMaxRemoteValueBytes = 900 * 1024;

class ApiUserDataRemote implements UserDataRemote {
  ApiUserDataRemote(this._api);

  final HaruchipApi _api;

  @override
  Future<void> ensureUserDoc({
    required String uid,
    String? name,
    String? email,
    String? provider,
  }) async {
    // 서버가 가입·로그인 시 처리하므로 할 일 없음 (Firestore 시절 users/{uid} 문서 생성 단계)
  }

  @override
  Future<Map<String, String>> loadAll(String uid) async {
    final data = await _api.get<Map<String, dynamic>>('/api/users/me/app-data');
    final result = <String, String>{};
    data?.forEach((key, value) {
      if (value is String) result[key] = value;
    });
    return result;
  }

  @override
  Future<void> save(String uid, String key, String value) async {
    final byteLength = utf8.encode(value).length;
    if (byteLength > kMaxRemoteValueBytes) {
      developer.log(
        'skip remote save of $key: too large ($byteLength UTF-8 bytes)',
        name: 'Haruchip.UserData',
      );
      return;
    }
    await _api.put<void>('/api/users/me/app-data/${Uri.encodeComponent(key)}', data: {'json': value});
  }

  @override
  Future<void> remove(String uid, String key) =>
      _api.delete<void>('/api/users/me/app-data/${Uri.encodeComponent(key)}');

  @override
  Future<void> deleteAll(String uid) async {
    // 회원 탈퇴(DELETE /api/users/me) 시 서버가 처리한다.
  }
}
