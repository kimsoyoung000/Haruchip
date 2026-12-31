import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haruchip/features/trash/models/trash_item.dart';
import 'package:haruchip/features/trash/providers/trash_provider.dart';
import 'package:haruchip/services/storage/local_store.dart';

TrashItem _item(String id, int daysAgo) => TrashItem(
      id: id,
      entityType: TrashEntityType.plan,
      originalTitle: id,
      deletedAt: DateTime.now().subtract(Duration(days: daysAgo)),
      originalData: {'id': id},
    );

void main() {
  test('휴지통 비우기 → 저장소에 빈 목록이 즉시 기록된다(서버 동기화는 이 저장을 기준으로 DELETE)', () {
    final store = InMemoryLocalStore();
    writeJsonList(store, LocalStoreKeys.trash, [_item('a', 1), _item('b', 2)], (t) => t.toJson());
    final c = ProviderContainer(overrides: [localStoreProvider.overrideWithValue(store)]);
    addTearDown(c.dispose);

    expect(c.read(trashBinProvider), hasLength(2));
    c.read(trashBinProvider.notifier).emptyTrash();

    expect(c.read(trashBinProvider), isEmpty);
    expect(jsonDecode(store.readString(LocalStoreKeys.trash)!), isEmpty);
  });

  test('15일 지난 항목은 앱 시작 때 정리되고 그 결과가 바로 저장된다', () {
    final store = InMemoryLocalStore();
    writeJsonList(store, LocalStoreKeys.trash, [_item('old', 16), _item('new', 3)], (t) => t.toJson());
    final c = ProviderContainer(overrides: [localStoreProvider.overrideWithValue(store)]);
    addTearDown(c.dispose);

    expect(c.read(trashBinProvider).map((e) => e.id), ['new']);
    final saved = jsonDecode(store.readString(LocalStoreKeys.trash)!) as List;
    expect(saved.map((e) => e['id']), ['new']);
  });
}
