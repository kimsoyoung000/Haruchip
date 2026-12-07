import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;

import '../api/haruchip_api.dart';
import 'local_store.dart';
import 'user_data_remote.dart';

/// 항목별 API 전송 계층 (테스트에서 가짜로 바꿀 수 있게 분리).
abstract class ItemSyncTransport {
  /// `GET /api/users/me/{resource}` — 앱 모델 toJson 문서 목록
  Future<List<Map<String, dynamic>>> list(String resource);

  /// `PUT /api/users/me/{resource}` — 여러 개 저장(없으면 생성), 최대 [ItemSyncUserDataRemote.maxItemsPerRequest]개
  Future<void> putAll(String resource, List<Map<String, dynamic>> docs);

  /// `DELETE /api/users/me/{resource}/{id}` — 없어도 성공
  Future<void> delete(String resource, String id);
}

class ApiItemSyncTransport implements ItemSyncTransport {
  ApiItemSyncTransport(this._api);
  final HaruchipApi _api;

  @override
  Future<List<Map<String, dynamic>>> list(String resource) async {
    final data = await _api.get<List<dynamic>>('/api/users/me/$resource');
    return [
      for (final e in data ?? const [])
        if (e is Map) Map<String, dynamic>.from(e),
    ];
  }

  @override
  Future<void> putAll(String resource, List<Map<String, dynamic>> docs) =>
      _api.put<void>('/api/users/me/$resource', data: docs);

  @override
  Future<void> delete(String resource, String id) =>
      _api.delete<void>('/api/users/me/$resource/${Uri.encodeComponent(id)}');
}

/// 카테고리·일정·휴지통을 **항목 단위**로 서버에 동기화하는 [UserDataRemote] (soyung.md §24·§25).
///
/// 앱의 Provider 들은 지금처럼 목록 전체를 JSON 문자열로 저장한다. 이 클래스가 그 문자열을
/// 직전에 서버와 맞춘 상태와 비교해 **바뀐/새 항목만 PUT, 빠진 항목만 DELETE** 한다.
/// 그 밖의 키(커플·캘린더 표시·글꼴 설정)는 기존 덩어리 저장([legacy])을 그대로 쓴다.
///
/// 이전(마이그레이션): 서버에 "옮김" 표시([migrationMarkerKey])가 없는 키에 기존 덩어리 데이터가
/// 있으면 첫 로그인 때 항목별로 올리고 표시를 남긴다. 덩어리 데이터는 되돌리기용으로 지우지 않는다.
/// 표시가 있으면 서버 항목 목록이 기준이다 — 전부 지운 사용자에게 옛 덩어리 데이터가 되살아나지 않는다.
///
/// 서버가 아직 항목별 API 가 없는 버전(404)이면 그 로그인 동안 기존 덩어리 저장으로 동작한다.
class ItemSyncUserDataRemote implements UserDataRemote {
  ItemSyncUserDataRemote({required this.legacy, required this.transport});

  final UserDataRemote legacy;
  final ItemSyncTransport transport;

  /// 항목별로 동기화하는 키 → 서버 리소스 경로
  static const resources = {
    LocalStoreKeys.categories: 'categories',
    LocalStoreKeys.plans: 'schedules',
    LocalStoreKeys.trash: 'trash',
  };

  /// "이 키는 항목별 API 로 옮겼다" 표시 (app-data 에 JSON 배열로 저장)
  static const migrationMarkerKey = 'haruchip.itemsync.v1';

  /// 서버 일괄 저장 한도(500)와 JSON 본문 1MB 한도 안쪽으로 나눠 보낸다.
  static const maxItemsPerRequest = 200;
  static const maxBytesPerRequest = 700 * 1024;

  final Map<String, _UserSyncState> _states = {};

  _UserSyncState _state(String uid) => _states.putIfAbsent(uid, _UserSyncState.new);

  @override
  Future<void> ensureUserDoc({required String uid, String? name, String? email, String? provider}) =>
      legacy.ensureUserDoc(uid: uid, name: name, email: email, provider: provider);

  @override
  Future<Map<String, String>> loadAll(String uid) async {
    final blobs = await legacy.loadAll(uid);
    final st = _states[uid] = _UserSyncState();
    st.migrated.addAll(_decodeMarker(blobs.remove(migrationMarkerKey)));

    final result = <String, String>{
      for (final e in blobs.entries)
        if (!resources.containsKey(e.key)) e.key: e.value,
    };
    var markerChanged = false;

    for (final entry in resources.entries) {
      final key = entry.key;
      final resource = entry.value;

      if (!st.migrated.contains(key)) {
        final blob = blobs[key];
        if (blob == null) {
          // 저장한 적 없는 키 — 결과에서 빼서 앱이 처음 실행처럼 기본값을 쓰게 한다 (기존 동작과 동일)
          st.snapshot[key] = {};
          continue;
        }
        try {
          await _upload(resource, _decodeDocs(blob));
        } on ApiException catch (e) {
          if (e.status == 404) return _fallBackToLegacy(uid, blobs);
          rethrow;
        }
        st.migrated.add(key);
        markerChanged = true;
      }

      final List<Map<String, dynamic>> items;
      try {
        items = await transport.list(resource);
      } on ApiException catch (e) {
        if (e.status == 404) return _fallBackToLegacy(uid, blobs);
        rethrow;
      }
      st.snapshot[key] = _index(items);
      result[key] = jsonEncode(items);
    }

    if (markerChanged) await _saveMarker(uid, st);
    st.loaded = true;
    return result;
  }

  @override
  Future<void> save(String uid, String key, String value) {
    final resource = resources[key];
    final st = _state(uid);
    // 이번 로그인에서 서버 상태를 아직 못 읽었으면(오프라인으로 불러오기 실패 등) 비교 기준이 없다 →
    // 기존 덩어리 저장으로 보내고, 다음 로그인 때 이전 과정이 그 덩어리를 항목별로 옮긴다.
    if (resource == null || st.legacyMode || !st.loaded) return legacy.save(uid, key, value);
    // 같은 키의 저장이 겹치면 직전 저장이 끝난 뒤 비교한다 (중복/누락 방지)
    final run = (st.queues[key] ?? Future<void>.value())
        .catchError((Object _) {})
        .then((_) => _saveItems(uid, st, key, resource, value));
    st.queues[key] = run;
    return run;
  }

  Future<void> _saveItems(String uid, _UserSyncState st, String key, String resource, String value) async {
    final docs = _decodeDocs(value);
    final previous = st.snapshot[key] ?? const <String, String>{};
    final next = _index(docs);

    final changed = [
      for (final doc in docs)
        if (_idOf(doc) case final id? when previous[id] != next[id]) doc,
    ];
    final removed = previous.keys.where((id) => !next.containsKey(id)).toList();

    await _upload(resource, changed);
    for (final id in removed) {
      await transport.delete(resource, id);
    }
    // 서버 반영이 끝난 뒤에만 기준 상태를 바꾼다 — 실패하면 다음 저장 때 다시 비교해 재전송
    st.snapshot[key] = next;

    if (!st.migrated.contains(key)) {
      st.migrated.add(key);
      await _saveMarker(uid, st);
    }
  }

  @override
  Future<void> remove(String uid, String key) async {
    final resource = resources[key];
    final st = _state(uid);
    if (resource == null || st.legacyMode || !st.loaded) return legacy.remove(uid, key);
    final previous = st.snapshot[key] ?? const <String, String>{};
    for (final id in previous.keys) {
      await transport.delete(resource, id);
    }
    st.snapshot[key] = {};
  }

  @override
  Future<void> deleteAll(String uid) async {
    _states.remove(uid);
    await legacy.deleteAll(uid);
  }

  Future<Map<String, String>> _fallBackToLegacy(String uid, Map<String, String> blobs) async {
    developer.log('item API unavailable (404) — using app-data blobs', name: 'Haruchip.ItemSync');
    _states[uid] = _UserSyncState()
      ..legacyMode = true
      ..loaded = true;
    return blobs;
  }

  Future<void> _upload(String resource, List<Map<String, dynamic>> docs) async {
    var batch = <Map<String, dynamic>>[];
    var bytes = 0;
    for (final doc in docs) {
      final size = utf8.encode(jsonEncode(doc)).length;
      if (size > maxBytesPerRequest) {
        // 서버 본문 한도를 넘는 항목 — 보내도 거절되므로 건너뛴다 (로컬에는 남아 있음)
        developer.log('skip oversized item ${_idOf(doc)} ($size bytes)', name: 'Haruchip.ItemSync');
        continue;
      }
      if (batch.isNotEmpty && (batch.length >= maxItemsPerRequest || bytes + size > maxBytesPerRequest)) {
        await _putBatch(resource, batch);
        batch = [];
        bytes = 0;
      }
      batch.add(doc);
      bytes += size;
    }
    if (batch.isNotEmpty) await _putBatch(resource, batch);
  }

  /// 묶음 중 한 항목이 서버 검증(400)이나 ID 충돌(409)에 걸리면 묶음 전체가 거절된다 →
  /// 하나씩 다시 보내고 거절된 항목만 건너뛴다. 항목 하나 때문에 로그인 데이터 이전 전체가 막히지 않게.
  Future<void> _putBatch(String resource, List<Map<String, dynamic>> batch) async {
    try {
      await transport.putAll(resource, batch);
    } on ApiException catch (e) {
      if (e.status != 400 && e.status != 409) rethrow;
      if (batch.length == 1) {
        developer.log('server rejected item ${_idOf(batch.single)}: ${e.code}', name: 'Haruchip.ItemSync');
        return;
      }
      for (final doc in batch) {
        await _putBatch(resource, [doc]);
      }
    }
  }

  Future<void> _saveMarker(String uid, _UserSyncState st) =>
      legacy.save(uid, migrationMarkerKey, jsonEncode(st.migrated.toList()..sort()));

  static Set<String> _decodeMarker(String? raw) {
    if (raw == null) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) return decoded.whereType<String>().toSet();
    } catch (_) {
      // 손상된 표시는 무시 — 덩어리 데이터를 다시 올려도 같은 ID 로 덮어쓰므로 안전
    }
    return {};
  }

  static List<Map<String, dynamic>> _decodeDocs(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return [
        for (final e in decoded)
          if (e is Map && _idOf(e) != null) Map<String, dynamic>.from(e),
      ];
    } catch (e) {
      developer.log('corrupt list, nothing to sync: $e', name: 'Haruchip.ItemSync');
      return const [];
    }
  }

  static String? _idOf(Map<dynamic, dynamic> doc) {
    final id = doc['id'];
    return id is String && id.isNotEmpty ? id : null;
  }

  static Map<String, String> _index(List<Map<String, dynamic>> docs) => {
        for (final doc in docs)
          if (_idOf(doc) case final id?) id: jsonEncode(doc),
      };
}

class _UserSyncState {
  /// 키 → (항목 ID → 마지막으로 서버와 맞춘 JSON)
  final Map<String, Map<String, String>> snapshot = {};
  final Set<String> migrated = {};
  final Map<String, Future<void>> queues = {};
  bool legacyMode = false;

  /// 이번 로그인에서 [ItemSyncUserDataRemote.loadAll] 이 성공했는지 (비교 기준 상태가 있는지)
  bool loaded = false;
}
