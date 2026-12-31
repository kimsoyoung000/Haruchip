import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haruchip/features/categories/providers/category_provider.dart';
import 'package:haruchip/services/api/haruchip_api.dart';
import 'package:haruchip/services/storage/item_sync_remote.dart';
import 'package:haruchip/services/storage/local_store.dart';
import 'package:haruchip/services/storage/user_data_remote.dart';
import 'package:haruchip/services/storage/user_scoped_local_store.dart';
import 'package:haruchip/services/storage/user_session.dart';

/// 기존 app-data 덩어리 저장 (계정별)
class _FakeLegacy implements UserDataRemote {
  final Map<String, Map<String, String>> data = {};
  bool failLoad = false;

  @override
  Future<void> ensureUserDoc({required String uid, String? name, String? email, String? provider}) async {}
  @override
  Future<Map<String, String>> loadAll(String uid) async {
    if (failLoad) throw Exception('offline');
    return {...?data[uid]};
  }

  @override
  Future<void> save(String uid, String key, String value) async => (data[uid] ??= {})[key] = value;
  @override
  Future<void> remove(String uid, String key) async => data[uid]?.remove(key);
  @override
  Future<void> deleteAll(String uid) async => data.remove(uid);
}

/// 항목별 API — 서버처럼 리소스별 id → 문서 (계정 구분은 테스트마다 별도 인스턴스로)
class _FakeTransport implements ItemSyncTransport {
  final Map<String, Map<String, Map<String, dynamic>>> server = {};
  final List<String> calls = [];
  bool notFound = false;

  @override
  Future<List<Map<String, dynamic>>> list(String resource) async {
    if (notFound) throw ApiException(404, 'C004', 'not found');
    calls.add('GET $resource');
    return (server[resource] ?? {}).values.map((d) => Map<String, dynamic>.from(d)).toList();
  }

  @override
  Future<void> putAll(String resource, List<Map<String, dynamic>> docs) async {
    if (notFound) throw ApiException(404, 'C004', 'not found');
    expect(docs.length, lessThanOrEqualTo(ItemSyncUserDataRemote.maxItemsPerRequest));
    calls.add('PUT $resource ${docs.map((d) => d['id']).join(',')}');
    // 서버 검증 흉내: 이름 50자 초과면 묶음 전체 400
    if (docs.any((d) => (d['name'] as String? ?? '').length > 50)) {
      throw ApiException(400, 'C001', '입력값이 올바르지 않습니다: name');
    }
    for (final d in docs) {
      (server[resource] ??= {})[d['id'] as String] = d;
    }
  }

  @override
  Future<void> delete(String resource, String id) async {
    calls.add('DELETE $resource $id');
    server[resource]?.remove(id);
  }
}

String _cats(List<String> names) => jsonEncode([
      for (final n in names) {'id': 'id-$n', 'categoryKey': 'goal', 'name': n},
    ]);

void main() {
  late _FakeLegacy legacy;
  late _FakeTransport transport;
  late ItemSyncUserDataRemote remote;

  setUp(() {
    legacy = _FakeLegacy();
    transport = _FakeTransport();
    remote = ItemSyncUserDataRemote(legacy: legacy, transport: transport);
  });

  test('첫 로그인: 기존 덩어리 데이터를 항목별로 옮기고 표시를 남긴다 (덩어리는 지우지 않음)', () async {
    legacy.data['A'] = {
      LocalStoreKeys.categories: _cats(['공부', '운동']),
      LocalStoreKeys.couple: '{"startDate":"2024-05-01"}',
    };

    final loaded = await remote.loadAll('A');

    expect(transport.server['categories']!.keys, containsAll(['id-공부', 'id-운동']));
    expect(jsonDecode(legacy.data['A']![ItemSyncUserDataRemote.migrationMarkerKey]!),
        contains(LocalStoreKeys.categories));
    expect(legacy.data['A']![LocalStoreKeys.categories], isNotNull, reason: '되돌리기용으로 남겨 둔다');
    expect((jsonDecode(loaded[LocalStoreKeys.categories]!) as List), hasLength(2));
    expect(loaded[LocalStoreKeys.couple], '{"startDate":"2024-05-01"}', reason: '다른 설정은 덩어리 그대로');
    expect(loaded.containsKey(ItemSyncUserDataRemote.migrationMarkerKey), isFalse);

    // 두 번째 로그인: 다시 올리지 않고 서버 항목을 읽는다
    transport.calls.clear();
    await remote.loadAll('A');
    expect(transport.calls.where((c) => c.startsWith('PUT')), isEmpty);
  });

  test('저장: 바뀐/새 항목만 PUT, 빠진 항목만 DELETE', () async {
    legacy.data['A'] = {LocalStoreKeys.categories: _cats(['공부', '운동', '독서'])};
    await remote.loadAll('A');
    transport.calls.clear();

    final edited = jsonEncode([
      {'id': 'id-공부', 'categoryKey': 'goal', 'name': '공부'}, // 그대로
      {'id': 'id-운동', 'categoryKey': 'goal', 'name': '헬스'}, // 수정
      {'id': 'id-여행', 'categoryKey': 'travel', 'name': '여행'}, // 새로
      // '독서' 삭제
    ]);
    await remote.save('A', LocalStoreKeys.categories, edited);

    expect(transport.calls, ['PUT categories id-운동,id-여행', 'DELETE categories id-독서']);
    expect(transport.server['categories']!['id-운동']!['name'], '헬스');
    expect(legacy.data['A']![LocalStoreKeys.categories], _cats(['공부', '운동', '독서']),
        reason: '항목별로 옮긴 뒤에는 덩어리를 더 이상 쓰지 않는다');
  });

  test('전부 지운 뒤 다시 로그인해도 옛 덩어리 데이터가 되살아나지 않는다', () async {
    legacy.data['A'] = {LocalStoreKeys.categories: _cats(['공부'])};
    await remote.loadAll('A');
    await remote.save('A', LocalStoreKeys.categories, '[]');

    final again = await ItemSyncUserDataRemote(legacy: legacy, transport: transport).loadAll('A');
    expect(again[LocalStoreKeys.categories], '[]');
  });

  test('저장한 적 없는 새 계정: 키를 비워 앱이 기본값을 쓰게 하고, 첫 저장 때 표시를 남긴다', () async {
    final loaded = await remote.loadAll('NEW');
    expect(loaded.containsKey(LocalStoreKeys.categories), isFalse);
    expect(legacy.data['NEW']?[ItemSyncUserDataRemote.migrationMarkerKey], isNull);

    await remote.save('NEW', LocalStoreKeys.categories, _cats(['첫 카테고리']));
    expect(transport.server['categories']!.keys, ['id-첫 카테고리']);
    expect(jsonDecode(legacy.data['NEW']![ItemSyncUserDataRemote.migrationMarkerKey]!),
        [LocalStoreKeys.categories]);
  });

  test('일정은 schedules, 휴지통은 trash 로 보내고 다른 키는 덩어리로', () async {
    await remote.loadAll('A');
    await remote.save('A', LocalStoreKeys.plans, jsonEncode([{'id': 'p1', 'title': '수능', 'date': '2026-11-19T00:00:00.000'}]));
    await remote.save('A', LocalStoreKeys.trash, jsonEncode([{'id': 't1', 'entityType': 'plan', 'originalTitle': 'x', 'deletedAt': '2026-12-01T00:00:00.000'}]));
    await remote.save('A', LocalStoreKeys.appFontSettings, '{"scale":1.2}');

    expect(transport.server['schedules']!.keys, ['p1']);
    expect(transport.server['trash']!.keys, ['t1']);
    expect(legacy.data['A']![LocalStoreKeys.appFontSettings], '{"scale":1.2}');
  });

  test('많은 항목은 200개씩 나눠 보낸다', () async {
    final many = jsonEncode([for (var i = 0; i < 450; i++) {'id': 'p$i', 'title': 't', 'date': '2026-01-01'}]);
    legacy.data['A'] = {LocalStoreKeys.plans: many};
    await remote.loadAll('A');
    expect(transport.calls.where((c) => c.startsWith('PUT schedules')), hasLength(3));
    expect(transport.server['schedules'], hasLength(450));
  });

  test('불러오기 실패(오프라인) 상태의 저장은 덩어리로 보내고 이전 완료 표시를 남기지 않는다', () async {
    // loadAll 을 못 한 상태 = 비교 기준 없음
    await remote.save('A', LocalStoreKeys.categories, _cats(['오프라인']));
    expect(transport.calls, isEmpty);
    expect(legacy.data['A']![LocalStoreKeys.categories], _cats(['오프라인']));
    expect(legacy.data['A']![ItemSyncUserDataRemote.migrationMarkerKey], isNull);

    // 다음 로그인 때 그 덩어리를 옮긴다
    await remote.loadAll('A');
    expect(transport.server['categories']!.keys, ['id-오프라인']);
  });

  test('묶음 중 서버가 거절하는 항목(400)이 있어도 나머지는 옮겨지고 로그인이 막히지 않는다', () async {
    legacy.data['A'] = {LocalStoreKeys.categories: _cats(['정상1', '가' * 51, '정상2'])};

    final loaded = await remote.loadAll('A');

    expect(transport.server['categories']!.keys, containsAll(['id-정상1', 'id-정상2']));
    expect(transport.server['categories']!.keys, isNot(contains('id-${'가' * 51}')));
    expect(loaded[LocalStoreKeys.categories], isNotNull);
    expect(legacy.data['A']![LocalStoreKeys.categories], contains('가' * 51), reason: '덩어리 원본엔 남아 있다');
  });

  test('서버에 항목별 API 가 없으면(404) 기존 덩어리 저장으로 동작', () async {
    transport.notFound = true;
    legacy.data['A'] = {LocalStoreKeys.categories: _cats(['공부'])};

    final loaded = await remote.loadAll('A');
    expect(loaded[LocalStoreKeys.categories], _cats(['공부']));

    await remote.save('A', LocalStoreKeys.categories, _cats(['공부', '운동']));
    expect(legacy.data['A']![LocalStoreKeys.categories], _cats(['공부', '운동']));
  });

  test('계정별로 비교 기준이 섞이지 않는다', () async {
    legacy.data['A'] = {LocalStoreKeys.categories: _cats(['A것'])};
    await remote.loadAll('A');
    await remote.loadAll('B');
    transport.calls.clear();

    await remote.save('B', LocalStoreKeys.categories, _cats(['B것']));
    expect(transport.calls, ['PUT categories id-B것'], reason: 'B 저장이 A 항목을 지우면 안 된다');
  });

  test('통합: 로그인 → 항목별 서버 데이터로 카테고리 화면이 그려지고, 수정이 항목별로 저장된다', () async {
    transport.server['categories'] = {
      'c1': {'id': 'c1', 'categoryKey': 'goal', 'name': '서버 카테고리'},
    };
    legacy.data['A'] = {
      ItemSyncUserDataRemote.migrationMarkerKey: jsonEncode([LocalStoreKeys.categories]),
    };
    final c = ProviderContainer(overrides: [
      baseLocalStoreProvider.overrideWithValue(InMemoryLocalStore()),
      userDataRemoteProvider.overrideWithValue(remote),
      localStoreProvider.overrideWith((ref) => UserScopedLocalStore(
            base: ref.watch(baseLocalStoreProvider),
            uid: ref.watch(userSessionProvider.select((s) => s.uid)),
            remote: ref.watch(userDataRemoteProvider),
          )),
    ]);
    addTearDown(c.dispose);

    await c.read(userSessionProvider.notifier).onAuthChanged(const AuthIdentity(uid: 'A'));
    expect(c.read(categoryListProvider).single.name, '서버 카테고리');

    transport.calls.clear();
    c.read(categoryListProvider.notifier).removeCategory('c1');
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(transport.calls.any((call) => call.startsWith('PUT categories c1') || call == 'DELETE categories c1'),
        isTrue, reason: '삭제(휴지통 이동 또는 제거)가 항목 단위로 서버에 반영돼야 한다: ${transport.calls}');
  });

  test('휴지통 비우기: 저장 즉시 서버 휴지통 항목이 전부 DELETE 된다', () async {
    String trash(List<String> ids) => jsonEncode([
          for (final id in ids)
            {'id': id, 'entityType': 'plan', 'originalTitle': id, 'deletedAt': '2026-12-01T00:00:00.000'},
        ]);
    legacy.data['A'] = {LocalStoreKeys.trash: trash(['t1', 't2', 't3'])};
    await remote.loadAll('A');
    expect(transport.server['trash'], hasLength(3));
    transport.calls.clear();

    await remote.save('A', LocalStoreKeys.trash, '[]');

    expect(transport.calls, ['DELETE trash t1', 'DELETE trash t2', 'DELETE trash t3']);
    expect(transport.server['trash'], isEmpty);
  });
}
