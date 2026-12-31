import 'dart:convert';
import 'dart:developer' as developer;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/sample_data.dart';
import '../../../services/storage/local_store.dart';
import '../../categories/providers/category_provider.dart';
import '../data/hobby_default_data.dart';
import '../models/hobby_item.dart';

const String _kLegacyHobbyBucket = '__legacy__';

String _hobbyCategoryBucket(String? categoryId) {
  final trimmed = categoryId?.trim();
  return (trimmed == null || trimmed.isEmpty) ? _kLegacyHobbyBucket : trimmed;
}

List<String>? _readHobbyIndexSafe(LocalStore store, String key) {
  final raw = store.readString(key);
  if (raw == null || raw.trim().isEmpty) return null;
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! List) return null;
    return decoded
        .whereType<String>()
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
  } catch (e) {
    developer.log('corrupt index in $key: $e', name: 'Haruchip.HobbyStore');
    return null;
  }
}

/// 복수 취미 목록 상태 관리 Notifier (`category_id` 단위 로컬 JSON 영속 저장·복원)
class HobbyListNotifier extends StateNotifier<List<HobbyItem>> {
  HobbyListNotifier([this._store])
      : _persistedBuckets = _discoverBuckets(_store),
        super(_loadInitialHobbies(_store));

  final LocalStore? _store;
  final Set<String> _persistedBuckets;

  static Set<String> _discoverBuckets(LocalStore? store) {
    if (store == null) return <String>{};
    final index = _readHobbyIndexSafe(store, LocalStoreKeys.hobbyItemsIndex);
    return index != null ? index.toSet() : <String>{};
  }

  static List<HobbyItem> _loadInitialHobbies(LocalStore? store) {
    if (store == null) {
      return showSampleData ? getInitialHobbies() : const <HobbyItem>[];
    }
    final rawIndex = store.readString(LocalStoreKeys.hobbyItemsIndex);
    if (rawIndex == null) {
      return showSampleData ? getInitialHobbies() : const <HobbyItem>[];
    }
    final buckets = _readHobbyIndexSafe(store, LocalStoreKeys.hobbyItemsIndex);
    if (buckets == null) {
      return const <HobbyItem>[];
    }
    final restored = <HobbyItem>[];
    for (final bucket in buckets) {
      final list = readJsonList<HobbyItem>(
        store,
        LocalStoreKeys.hobbyItemsForCategory(bucket),
        HobbyItem.fromJson,
      );
      if (list != null) {
        restored.addAll(list);
      }
    }
    return restored;
  }

  @override
  set state(List<HobbyItem> value) {
    super.state = value;
    _persistByCategory(value);
  }

  void _persistByCategory(List<HobbyItem> items) {
    final store = _store;
    if (store == null) return;
    try {
      final grouped = <String, List<HobbyItem>>{};
      for (final h in items) {
        final bucket = _hobbyCategoryBucket(h.categoryId);
        grouped.putIfAbsent(bucket, () => <HobbyItem>[]).add(h);
      }
      for (final oldBucket in _persistedBuckets) {
        if (!grouped.containsKey(oldBucket)) {
          store.remove(LocalStoreKeys.hobbyItemsForCategory(oldBucket));
        }
      }
      for (final entry in grouped.entries) {
        writeJsonList<HobbyItem>(
          store,
          LocalStoreKeys.hobbyItemsForCategory(entry.key),
          entry.value,
          (h) => h.toJson(),
        );
      }
      _persistedBuckets
        ..clear()
        ..addAll(grouped.keys);
      store.writeString(
        LocalStoreKeys.hobbyItemsIndex,
        jsonEncode(grouped.keys.toList()..sort()),
      );
    } catch (e) {
      developer.log('failed to persist hobbies: $e', name: 'Haruchip.HobbyStore');
    }
  }

  void addHobby(HobbyItem hobby) {
    state = [...state, hobby];
  }

  void updateHobby(HobbyItem updated) {
    state = [
      for (final h in state)
        if (h.id == updated.id) updated else h,
    ];
  }

  void deleteHobby(String id) {
    state = state.where((h) => h.id != id).toList();
  }
}

/// 복수 취미 목록 프로바이더 (`localStoreProvider` 연결)
final hobbyListProvider =
    StateNotifierProvider<HobbyListNotifier, List<HobbyItem>>((ref) {
  final store = ref.watch(localStoreProvider);
  return HobbyListNotifier(store);
});

/// 현재 화면에서 선택된 활성 취미 ID 프로바이더
final selectedHobbyIdProvider = StateProvider<String?>((ref) {
  final hobbies = ref.watch(hobbyListProvider);
  return hobbies.isNotEmpty ? hobbies.first.id : null;
});

/// 현재 선택된 취미 객체 프로바이더
final selectedHobbyProvider = Provider<HobbyItem?>((ref) {
  final hobbies = ref.watch(hobbyListProvider);
  if (hobbies.isEmpty) return null;
  final selectedId = ref.watch(selectedHobbyIdProvider);
  if (selectedId == null) return hobbies.first;
  return hobbies.firstWhere(
    (h) => h.id == selectedId,
    orElse: () => hobbies.first,
  );
});

/// 취미 세부 일정(스케줄러) 상태 관리 Notifier (`hobbyId` 단위 로컬 JSON 영속 저장·복원)
class HobbyScheduleNotifier extends StateNotifier<List<HobbyScheduleItem>> {
  HobbyScheduleNotifier([this._store])
      : _persistedHobbyIds = _discoverHobbyIds(_store),
        super(_loadInitialSchedules(_store));

  final LocalStore? _store;
  final Set<String> _persistedHobbyIds;

  static Set<String> _discoverHobbyIds(LocalStore? store) {
    if (store == null) return <String>{};
    final index =
        _readHobbyIndexSafe(store, LocalStoreKeys.hobbySchedulesIndex);
    return index != null ? index.toSet() : <String>{};
  }

  static List<HobbyScheduleItem> _loadInitialSchedules(LocalStore? store) {
    if (store == null) {
      return showSampleData
          ? getInitialHobbySchedules()
          : const <HobbyScheduleItem>[];
    }
    final rawIndex = store.readString(LocalStoreKeys.hobbySchedulesIndex);
    if (rawIndex == null) {
      return showSampleData
          ? getInitialHobbySchedules()
          : const <HobbyScheduleItem>[];
    }
    final hobbyIds =
        _readHobbyIndexSafe(store, LocalStoreKeys.hobbySchedulesIndex);
    if (hobbyIds == null) {
      return const <HobbyScheduleItem>[];
    }
    final restored = <HobbyScheduleItem>[];
    for (final hobbyId in hobbyIds) {
      final list = readJsonList<HobbyScheduleItem>(
        store,
        LocalStoreKeys.hobbySchedulesForHobby(hobbyId),
        HobbyScheduleItem.fromJson,
      );
      if (list != null) {
        restored.addAll(list);
      }
    }
    return restored;
  }

  @override
  set state(List<HobbyScheduleItem> value) {
    super.state = value;
    _persistByHobbyId(value);
  }

  void _persistByHobbyId(List<HobbyScheduleItem> schedules) {
    final store = _store;
    if (store == null) return;
    try {
      final grouped = <String, List<HobbyScheduleItem>>{};
      for (final s in schedules) {
        final key = s.hobbyId.trim().isEmpty ? _kLegacyHobbyBucket : s.hobbyId.trim();
        grouped.putIfAbsent(key, () => <HobbyScheduleItem>[]).add(s);
      }
      for (final oldId in _persistedHobbyIds) {
        if (!grouped.containsKey(oldId)) {
          store.remove(LocalStoreKeys.hobbySchedulesForHobby(oldId));
        }
      }
      for (final entry in grouped.entries) {
        writeJsonList<HobbyScheduleItem>(
          store,
          LocalStoreKeys.hobbySchedulesForHobby(entry.key),
          entry.value,
          (s) => s.toJson(),
        );
      }
      _persistedHobbyIds
        ..clear()
        ..addAll(grouped.keys);
      store.writeString(
        LocalStoreKeys.hobbySchedulesIndex,
        jsonEncode(grouped.keys.toList()..sort()),
      );
    } catch (e) {
      developer.log(
        'failed to persist hobby schedules: $e',
        name: 'Haruchip.HobbyStore',
      );
    }
  }

  void addSchedule(HobbyScheduleItem schedule) {
    state = [...state, schedule];
  }

  void updateSchedule(HobbyScheduleItem updated) {
    state = [
      for (final s in state)
        if (s.id == updated.id) updated else s,
    ];
  }

  void toggleSchedule(String id) {
    state = [
      for (final s in state)
        if (s.id == id) s.copyWith(isCompleted: !s.isCompleted) else s,
    ];
  }

  void deleteSchedule(String id) {
    state = state.where((s) => s.id != id).toList();
  }
}

/// 취미 세부 일정 전체 목록 프로바이더 (`localStoreProvider` 연결)
final hobbyScheduleListProvider =
    StateNotifierProvider<HobbyScheduleNotifier, List<HobbyScheduleItem>>(
        (ref) {
  final store = ref.watch(localStoreProvider);
  return HobbyScheduleNotifier(store);
});

/// 특정 취미에 속한 일정 목록 프로바이더
/// (미완료 다가오는 일정 우선 정렬 후 완료/지난 일정 순으로 정돈)
final schedulesForHobbyProvider =
    Provider.family<List<HobbyScheduleItem>, String>((ref, hobbyId) {
  final all = ref.watch(hobbyScheduleListProvider);
  final filtered = all.where((s) => s.hobbyId == hobbyId).toList();
  final now = DateTime.now();

  filtered.sort((a, b) {
    // 1. 완료 여부: 미완료가 상단
    if (a.isCompleted != b.isCompleted) {
      return a.isCompleted ? 1 : -1;
    }
    // 2. 시간 경과 여부: 안 지난 것이 상단
    final aPast = a.isPast(now);
    final bPast = b.isPast(now);
    if (aPast != bPast) {
      return aPast ? 1 : -1;
    }
    // 3. 날짜 오름차순 (가까운 날짜 우선)
    return a.date.compareTo(b.date);
  });

  return filtered;
});

/// 전체 취미 중 가장 임박한 다음 일정 1개 프로바이더 (대시보드 노출용)
final nextHobbyScheduleProvider =
    Provider<({HobbyItem hobby, HobbyScheduleItem schedule})?>((ref) {
  final hobbies = ref.watch(hobbyListProvider);
  final schedules = ref.watch(hobbyScheduleListProvider);
  if (hobbies.isEmpty || schedules.isEmpty) return null;

  final now = DateTime.now();
  // 미완료이면서 아직 지나지 않았거나 오늘인 일정 중 가장 가까운 것
  final upcoming = schedules
      .where((s) => !s.isCompleted && !s.isPast(now))
      .toList();

  if (upcoming.isEmpty) return null;

  upcoming.sort((a, b) => a.date.compareTo(b.date));
  final earliest = upcoming.first;

  final hobby = hobbies.firstWhere(
    (h) => h.id == earliest.hobbyId,
    orElse: () => hobbies.first,
  );

  return (hobby: hobby, schedule: earliest);
});

/// 가장 오래 지속 중인 취미 1개 프로바이더 (시작일이 가장 오래된 것)
final longestRunningHobbyProvider = Provider<HobbyItem?>((ref) {
  final hobbies = ref.watch(hobbyListProvider);
  if (hobbies.isEmpty) return null;

  final sorted = [...hobbies];
  sorted.sort((a, b) => a.startDate.compareTo(b.startDate));
  return sorted.first;
});

/// 고유 `categoryId` 인스턴스별 취미 목록 (`.family(categoryId)`)
final hobbiesForCategoryProvider =
    Provider.family<List<HobbyItem>, String>((ref, categoryId) {
  final all = ref.watch(hobbyListProvider);
  final isPrimaryLegacy = ref.watch(
    isPrimaryLegacyCategoryProvider((
      categoryId: categoryId,
      categoryKey: 'hobby',
    )),
  );
  return all.where((h) {
    if (h.categoryId != null && h.categoryId!.isNotEmpty) {
      return h.categoryId == categoryId;
    }
    return isPrimaryLegacy;
  }).toList();
});

/// 고유 `categoryId` 인스턴스별 취미 일정 목록 (해당 인스턴스 소속 취미의 일정만 포함)
final hobbySchedulesForCategoryProvider =
    Provider.family<List<HobbyScheduleItem>, String>((ref, categoryId) {
  final hobbies = ref.watch(hobbiesForCategoryProvider(categoryId));
  final ownedHobbyIds = hobbies.map((h) => h.id).toSet();
  if (ownedHobbyIds.isEmpty) return const <HobbyScheduleItem>[];
  return ref
      .watch(hobbyScheduleListProvider)
      .where((s) => ownedHobbyIds.contains(s.hobbyId))
      .toList();
});

/// 고유 `categoryId` 인스턴스별 선택된 취미 ID
final selectedHobbyIdByCategoryProvider =
    StateProvider.family<String?, String>((ref, categoryId) {
  final hobbies = ref.watch(hobbiesForCategoryProvider(categoryId));
  return hobbies.isNotEmpty ? hobbies.first.id : null;
});

/// 고유 `categoryId` 인스턴스별 선택된 취미 객체
final selectedHobbyByCategoryProvider =
    Provider.family<HobbyItem?, String>((ref, categoryId) {
  final hobbies = ref.watch(hobbiesForCategoryProvider(categoryId));
  if (hobbies.isEmpty) return null;
  final selectedId = ref.watch(selectedHobbyIdByCategoryProvider(categoryId));
  if (selectedId == null) return hobbies.first;
  return hobbies.firstWhere(
    (h) => h.id == selectedId,
    orElse: () => hobbies.first,
  );
});
