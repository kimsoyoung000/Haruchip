import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../services/storage/local_store.dart';
import '../../calendar/models/schedule_room.dart';
import '../../calendar/providers/schedule_room_provider.dart';
import '../../categories/models/category.dart';
import '../../categories/providers/category_provider.dart';
import '../../friends/providers/friend_system_provider.dart';
import '../../hobby/providers/hobby_provider.dart';
import '../../plan/models/plan_item.dart';
import '../../plan/providers/plan_provider.dart';
import '../../travel/providers/travel_provider.dart';
import '../../widgets/providers/home_widget_provider.dart';
import '../models/trash_item.dart';
import '../providers/trash_provider.dart';

/// [before]에는 있는데 [after]에서 빠진 항목 — "삭제된 항목" 판별용.
/// 수정(같은 id 유지)은 삭제로 치지 않는다.
List<T> removedById<T>(List<T> before, List<T> after, String Function(T) idOf) {
  final kept = after.map(idOf).toSet();
  return before.where((e) => !kept.contains(idOf(e))).toList();
}

/// 휴지통으로 보내기 / 휴지통에서 원래 자리로 복구하기를 한곳에서 처리한다.
///
/// 목표·약속·루틴·시험·생일친구는 카테고리 `metadata[metaKey]` 목록 안에
/// 살고, 캘린더 노출용 PlanItem(미러)을 따로 가진다. 휴지통에는 원본 항목
/// JSON + 미러 PlanItem JSON을 함께 보관해서, 복구 시 둘 다 그대로 되살린다.
class TrashService {
  TrashService(this._ref);

  final Ref _ref;

  /// 카테고리 자체를 Soft Delete 마킹(`isDeleted = true`, `deletedAt = now`)하고
  /// 전역 휴지통(`TrashItem(entityType: TrashEntityType.category)`)에 30일 보관한다.
  TrashItem trashCategory(Category category) {
    final now = DateTime.now();
    final marked = _ref
            .read(categoryListProvider.notifier)
            .softDeleteCategory(category.id, deletedAt: now) ??
        category.copyWith(isDeleted: true, deletedAt: now);

    final item = TrashItem.fromCategory(marked);
    _ref.read(trashBinProvider.notifier).moveToTrash(item);
    return item;
  }

  /// 카테고리 항목 하나를 휴지통으로 보내고, 캘린더 미러 PlanItem을
  /// 일정 목록에서 내린다(휴지통에 보관되므로 복구 가능).
  void trashCategoryEntry({
    required TrashEntityType type,
    required Category category,
    required String metaKey,
    required Map<String, dynamic> entry,
    required String title,
    Set<String> mirrorPlanIds = const {},
  }) {
    final planNotifier = _ref.read(planListProvider.notifier);
    final mirrors = _ref
        .read(planListProvider)
        .where((p) => mirrorPlanIds.contains(p.id))
        .toList();
    for (final p in mirrors) {
      planNotifier.removeItem(p.id);
    }

    _ref.read(trashBinProvider.notifier).moveToTrash(
          TrashItem(
            id: 'trash-${type.name}-${entry['id']}-${DateTime.now().microsecondsSinceEpoch}',
            entityType: type,
            originalTitle: title,
            deletedAt: DateTime.now(),
            categoryKey: category.categoryKey,
            originalData: {
              'categoryInstanceId': category.id,
              'metaKey': metaKey,
              'entry': entry,
              'planItems': mirrors.map((p) => p.toJson()).toList(),
            },
          ),
        );
  }

  /// [item]을 원래 자리로 되돌린다. 성공했을 때만 휴지통에서 빼고 true.
  /// 되돌릴 곳(카테고리/방)이 사라졌거나 지원하지 않는 유형이면 false —
  /// 이때 항목은 휴지통에 그대로 남는다(조용히 데이터가 사라지지 않게).
  bool restore(TrashItem item) {
    final bool ok;
    try {
      ok = _restoreInto(item);
    } catch (_) {
      return false;
    }
    if (ok) {
      _ref.read(trashBinProvider.notifier).restore(item.id);
    }
    return ok;
  }

  bool _restoreInto(TrashItem item) {
    final data = item.originalData;
    if (data.isEmpty) return false;

    // 카테고리 metadata 항목 (목표/약속/루틴/시험/생일친구)
    if (data['metaKey'] is String && data['entry'] is Map) {
      return _restoreCategoryEntry(data);
    }

    switch (item.entityType) {
      case TrashEntityType.category:
        final restoredCategory = CategoryModel.fromJson(data);
        _ref
            .read(categoryListProvider.notifier)
            .restoreSoftDeletedCategory(restoredCategory);
        return true;
      case TrashEntityType.plan:
        final json = {
          ...data,
          'categoryKey': data['categoryKey'] ?? item.categoryKey ?? 'plan',
        };
        final plan = PlanItem.fromJson(json);
        if (!_ref.read(planListProvider).any((p) => p.id == plan.id)) {
          _ref.read(planListProvider.notifier).addItem(plan);
        }
        return true;
      case TrashEntityType.settlement:
        if (!_roomExists(item.roomId)) return false;
        _ref
            .read(scheduleRoomsProvider.notifier)
            .restoreSettlementRecord(item.roomId!, SettlementRecord.fromJson(data));
        return true;
      case TrashEntityType.notice:
        if (!_roomExists(item.roomId)) return false;
        _ref.read(scheduleRoomsProvider.notifier).addRoomNotice(item.roomId!, RoomNotice.fromJson(data));
        return true;
      case TrashEntityType.vote:
        if (!_roomExists(item.roomId)) return false;
        _ref.read(scheduleRoomsProvider.notifier).createRoomVote(item.roomId!, RoomVote.fromJson(data));
        return true;
      case TrashEntityType.event:
        if (!_roomExists(item.roomId)) return false;
        _ref
            .read(scheduleRoomsProvider.notifier)
            .addRoomEvent(item.roomId!, RoomSharedEvent.fromJson(data));
        return true;
      default:
        return false;
    }
  }

  bool _roomExists(String? roomId) =>
      roomId != null && _ref.read(scheduleRoomsProvider).any((r) => r.id == roomId);

  bool _restoreCategoryEntry(Map<String, dynamic> data) {
    final categoryId = data['categoryInstanceId'] as String?;
    final metaKey = data['metaKey'] as String;
    final entry = Map<String, dynamic>.from(data['entry'] as Map);

    final matches = _ref.read(categoryListProvider).where((c) => c.id == categoryId);
    if (matches.isEmpty) return false;
    final category = matches.first;

    final meta = Map<String, dynamic>.from(category.metadata ?? {});
    final list = List<dynamic>.from(meta[metaKey] as List<dynamic>? ?? const []);
    final alreadyThere = list.any((e) => e is Map && e['id'] == entry['id']);
    if (!alreadyThere) list.insert(0, entry);
    meta[metaKey] = list;
    meta['isInitialized'] = true;
    _ref.read(categoryListProvider.notifier).updateCategory(category.copyWith(metadata: meta));

    final planNotifier = _ref.read(planListProvider.notifier);
    final existingIds = _ref.read(planListProvider).map((p) => p.id).toSet();
    final mirrors = (data['planItems'] as List<dynamic>? ?? const [])
        .whereType<Map>()
        .map((m) => PlanItem.fromJson(Map<String, dynamic>.from(m)))
        .where((p) => !existingIds.contains(p.id))
        .toList();
    if (mirrors.isNotEmpty) planNotifier.addItems(mirrors);
    return true;
  }

  /// 단일 휴지통 항목 영구 삭제 (카테고리인 경우 소속 일정·로컬 버킷·파트너 링크·위젯 참조까지 완전 정리)
  void permanentlyDelete(TrashItem item) {
    _purgeItemArtifacts(item);
    _ref.read(trashBinProvider.notifier).permanentlyDelete(item.id);
  }

  /// 복수 휴지통 항목 영구 삭제
  void permanentlyDeleteMultiple(Iterable<TrashItem> items) {
    final list = items.toList();
    for (final item in list) {
      _purgeItemArtifacts(item);
    }
    _ref
        .read(trashBinProvider.notifier)
        .permanentlyDeleteMultiple(list.map((e) => e.id));
  }

  /// 휴지통 전체 비우기 (보관 중인 모든 항목의 연관 아티팩트까지 완전 정리)
  void emptyTrash() {
    final allItems = List<TrashItem>.from(_ref.read(trashBinProvider));
    for (final item in allItems) {
      _purgeItemArtifacts(item);
    }
    _ref.read(trashBinProvider.notifier).emptyTrash();
  }

  void _purgeItemArtifacts(TrashItem item) {
    if (item.entityType != TrashEntityType.category) return;

    final rawId = item.originalData['id'];
    final categoryId = rawId is String ? rawId.trim() : '';
    if (categoryId.isEmpty) return;

    final rawKey = item.originalData['categoryKey'];
    final categoryKey = (rawKey is String && rawKey.trim().isNotEmpty)
        ? rawKey.trim()
        : (item.categoryKey ?? '');

    // ① categoryListProvider의 Soft Delete 레코드 실삭제
    try {
      _ref.read(categoryListProvider.notifier).removeCategory(categoryId);
    } catch (e) {
      developer.log(
        'failed to remove category $categoryId: $e',
        name: 'Haruchip.Trash',
      );
    }

    // ② planListProvider의 해당 categoryInstanceId 소속 일정 정리
    try {
      final planNotifier = _ref.read(planListProvider.notifier);
      final ownedPlans = _ref
          .read(planListProvider)
          .where((p) => p.categoryInstanceId == categoryId)
          .toList();
      for (final p in ownedPlans) {
        planNotifier.removeItem(p.id);
      }
    } catch (e) {
      developer.log(
        'failed to purge plans for category $categoryId: $e',
        name: 'Haruchip.Trash',
      );
    }

    // ③ localStoreProvider의 도메인 버킷 및 인메모리 도메인 데이터 삭제
    _purgeCategoryLocalStoreBuckets(categoryId);

    // ④ 파트너 공유방(friendSystemProvider) 잔여 링크·타이머 정리
    try {
      final friendState = _ref.read(friendSystemProvider);
      final friendNotifier = _ref.read(friendSystemProvider.notifier);
      if (friendState.partnerLinks.containsKey(categoryId)) {
        friendNotifier.disconnectCategoryPartner(
          categoryKey.isNotEmpty ? categoryKey : categoryId,
          categoryId: categoryId,
        );
      } else if (categoryKey.isNotEmpty &&
          friendState.partnerLinks.containsKey(categoryKey)) {
        final hasOtherSameKey = _ref
            .read(categoryListProvider)
            .any((c) => !c.isDeleted && c.categoryKey == categoryKey);
        if (!hasOtherSameKey) {
          friendNotifier.disconnectCategoryPartner(categoryKey);
        }
      }
    } catch (e) {
      developer.log(
        'failed to disconnect partner link for category $categoryId: $e',
        name: 'Haruchip.Trash',
      );
    }

    // ⑤ 홈 위젯 selectedCategoryId / pinnedCategoryId 안전 초기화
    try {
      unawaited(
        _ref
            .read(homeWidgetSettingsProvider.notifier)
            .clearCategoryReferenceIfMatches(categoryId),
      );
    } catch (e) {
      developer.log(
        'failed to clear widget category ref $categoryId: $e',
        name: 'Haruchip.Trash',
      );
    }
  }

  void _purgeCategoryLocalStoreBuckets(String categoryId) {
    try {
      final store = _ref.read(localStoreProvider);

      // 취미 버킷 내부의 hobbyId별 일정 버킷도 먼저 수집해 함께 삭제
      final hobbyBucketKey = LocalStoreKeys.hobbyItemsForCategory(categoryId);
      final rawHobbies = store.readString(hobbyBucketKey);
      final removedHobbyIds = <String>{};
      if (rawHobbies != null && rawHobbies.isNotEmpty) {
        try {
          final decoded = jsonDecode(rawHobbies);
          if (decoded is List) {
            for (final entry in decoded) {
              if (entry is Map && entry['id'] is String) {
                final hid = (entry['id'] as String).trim();
                if (hid.isNotEmpty) {
                  removedHobbyIds.add(hid);
                  unawaited(
                    store.remove(LocalStoreKeys.hobbySchedulesForHobby(hid)),
                  );
                }
              }
            }
          }
        } catch (_) {}
      }

      // 카테고리 귀속 도메인 버킷 전체 삭제
      for (final key in LocalStoreKeys.allCategoryScopedKeys(categoryId)) {
        unawaited(store.remove(key));
      }

      // 여행/취미 인덱스 목록에서 해당 버킷 ID 제거
      _removeFromJsonStringList(
        store,
        LocalStoreKeys.travelTripsIndex,
        {categoryId},
      );
      _removeFromJsonStringList(
        store,
        LocalStoreKeys.hobbyItemsIndex,
        {categoryId},
      );
      if (removedHobbyIds.isNotEmpty) {
        _removeFromJsonStringList(
          store,
          LocalStoreKeys.hobbySchedulesIndex,
          removedHobbyIds,
        );
      }
    } catch (e) {
      developer.log(
        'failed to purge local store buckets for $categoryId: $e',
        name: 'Haruchip.Trash',
      );
    }

    // 인메모리 여행/취미 목록에서도 해당 categoryId 소속 항목 즉시 정리
    try {
      final trips = _ref
          .read(travelTripListProvider)
          .where((t) => t.categoryId == categoryId)
          .toList();
      for (final t in trips) {
        _ref.read(travelTripListProvider.notifier).deleteTrip(t.id);
      }
    } catch (_) {}

    try {
      final hobbies = _ref
          .read(hobbyListProvider)
          .where((h) => h.categoryId == categoryId)
          .toList();
      final hobbyIds = hobbies.map((h) => h.id).toSet();
      for (final h in hobbies) {
        _ref.read(hobbyListProvider.notifier).deleteHobby(h.id);
      }
      if (hobbyIds.isNotEmpty) {
        final schedules = _ref
            .read(hobbyScheduleListProvider)
            .where((s) => hobbyIds.contains(s.hobbyId))
            .toList();
        for (final s in schedules) {
          _ref.read(hobbyScheduleListProvider.notifier).deleteSchedule(s.id);
        }
      }
    } catch (_) {}
  }

  void _removeFromJsonStringList(
    LocalStore store,
    String indexKey,
    Set<String> targets,
  ) {
    final raw = store.readString(indexKey);
    if (raw == null || raw.isEmpty) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return;
      final next = decoded
          .map((e) => e.toString())
          .where((id) => !targets.contains(id))
          .toList();
      if (next.length != decoded.length) {
        unawaited(store.writeString(indexKey, jsonEncode(next)));
      }
    } catch (_) {}
  }
}

final trashServiceProvider = Provider<TrashService>((ref) => TrashService(ref));
