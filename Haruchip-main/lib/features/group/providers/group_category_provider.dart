import 'dart:convert';
import 'dart:developer' as developer;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/sample_data.dart';
import '../../../models/group/group_room.dart';
import '../../../services/storage/local_store.dart';
import '../../calendar/providers/schedule_room_provider.dart';
import '../../categories/providers/category_provider.dart';
import '../data/group_default_data.dart';
import '../models/group_category_item.dart';

const String _kDefaultGroupCategoryBucket = 'default';

List<String>? _readStringIndex(LocalStore store, String key) {
  final raw = store.readString(key);
  if (raw == null || raw.trim().isEmpty) return null;
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! List) return null;
    return decoded
        .map((e) => e.toString().trim())
        .where((e) => e.isNotEmpty)
        .toList();
  } catch (e) {
    developer.log('corrupt group index in $key: $e', name: 'Haruchip.GroupStore');
    return null;
  }
}

/// 복수 모임 목록 관리 노티파이어 (`category_id` 단위 독립 버킷 영속화)
class GroupListNotifier extends StateNotifier<List<GroupCategoryItem>> {
  GroupListNotifier([
    List<GroupCategoryItem>? initial,
    this._store,
  ]) : super(
          initial ??
              _loadFromStore(_store) ??
              (showSampleData
                  ? kDefaultGroupCategories
                  : const <GroupCategoryItem>[]),
        );

  final LocalStore? _store;

  static String _bucketOf(GroupCategoryItem item) {
    final cid = item.categoryId?.trim();
    return (cid != null && cid.isNotEmpty) ? cid : _kDefaultGroupCategoryBucket;
  }

  static List<GroupCategoryItem>? _loadFromStore(LocalStore? store) {
    if (store == null) return null;
    final buckets = _readStringIndex(store, LocalStoreKeys.groupItemsIndex);
    if (buckets == null) return null;

    final restored = <GroupCategoryItem>[];
    for (final bucket in buckets) {
      final list = readJsonList(
        store,
        LocalStoreKeys.groupItemsForCategory(bucket),
        GroupCategoryItem.fromJson,
      );
      if (list != null) {
        restored.addAll(list);
      }
    }
    return restored;
  }

  void _persist() {
    final store = _store;
    if (store == null) return;
    try {
      final prevBuckets =
          (_readStringIndex(store, LocalStoreKeys.groupItemsIndex) ?? const [])
              .toSet();
      final byBucket = <String, List<GroupCategoryItem>>{};
      for (final g in state) {
        byBucket.putIfAbsent(_bucketOf(g), () => <GroupCategoryItem>[]).add(g);
      }
      for (final entry in byBucket.entries) {
        writeJsonList(
          store,
          LocalStoreKeys.groupItemsForCategory(entry.key),
          entry.value,
          (g) => g.toJson(),
        );
      }
      for (final removed in prevBuckets.difference(byBucket.keys.toSet())) {
        store.remove(LocalStoreKeys.groupItemsForCategory(removed));
      }
      store.writeString(
        LocalStoreKeys.groupItemsIndex,
        jsonEncode(byBucket.keys.toList()..sort()),
      );
    } catch (e) {
      developer.log('failed to persist groups: $e', name: 'Haruchip.GroupStore');
    }
  }

  void addGroup(GroupCategoryItem item) {
    state = [...state, item];
    _persist();
  }

  void updateGroup(GroupCategoryItem item) {
    state = state.map((g) => g.id == item.id ? item : g).toList();
    _persist();
  }

  void deleteGroup(String id) {
    state = state.where((g) => g.id != id).toList();
    _persist();
  }
}

final groupListProvider =
    StateNotifierProvider<GroupListNotifier, List<GroupCategoryItem>>((ref) {
  final store = ref.watch(localStoreProvider);
  return GroupListNotifier(null, store);
});

/// 현재 선택된 모임 ID 프로바이더
final selectedGroupIdProvider = StateProvider<String?>((ref) {
  final groups = ref.watch(groupListProvider);
  return groups.isNotEmpty ? groups.first.id : null;
});

/// 현재 선택된 모임 객체 프로바이더
final selectedGroupProvider = Provider<GroupCategoryItem?>((ref) {
  final groups = ref.watch(groupListProvider);
  if (groups.isEmpty) return null;
  final selectedId = ref.watch(selectedGroupIdProvider);
  if (selectedId == null) return groups.first;
  for (final g in groups) {
    if (g.id == selectedId) return g;
  }
  return groups.first;
});

/// 모임 세부 D-Day 일정 관리 노티파이어 (`groupId` 단위 독립 버킷 영속화)
class GroupScheduleListNotifier
    extends StateNotifier<List<GroupMeetingScheduleItem>> {
  GroupScheduleListNotifier([
    List<GroupMeetingScheduleItem>? initial,
    this._store,
  ]) : super(
          initial ??
              _loadFromStore(_store) ??
              (showSampleData
                  ? kDefaultGroupMeetingSchedules
                  : const <GroupMeetingScheduleItem>[]),
        );

  final LocalStore? _store;

  static List<GroupMeetingScheduleItem>? _loadFromStore(LocalStore? store) {
    if (store == null) return null;
    final groupIds =
        _readStringIndex(store, LocalStoreKeys.groupSchedulesIndex);
    if (groupIds == null) return null;

    final restored = <GroupMeetingScheduleItem>[];
    for (final gid in groupIds) {
      final list = readJsonList(
        store,
        LocalStoreKeys.groupSchedulesForGroup(gid),
        GroupMeetingScheduleItem.fromJson,
      );
      if (list != null) {
        restored.addAll(list);
      }
    }
    return restored;
  }

  void _persist() {
    final store = _store;
    if (store == null) return;
    try {
      final prevGroups =
          (_readStringIndex(store, LocalStoreKeys.groupSchedulesIndex) ??
                  const [])
              .toSet();
      final byGroup = <String, List<GroupMeetingScheduleItem>>{};
      for (final s in state) {
        byGroup
            .putIfAbsent(s.groupId, () => <GroupMeetingScheduleItem>[])
            .add(s);
      }
      for (final entry in byGroup.entries) {
        writeJsonList(
          store,
          LocalStoreKeys.groupSchedulesForGroup(entry.key),
          entry.value,
          (s) => s.toJson(),
        );
      }
      for (final removed in prevGroups.difference(byGroup.keys.toSet())) {
        store.remove(LocalStoreKeys.groupSchedulesForGroup(removed));
      }
      store.writeString(
        LocalStoreKeys.groupSchedulesIndex,
        jsonEncode(byGroup.keys.toList()..sort()),
      );
    } catch (e) {
      developer.log(
        'failed to persist group schedules: $e',
        name: 'Haruchip.GroupStore',
      );
    }
  }

  void addSchedule(GroupMeetingScheduleItem item) {
    state = [...state, item];
    _persist();
  }

  void updateSchedule(GroupMeetingScheduleItem item) {
    state = state.map((s) => s.id == item.id ? item : s).toList();
    _persist();
  }

  void deleteSchedule(String id) {
    state = state.where((s) => s.id != id).toList();
    _persist();
  }

  /// 참석 여부 원터치 토글 (true: 참석, false: 불참, 동일 값 재터치 시 미정 해제)
  void toggleAttendance(String scheduleId, bool attending) {
    state = state.map((s) {
      if (s.id == scheduleId) {
        final current = s.isAttending;
        if (current == attending) {
          // 동일한 버튼을 다시 누르면 미정 상태로 토글 해제
          return s.copyWith(clearAttendance: true);
        } else {
          return s.copyWith(isAttending: attending);
        }
      }
      return s;
    }).toList();
    _persist();
  }

  /// 정기 모임 주기 경과 시 다음 회차 D-Day 자동 생성/갱신 로직
  void checkAndRenewRecurringMeetings() {
    final now = DateTime.now();
    final updatedList = List<GroupMeetingScheduleItem>.from(state);
    bool changed = false;

    // 그룹별로 정기 모임 필터링
    final groupIds = state.map((s) => s.groupId).toSet();

    for (final grpId in groupIds) {
      final grpSchedules = state.where((s) => s.groupId == grpId).toList();
      final regularSchedules = grpSchedules.where((s) => s.isRegular).toList();

      // 미래의 정기 모임이 아직 하나라도 있으면 새로 만들지 않음
      final hasFutureRegular = regularSchedules.any((s) => !s.isPassed);
      if (hasFutureRegular) continue;

      // 가장 최근 지난 정기 모임 탐색
      final passedRegulars = regularSchedules.where((s) => s.isPassed).toList();
      if (passedRegulars.isEmpty) continue;

      passedRegulars.sort((a, b) => b.dateTime.compareTo(a.dateTime));
      final latestPassed = passedRegulars.first;

      // 다음 회차 일정 계산 (월간 모임은 +1개월, 주간 모임은 +7일)
      DateTime nextDate;
      final rule = latestPassed.recurringRule ?? '';
      if (rule.contains('weekly') || rule.contains('Sunday')) {
        nextDate = latestPassed.dateTime.add(const Duration(days: 7));
      } else if (rule.contains('biweekly')) {
        nextDate = latestPassed.dateTime.add(const Duration(days: 14));
      } else {
        // 기본 매월 둘째 주 토요일 또는 +30일
        nextDate = DateTime(
          latestPassed.dateTime.year,
          latestPassed.dateTime.month + 1,
          latestPassed.dateTime.day,
          latestPassed.dateTime.hour,
          latestPassed.dateTime.minute,
        );
      }

      // 만약 계산된 날짜가 여전히 과거라면 오늘 이후로 보정
      while (nextDate.isBefore(now)) {
        nextDate = nextDate.add(const Duration(days: 7));
      }

      final nextTitle = latestPassed.title.contains('정기')
          ? '${nextDate.month}월 정기 모임'
          : '${latestPassed.title} (다음 회차)';

      final newSchedule = GroupMeetingScheduleItem(
        id: 'sched-auto-${DateTime.now().millisecondsSinceEpoch}-${latestPassed.groupId}',
        groupId: latestPassed.groupId,
        title: nextTitle,
        dateTime: nextDate,
        location: latestPassed.location,
        isAttending: null,
        isRegular: true,
        recurringRule: latestPassed.recurringRule,
        memo: '이전 정기 모임 완료에 따라 자동으로 연동 생성된 다음 회차 일정입니다.',
        createdAt: DateTime.now(),
      );

      updatedList.add(newSchedule);
      changed = true;
    }

    if (changed) {
      state = updatedList;
      _persist();
    }
  }
}

final groupScheduleListProvider = StateNotifierProvider<
    GroupScheduleListNotifier, List<GroupMeetingScheduleItem>>((ref) {
  final store = ref.watch(localStoreProvider);
  final notifier = GroupScheduleListNotifier(null, store);
  notifier.checkAndRenewRecurringMeetings();
  return notifier;
});

/// 현재 선택된 모임의 다가오는 일정 목록 (미래 일정, D-Day 오름차순)
final upcomingSchedulesForSelectedGroupProvider =
    Provider<List<GroupMeetingScheduleItem>>((ref) {
  final selectedId = ref.watch(selectedGroupIdProvider);
  if (selectedId == null) return [];

  final all = ref.watch(groupScheduleListProvider);
  final filtered = all
      .where((s) => s.groupId == selectedId && !s.isPassed)
      .toList();
  filtered.sort((a, b) => a.dateTime.compareTo(b.dateTime));
  return filtered;
});

/// 현재 선택된 모임의 지난 기록 아카이브 목록 (과거 일정, 최신순)
final pastSchedulesForSelectedGroupProvider =
    Provider<List<GroupMeetingScheduleItem>>((ref) {
  final selectedId = ref.watch(selectedGroupIdProvider);
  if (selectedId == null) return [];

  final all = ref.watch(groupScheduleListProvider);
  final filtered = all
      .where((s) => s.groupId == selectedId && s.isPassed)
      .toList();
  filtered.sort((a, b) => b.dateTime.compareTo(a.dateTime));
  return filtered;
});

/// 협업 모임(`ScheduleRoom`)과 개인 모임 카테고리(`GroupCategoryItem`)를
/// 단일 표준 `GroupRoom` 파이프라인으로 통합 제공하는 프로바이더
final unifiedGroupRoomsProvider = Provider<List<GroupRoom>>((ref) {
  final scheduleRooms = ref.watch(scheduleRoomsProvider);
  final categoryGroups = ref.watch(groupListProvider);
  final me = ref.watch(currentUserProfileProvider);

  final byId = <String, GroupRoom>{};
  for (final room in scheduleRooms) {
    if (room.isDeleted) continue;
    byId[room.id] = room.toGroupRoom();
  }
  for (final item in categoryGroups) {
    byId.putIfAbsent(
      item.id,
      () => GroupRoom(
        id: item.id,
        title: item.name,
        categoryTag: '모임',
        groupCommonColorHex: item.themeColorHex,
        creatorId: me.uid,
        createdAt: item.createdAt,
        members: [
          GroupMember(
            userId: me.uid,
            nickname: me.name,
            memberColorHex: '#DFE7FD',
            role: GroupRole.host,
          ),
        ],
      ),
    );
  }
  return byId.values.toList(growable: false);
});

/// 고유 `categoryId` 인스턴스별 모임 목록 (`.family(categoryId)`)
final groupListForCategoryProvider =
    Provider.family<List<GroupCategoryItem>, String>((ref, categoryId) {
  final all = ref.watch(groupListProvider);
  final isPrimaryLegacy = ref.watch(
    isPrimaryLegacyCategoryProvider((
      categoryId: categoryId,
      categoryKey: 'group',
    )),
  );
  return all.where((g) {
    if (g.categoryId != null && g.categoryId!.isNotEmpty) {
      return g.categoryId == categoryId;
    }
    return isPrimaryLegacy;
  }).toList();
});

/// 고유 `categoryId` 인스턴스별 모임 일정 목록
final groupSchedulesForCategoryProvider =
    Provider.family<List<GroupMeetingScheduleItem>, String>((ref, categoryId) {
  final groups = ref.watch(groupListForCategoryProvider(categoryId));
  final ownedGroupIds = groups.map((g) => g.id).toSet();
  if (ownedGroupIds.isEmpty) return const <GroupMeetingScheduleItem>[];
  return ref
      .watch(groupScheduleListProvider)
      .where((s) => ownedGroupIds.contains(s.groupId))
      .toList();
});

/// 고유 `categoryId` 인스턴스별 선택된 모임 ID
final selectedGroupIdByCategoryProvider =
    StateProvider.family<String?, String>((ref, categoryId) {
  final groups = ref.watch(groupListForCategoryProvider(categoryId));
  return groups.isNotEmpty ? groups.first.id : null;
});

/// 고유 `categoryId` 인스턴스별 선택된 모임 객체
final selectedGroupByCategoryProvider =
    Provider.family<GroupCategoryItem?, String>((ref, categoryId) {
  final groups = ref.watch(groupListForCategoryProvider(categoryId));
  if (groups.isEmpty) return null;
  final selectedId = ref.watch(selectedGroupIdByCategoryProvider(categoryId));
  for (final g in groups) {
    if (g.id == selectedId) return g;
  }
  return groups.first;
});
