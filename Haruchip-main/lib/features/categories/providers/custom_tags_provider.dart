import 'dart:convert';
import 'dart:developer' as developer;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../services/storage/local_store.dart';

/// 카테고리(`category_id` 또는 `categoryKey`)별 커스텀 사용자 정의 태그 저장 및 영속 관리 Notifier
///
/// 각 버킷(`categoryId`/`categoryKey`)은 독립된 키(`haruchip.categories.customTags.v1.<bucket>`)로
/// `localStoreProvider`에 JSON 저장·복원된다.
class CategoryCustomTagsNotifier extends StateNotifier<Map<String, List<String>>> {
  CategoryCustomTagsNotifier(this._store) : super(_loadFromStore(_store));

  final LocalStore? _store;

  static Map<String, List<String>> _loadFromStore(LocalStore? store) {
    if (store == null) return const {};
    final rawIndex = store.readString(LocalStoreKeys.customTagsIndex);
    if (rawIndex == null || rawIndex.trim().isEmpty) return const {};
    try {
      final decodedIndex = jsonDecode(rawIndex);
      if (decodedIndex is! List) return const {};
      final restored = <String, List<String>>{};
      for (final rawBucket in decodedIndex) {
        final bucket = rawBucket.toString().trim();
        if (bucket.isEmpty) continue;
        final rawTags =
            store.readString(LocalStoreKeys.customTagsForCategory(bucket));
        if (rawTags == null || rawTags.trim().isEmpty) continue;
        try {
          final decodedTags = jsonDecode(rawTags);
          if (decodedTags is List) {
            final tags = decodedTags
                .whereType<String>()
                .map((t) => t.trim())
                .where((t) => t.isNotEmpty)
                .toList();
            if (tags.isNotEmpty) {
              restored[bucket] = tags;
            }
          }
        } catch (e) {
          developer.log(
            'skip corrupt custom tags bucket $bucket: $e',
            name: 'Haruchip.CustomTagsStore',
          );
        }
      }
      return restored;
    } catch (e) {
      developer.log(
        'corrupt custom tags index: $e',
        name: 'Haruchip.CustomTagsStore',
      );
      return const {};
    }
  }

  void _persistBucket(String bucket, List<String> tags) {
    final store = _store;
    if (store == null) return;
    try {
      if (tags.isEmpty) {
        store.remove(LocalStoreKeys.customTagsForCategory(bucket));
      } else {
        store.writeString(
          LocalStoreKeys.customTagsForCategory(bucket),
          jsonEncode(tags),
        );
      }
      final activeBuckets = state.entries
          .where((e) => e.value.isNotEmpty)
          .map((e) => e.key)
          .toList()
        ..sort();
      store.writeString(
        LocalStoreKeys.customTagsIndex,
        jsonEncode(activeBuckets),
      );
    } catch (e) {
      developer.log(
        'failed to persist custom tags for $bucket: $e',
        name: 'Haruchip.CustomTagsStore',
      );
    }
  }

  /// 특정 카테고리(`categoryId` 또는 `categoryKey`)에 새 커스텀 태그 추가
  void addCustomTag(String categoryKey, String tag) {
    final cleanTag = tag.trim();
    if (cleanTag.isEmpty) return;

    final currentList = state[categoryKey] ?? const <String>[];
    if (currentList.contains(cleanTag)) return;

    final nextList = [...currentList, cleanTag];
    state = {
      ...state,
      categoryKey: nextList,
    };
    _persistBucket(categoryKey, nextList);
  }

  /// 특정 카테고리(`categoryId` 또는 `categoryKey`)에서 커스텀 태그 삭제
  void removeCustomTag(String categoryKey, String tag) {
    final currentList = state[categoryKey] ?? const <String>[];
    if (!currentList.contains(tag)) return;

    final nextList = currentList.where((t) => t != tag).toList();
    if (nextList.isEmpty) {
      final nextState = Map<String, List<String>>.from(state)
        ..remove(categoryKey);
      state = nextState;
    } else {
      state = {
        ...state,
        categoryKey: nextList,
      };
    }
    _persistBucket(categoryKey, nextList);
  }
}

/// 전역 카테고리별 커스텀 태그 Provider (`localStoreProvider` 독립 버킷 영속화)
final categoryCustomTagsProvider =
    StateNotifierProvider<CategoryCustomTagsNotifier, Map<String, List<String>>>((ref) {
  final store = ref.watch(localStoreProvider);
  return CategoryCustomTagsNotifier(store);
});
