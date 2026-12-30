import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../services/storage/local_store.dart';
import '../../calendar/models/schedule_room.dart';
import '../../calendar/providers/calendar_provider.dart';
import '../../calendar/providers/schedule_room_provider.dart';
import '../../categories/models/category.dart';
import '../../categories/providers/category_provider.dart';
import '../../friends/providers/friend_system_provider.dart';
import '../../group/models/group_category_item.dart';
import '../../group/providers/group_category_provider.dart';
import '../../hobby/models/hobby_item.dart';
import '../../hobby/providers/hobby_provider.dart';
import '../../plan/models/plan_item.dart';
import '../../plan/providers/plan_provider.dart';
import '../../travel/models/trip_item.dart';
import '../../travel/providers/travel_provider.dart';
import '../../wedding/models/wedding_extras_models.dart';
import '../../wedding/models/wedding_item.dart';
import '../../wedding/providers/wedding_extras_provider.dart';
import '../../wedding/providers/wedding_provider.dart';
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
    _removeCategoryFromCalendarFilters(category.id);
    unawaited(syncHomeWidgetsFromRef(_ref));
    return item;
  }

  /// 삭제된 카테고리가 캘린더 필터(`calendarSelectedCategoriesProvider`)에 남아
  /// 캘린더 전체가 빈 화면으로 고정되는 현상을 방지한다.
  void _removeCategoryFromCalendarFilters(String categoryId) {
    try {
      final selected = _ref.read(calendarSelectedCategoriesProvider);
      if (selected.contains(categoryId)) {
        final next = Set<String>.from(selected)..remove(categoryId);
        _ref.read(calendarSelectedCategoriesProvider.notifier).state = next;
      }
      if (_ref.read(calendarCategoryFilterProvider) == categoryId) {
        _ref.read(calendarCategoryFilterProvider.notifier).state = null;
      }
    } catch (_) {}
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
    String? ownerUserId,
    bool detachedFromShared = false,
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
            ownerUserId: ownerUserId,
            trashScope: 'linked_category',
            detachedFromShared: detachedFromShared,
            originalData: {
              'categoryInstanceId': category.id,
              'metaKey': metaKey,
              'entry': entry,
              'planItems': mirrors.map((p) => p.toJson()).toList(),
            },
          ),
        );
  }

  /// 여행(진행/예정 및 지난 여행 보관함 포함)을 내 휴지통으로 안전 이동한다.
  ///
  /// - [deleteForCompanions]가 `false`(기본 안전값)이면 `trip.detachForUser(ownerUserId)`로
  ///   공유 격리 처리해 **동행인의 보관함과 데이터는 절대 건드리지 않고 내 것만** 휴지통으로 보낸다.
  /// - [deleteRoomMirrors]가 `true`이면 연결된 모임방의 공유 일정도 별도 휴지통 레코드로 분리 보관한다.
  TrashItem trashTravelTrip({
    required TripItem trip,
    required String ownerUserId,
    bool deleteForCompanions = false,
    bool deleteRoomMirrors = false,
  }) {
    final bool isDetached = !deleteForCompanions;
    final storedTrip = isDetached ? trip.detachForUser(ownerUserId) : trip;
    final trashItem = TrashItem(
      id: 'trash-trip-${trip.id}-${DateTime.now().microsecondsSinceEpoch}',
      entityType: TrashEntityType.event,
      originalTitle: trip.destination,
      deletedAt: DateTime.now(),
      categoryKey: 'travel',
      roomId: isDetached ? null : trip.linkedRoomId,
      ownerUserId: ownerUserId,
      trashScope: 'travel_trip',
      detachedFromShared: isDetached,
      originalData: {
        'kind': 'travel_trip',
        'trip': storedTrip.toJson(),
      },
    );

    _ref.read(trashBinProvider.notifier).moveToTrash(trashItem);
    _ref.read(travelTripListProvider.notifier).deleteTrip(trip.id);
    if (isDetached) {
      _ref.read(friendSystemProvider.notifier).detachSharedTripLocally(trip.id);
    }

    // 모임 공유 일정 함께 삭제 선택 시 별도 휴지통 레코드로 이동
    if (deleteRoomMirrors &&
        trip.linkedRoomId != null &&
        trip.linkedRoomId!.isNotEmpty) {
      final roomId = trip.linkedRoomId!;
      final rooms = _ref.read(scheduleRoomsProvider);
      final room = rooms.where((r) => r.id == roomId).firstOrNull;
      if (room != null) {
        final related = room.sharedEvents.where(
          (e) =>
              e.linkedEntityId == trip.id ||
              trip.daySchedules.any((d) => d.id == e.linkedEntityId),
        );
        for (final ev in related.toList()) {
          trashRoomEventSeparately(
            roomId: roomId,
            event: ev,
            ownerUserId: ownerUserId,
            detachedFromShared: isDetached,
          );
        }
      }
    }

    // 동행인에게도 함께 삭제를 명시적으로 체크한 경우에만 공유 삭제 동기화 기록
    if (deleteForCompanions && trip.companionUserIds.isNotEmpty) {
      final catId = trip.categoryId ?? 'travel';
      _ref.read(friendSystemProvider.notifier).syncSharedCalendarEvent(
            eventId: 'travel-trip-del-${trip.id}',
            categoryKey: 'travel',
            categoryId: catId,
            title: trip.destination,
            startDate: trip.startDate,
            endDate: trip.endDate,
            sourceType: 'travel_trip_delete',
            targetUids: trip.companionUserIds,
            targetNames: trip.companionNames,
            explicitRoomId:
                trip.linkedRoomId ?? 'travel_${catId}_${trip.id}',
          );
    }

    unawaited(syncHomeWidgetsFromRef(_ref));
    return trashItem;
  }

  /// 취미 세부 일정을 고유 휴지통 레코드로 이동한다.
  TrashItem trashHobbySchedule({
    required HobbyScheduleItem schedule,
    required String ownerUserId,
  }) {
    final trashItem = TrashItem(
      id: 'trash-hobby-${schedule.id}-${DateTime.now().microsecondsSinceEpoch}',
      entityType: TrashEntityType.event,
      originalTitle: schedule.title,
      deletedAt: DateTime.now(),
      categoryKey: 'hobby',
      ownerUserId: ownerUserId,
      trashScope: 'hobby_schedule',
      originalData: {
        'kind': 'hobby_schedule',
        'schedule': schedule.toJson(),
      },
    );
    _ref.read(trashBinProvider.notifier).moveToTrash(trashItem);
    _ref.read(hobbyScheduleListProvider.notifier).deleteSchedule(schedule.id);
    return trashItem;
  }

  /// 결혼 준비 체크리스트 항목을 고유 휴지통 레코드로 이동한다.
  TrashItem trashWeddingItem({
    required String categoryId,
    required WeddingItem item,
    required String ownerUserId,
    bool detachedFromShared = true,
  }) {
    final trashItem = TrashItem(
      id: 'trash-wed-${item.id}-${DateTime.now().microsecondsSinceEpoch}',
      entityType: TrashEntityType.event,
      originalTitle: item.title,
      deletedAt: DateTime.now(),
      categoryKey: 'wedding',
      ownerUserId: ownerUserId,
      trashScope: 'linked_category',
      detachedFromShared: detachedFromShared,
      originalData: {
        'kind': 'wedding_item',
        'categoryId': categoryId,
        'item': item.toJson(),
      },
    );
    _ref.read(trashBinProvider.notifier).moveToTrash(trashItem);
    _ref.read(weddingListByCategoryProvider(categoryId).notifier).removeItem(item.id);
    return trashItem;
  }

  /// 결혼 준비 청첩장 모임 항목을 고유 휴지통 레코드로 이동한다.
  TrashItem trashWeddingMeeting({
    required String categoryId,
    required WeddingInvitationMeeting meeting,
    required String ownerUserId,
    bool detachedFromShared = true,
  }) {
    final trashItem = TrashItem(
      id: 'trash-wed-meet-${meeting.id}-${DateTime.now().microsecondsSinceEpoch}',
      entityType: TrashEntityType.event,
      originalTitle: meeting.title,
      deletedAt: DateTime.now(),
      categoryKey: 'wedding',
      ownerUserId: ownerUserId,
      trashScope: 'linked_category',
      detachedFromShared: detachedFromShared,
      originalData: {
        'kind': 'wedding_meeting',
        'categoryId': categoryId,
        'meeting': meeting.toJson(),
      },
    );
    _ref.read(trashBinProvider.notifier).moveToTrash(trashItem);
    _ref
        .read(weddingExtrasByCategoryProvider(categoryId).notifier)
        .deleteMeeting(meeting.id);
    unawaited(syncHomeWidgetsFromRef(_ref));
    return trashItem;
  }

  /// 모임 카테고리 세부 일정을 고유 휴지통 레코드로 이동한다.
  TrashItem trashGroupSchedule({
    required GroupMeetingScheduleItem schedule,
    required String ownerUserId,
  }) {
    final trashItem = TrashItem(
      id: 'trash-grp-sched-${schedule.id}-${DateTime.now().microsecondsSinceEpoch}',
      entityType: TrashEntityType.event,
      originalTitle: schedule.title,
      deletedAt: DateTime.now(),
      categoryKey: 'group',
      ownerUserId: ownerUserId,
      trashScope: 'linked_category',
      originalData: {
        'kind': 'group_schedule',
        'schedule': schedule.toJson(),
      },
    );
    _ref.read(trashBinProvider.notifier).moveToTrash(trashItem);
    _ref.read(groupScheduleListProvider.notifier).deleteSchedule(schedule.id);
    return trashItem;
  }

  /// 개인 캘린더 `PlanItem` 하나를 독립 휴지통 레코드로 이동한다.
  TrashItem trashPlanSeparately({
    required PlanItem plan,
    required String ownerUserId,
    bool detachedFromShared = false,
  }) {
    final storedPlan = detachedFromShared
        ? plan.copyWith(roomLinks: const [])
        : plan;
    final trashItem = TrashItem(
      id: 'trash-plan-${plan.id}-${DateTime.now().microsecondsSinceEpoch}',
      entityType: TrashEntityType.plan,
      originalTitle: plan.title,
      deletedAt: DateTime.now(),
      categoryKey: plan.categoryKey,
      ownerUserId: ownerUserId,
      trashScope: 'personal_calendar',
      detachedFromShared: detachedFromShared,
      originalData: storedPlan.toJson(),
    );
    _ref.read(trashBinProvider.notifier).moveToTrash(trashItem);
    _ref.read(planListProvider.notifier).removeItem(plan.id);
    return trashItem;
  }

  /// 모임 공유 일정 `RoomSharedEvent` 하나를 독립 휴지통 레코드로 이동한다.
  TrashItem trashRoomEventSeparately({
    required String roomId,
    required RoomSharedEvent event,
    required String ownerUserId,
    bool detachedFromShared = false,
  }) {
    final storedEvent = event.copyWith(detachedFromShared: detachedFromShared);
    final trashItem = TrashItem(
      id: 'trash-ev-${event.id}-${DateTime.now().microsecondsSinceEpoch}',
      entityType: TrashEntityType.event,
      originalTitle: event.title,
      deletedAt: DateTime.now(),
      categoryKey: event.linkedCategoryKey,
      roomId: roomId,
      ownerUserId: ownerUserId,
      trashScope: 'room_shared',
      detachedFromShared: detachedFromShared,
      originalData: storedEvent.toJson(),
    );
    _ref.read(trashBinProvider.notifier).moveToTrash(trashItem);
    _ref.read(scheduleRoomsProvider.notifier).removeRoomEvent(roomId, event.id);
    return trashItem;
  }

  /// [item]을 원래 자리로 되돌린다. 성공했을 때만 휴지통에서 빼고 true.
  /// 되돌릴 곳(카테고리/방)이 사라졌거나 공유 격리된 상태여도 크래시 없이
  /// 가능한 안전한 단독 복구를 수행한다.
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

    // 1) 여행(TripItem) 복구 (신규 kind == 'travel_trip' + 레거시 호환)
    if (data['kind'] == 'travel_trip' && data['trip'] is Map) {
      return _restoreTravelTrip(
        Map<String, dynamic>.from(data['trip'] as Map),
        detached: item.detachedFromShared,
      );
    }
    if (item.categoryKey == 'travel' &&
        data['destination'] is String &&
        data['startDate'] is String) {
      return _restoreTravelTrip(data, detached: item.detachedFromShared);
    }

    // 2) 취미 세부 일정(HobbyScheduleItem) 복구
    if (data['kind'] == 'hobby_schedule' && data['schedule'] is Map) {
      final sched = HobbyScheduleItem.fromJson(
        Map<String, dynamic>.from(data['schedule'] as Map),
      );
      final existing = _ref.read(hobbyScheduleListProvider);
      if (!existing.any((s) => s.id == sched.id)) {
        _ref.read(hobbyScheduleListProvider.notifier).addSchedule(sched);
      }
      return true;
    }

    // 2-b) 결혼 준비 체크리스트 항목(WeddingItem) 복구
    if (data['kind'] == 'wedding_item' && data['item'] is Map) {
      final wedItem = WeddingItem.fromJson(
        Map<String, dynamic>.from(data['item'] as Map),
      );
      final rawCatId = data['categoryId'] as String?;
      final activeWeddings = _ref
          .read(categoryListProvider)
          .where((c) => !c.isDeleted && c.categoryKey == 'wedding')
          .toList();
      final targetCatId = (rawCatId != null &&
              activeWeddings.any((c) => c.id == rawCatId))
          ? rawCatId
          : (activeWeddings.isNotEmpty ? activeWeddings.first.id : null);
      if (targetCatId != null) {
        final existing = _ref.read(weddingListByCategoryProvider(targetCatId));
        if (!existing.any((i) => i.id == wedItem.id)) {
          _ref
              .read(weddingListByCategoryProvider(targetCatId).notifier)
              .addItem(wedItem);
        }
        return true;
      }
      if (wedItem.targetDate != null) {
        final fallbackId = 'restored-wed-${wedItem.id}';
        if (!_ref.read(planListProvider).any((p) => p.id == fallbackId)) {
          _ref.read(planListProvider.notifier).addItem(
                PlanItem(
                  id: fallbackId,
                  title: wedItem.title,
                  date: wedItem.targetDate!,
                  isAllDay: wedItem.deadlineTime == null,
                  deadlineTime: wedItem.deadlineTime,
                  categoryKey: 'plan',
                ),
              );
        }
        return true;
      }
      return false;
    }

    // 2-c) 결혼 준비 청첩장 모임(WeddingInvitationMeeting) 복구
    if (data['kind'] == 'wedding_meeting' && data['meeting'] is Map) {
      final meeting = WeddingInvitationMeeting.fromJson(
        Map<String, dynamic>.from(data['meeting'] as Map),
      );
      final rawCatId = data['categoryId'] as String?;
      final activeWeddings = _ref
          .read(categoryListProvider)
          .where((c) => !c.isDeleted && c.categoryKey == 'wedding')
          .toList();
      final targetCatId = (rawCatId != null &&
              activeWeddings.any((c) => c.id == rawCatId))
          ? rawCatId
          : (activeWeddings.isNotEmpty ? activeWeddings.first.id : null);
      if (targetCatId != null) {
        final existing =
            _ref.read(weddingExtrasByCategoryProvider(targetCatId)).meetings;
        if (!existing.any((m) => m.id == meeting.id)) {
          _ref
              .read(weddingExtrasByCategoryProvider(targetCatId).notifier)
              .addMeeting(meeting);
        }
        return true;
      }
      final fallbackDate = meeting.meetingDate ?? DateTime.now();
      final fallbackId = 'restored-wed-meet-${meeting.id}';
      if (!_ref.read(planListProvider).any((p) => p.id == fallbackId)) {
        _ref.read(planListProvider.notifier).addItem(
              PlanItem(
                id: fallbackId,
                title: meeting.title,
                date: DateTime(
                  fallbackDate.year,
                  fallbackDate.month,
                  fallbackDate.day,
                ),
                isAllDay: true,
                categoryKey: 'plan',
              ),
            );
      }
      return true;
    }

    // 2-d) 모임 카테고리 세부 일정(GroupMeetingScheduleItem) 복구
    if (data['kind'] == 'group_schedule' && data['schedule'] is Map) {
      final sched = GroupMeetingScheduleItem.fromJson(
        Map<String, dynamic>.from(data['schedule'] as Map),
      );
      final existing = _ref.read(groupScheduleListProvider);
      if (!existing.any((s) => s.id == sched.id)) {
        _ref.read(groupScheduleListProvider.notifier).addSchedule(sched);
      }
      return true;
    }

    // 3) 카테고리 metadata 항목 (목표/약속/루틴/시험/생일친구)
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
        var plan = PlanItem.fromJson(json);
        // 이미 삭제된 모임방이나 공유 격리된 레코드는 roomLinks를 안전 정리해 단독 복구
        if (item.detachedFromShared) {
          plan = plan.copyWith(roomLinks: const []);
        } else if (plan.roomLinks.isNotEmpty) {
          final existingRoomIds =
              _ref.read(scheduleRoomsProvider).map((r) => r.id).toSet();
          final validRooms =
              plan.roomLinks.where(existingRoomIds.contains).toList();
          if (validRooms.length != plan.roomLinks.length) {
            plan = plan.copyWith(roomLinks: validRooms);
          }
        }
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
        final ev = RoomSharedEvent.fromJson(data);
        if (_roomExists(item.roomId)) {
          _ref.read(scheduleRoomsProvider.notifier).addRoomEvent(item.roomId!, ev);
          return true;
        }
        // 모임방이 이미 삭제되었거나 탈퇴/격리된 상태면 내 개인 캘린더 일정으로 단독 안전 복구
        final fallbackPlan = PlanItem(
          id: 'restored-ev-${ev.id}',
          title: ev.title,
          date: DateTime(ev.date.year, ev.date.month, ev.date.day),
          endDate: ev.endDate,
          isAllDay: ev.isAllDay,
          categoryKey: ev.linkedCategoryKey ?? item.categoryKey ?? 'plan',
          categoryInstanceId: ev.linkedCategoryId,
        );
        if (!_ref.read(planListProvider).any((p) => p.id == fallbackPlan.id)) {
          _ref.read(planListProvider.notifier).addItem(fallbackPlan);
        }
        return true;
      default:
        return false;
    }
  }

  bool _restoreTravelTrip(
    Map<String, dynamic> tripJson, {
    required bool detached,
  }) {
    var trip = TripItem.fromJson(tripJson);
    if (detached) {
      trip = trip.copyWith(
        detachedFromShared: true,
        isSharedOwner: true,
        companionUserIds: const [],
      );
    }

    // 원래 속했던 여행 카테고리가 휴지통(Soft Delete) 또는 영구 삭제 상태인지 확인해
    // 복구된 여행이 유령(비가시) 상태로 빠지지 않도록 안전 처리한다.
    final allCategories = _ref.read(categoryListProvider);
    final activeTravelCats = allCategories
        .where((c) => !c.isDeleted && c.categoryKey == 'travel')
        .toList();

    final hasExactActive = trip.categoryId != null &&
        trip.categoryId!.isNotEmpty &&
        activeTravelCats.any((c) => c.id == trip.categoryId);

    if (!hasExactActive) {
      if (activeTravelCats.isNotEmpty) {
        // 다른 활성 여행 카테고리가 있으면 거기로 안전 귀속
        trip = trip.copyWith(categoryId: activeTravelCats.first.id);
      } else {
        // 유일한 여행 카테고리가 휴지통(Soft Delete)에 있다면 함께 자동 복구해 즉시 노출
        final deletedTravelCat = allCategories
            .where((c) =>
                c.isDeleted &&
                ((trip.categoryId != null && c.id == trip.categoryId) ||
                    c.categoryKey == 'travel'))
            .firstOrNull;
        if (deletedTravelCat != null) {
          _ref
              .read(categoryListProvider.notifier)
              .restoreSoftDeletedCategory(deletedTravelCat);
          // 휴지통에 남아 있던 해당 카테고리 레코드도 중복 복구되지 않게 정리
          final catTrashIds = _ref
              .read(trashBinProvider)
              .where((t) =>
                  t.entityType == TrashEntityType.category &&
                  t.originalData['id'] == deletedTravelCat.id)
              .map((t) => t.id)
              .toList();
          if (catTrashIds.isNotEmpty) {
            _ref
                .read(trashBinProvider.notifier)
                .permanentlyDeleteMultiple(catTrashIds);
          }
          trip = trip.copyWith(categoryId: deletedTravelCat.id);
        } else {
          // 여행 카테고리가 영구 삭제되어 전혀 없을 때는 단독 캘린더 일정으로 폴백해 유실 방지
          final fallbackId = 'restored-trip-${trip.id}';
          if (!_ref.read(planListProvider).any((p) => p.id == fallbackId)) {
            _ref.read(planListProvider.notifier).addItem(
                  PlanItem(
                    id: fallbackId,
                    title: trip.destination,
                    date: DateTime(
                      trip.startDate.year,
                      trip.startDate.month,
                      trip.startDate.day,
                    ),
                    endDate: DateTime(
                      trip.endDate.year,
                      trip.endDate.month,
                      trip.endDate.day,
                    ),
                    isAllDay: true,
                    categoryKey: 'plan',
                  ),
                );
          }
          unawaited(syncHomeWidgetsFromRef(_ref));
          return true;
        }
      }
    }

    final existingTrips = _ref.read(travelTripListProvider);
    if (!existingTrips.any((t) => t.id == trip.id)) {
      _ref.read(travelTripListProvider.notifier).addTrip(trip);
    }
    unawaited(syncHomeWidgetsFromRef(_ref));
    return true;
  }

  bool _roomExists(String? roomId) =>
      roomId != null && _ref.read(scheduleRoomsProvider).any((r) => r.id == roomId);

  bool _restoreCategoryEntry(Map<String, dynamic> data) {
    final categoryId = data['categoryInstanceId'] as String?;
    final metaKey = data['metaKey'] as String;
    final entry = Map<String, dynamic>.from(data['entry'] as Map);

    final allCategories = _ref.read(categoryListProvider);
    final activeExact = allCategories
        .where((c) => !c.isDeleted && c.id == categoryId)
        .firstOrNull;
    final anyExact = allCategories.where((c) => c.id == categoryId).firstOrNull;
    final targetCategory = activeExact ?? anyExact;

    if (targetCategory != null) {
      final meta = Map<String, dynamic>.from(targetCategory.metadata ?? {});
      final list =
          List<dynamic>.from(meta[metaKey] as List<dynamic>? ?? const []);
      final alreadyThere = list.any((e) => e is Map && e['id'] == entry['id']);
      if (!alreadyThere) list.insert(0, entry);
      meta[metaKey] = list;
      meta['isInitialized'] = true;
      _ref
          .read(categoryListProvider.notifier)
          .updateCategory(targetCategory.copyWith(metadata: meta));
    }

    final planNotifier = _ref.read(planListProvider.notifier);
    final existingIds = _ref.read(planListProvider).map((p) => p.id).toSet();
    final existingRoomIds =
        _ref.read(scheduleRoomsProvider).map((r) => r.id).toSet();
    final mirrors = (data['planItems'] as List<dynamic>? ?? const [])
        .whereType<Map>()
        .map((m) => PlanItem.fromJson(Map<String, dynamic>.from(m)))
        .where((p) => !existingIds.contains(p.id))
        .map(
          (p) => p.copyWith(
            roomLinks: p.roomLinks.where(existingRoomIds.contains).toList(),
          ),
        )
        .toList();
    if (mirrors.isNotEmpty) {
      planNotifier.addItems(mirrors);
      return true;
    }

    // 원본 카테고리가 영구 삭제된 상태여도 크래시 없이 단독 PlanItem으로 안전 복구
    if (targetCategory == null) {
      final fallbackTitle = entry['title']?.toString() ??
          entry['name']?.toString() ??
          '복원된 일정';
      final fallbackDateRaw = entry['date']?.toString() ??
          entry['targetDate']?.toString() ??
          entry['birthday']?.toString();
      final fallbackDate = fallbackDateRaw != null
          ? (DateTime.tryParse(fallbackDateRaw) ?? DateTime.now())
          : DateTime.now();
      final fallbackId =
          'restored-entry-${entry['id'] ?? DateTime.now().microsecondsSinceEpoch}';
      if (!existingIds.contains(fallbackId)) {
        planNotifier.addItem(
          PlanItem(
            id: fallbackId,
            title: fallbackTitle,
            date: DateTime(
              fallbackDate.year,
              fallbackDate.month,
              fallbackDate.day,
            ),
            isAllDay: true,
            categoryKey: 'plan',
          ),
        );
      }
      return true;
    }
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

    // ② planListProvider의 해당 categoryInstanceId 소속 일정 정리 (+ 모임방 미러 정리용 ID 수집)
    final purgedPlanIds = <String>{};
    try {
      final planNotifier = _ref.read(planListProvider.notifier);
      final ownedPlans = _ref
          .read(planListProvider)
          .where((p) => p.categoryInstanceId == categoryId)
          .toList();
      for (final p in ownedPlans) {
        purgedPlanIds.add(p.id);
        planNotifier.removeItem(p.id);
      }
    } catch (e) {
      developer.log(
        'failed to purge plans for category $categoryId: $e',
        name: 'Haruchip.Trash',
      );
    }

    // ②-b 모임방(`scheduleRoomsProvider`)에 남아 있는 해당 카테고리·일정 미러 정리
    try {
      _ref.read(scheduleRoomsProvider.notifier).removeCategoryRoomMirrors(
            categoryId: categoryId,
            purgedPlanIds: purgedPlanIds,
          );
    } catch (e) {
      developer.log(
        'failed to purge room mirrors for category $categoryId: $e',
        name: 'Haruchip.Trash',
      );
    }

    // ②-c 캘린더 필터 잔류 ID 정리
    _removeCategoryFromCalendarFilters(categoryId);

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

    // ⑤ 홈 위젯 selectedCategoryId / pinnedCategoryId / planId 안전 초기화 + 네이티브 동기화
    try {
      unawaited(
        _ref
            .read(homeWidgetSettingsProvider.notifier)
            .clearCategoryReferenceIfMatches(
              categoryId,
              purgedPlanIds: purgedPlanIds,
            )
            .then((_) => syncHomeWidgetsFromRef(_ref)),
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
