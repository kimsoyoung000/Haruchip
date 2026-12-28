import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../categories/providers/category_provider.dart';
import '../data/travel_default_data.dart';
import '../models/inter_trip_plan.dart';
import '../models/trip_item.dart';

/// 여행 목록 상태 관리 Notifier
class TravelTripListNotifier extends StateNotifier<List<TripItem>> {
  TravelTripListNotifier([List<TripItem>? initial])
      : super(initial ?? getInitialMockTrips());

  /// 새 여행 추가
  void addTrip(TripItem trip) {
    final next = [...state, trip];
    _sortTrips(next);
  }

  /// 여행 정보 수정
  void updateTrip(TripItem trip) {
    final next = [
      for (final t in state)
        if (t.id == trip.id) trip else t,
    ];
    _sortTrips(next);
  }

  /// 여행 삭제
  void deleteTrip(String tripId) {
    state = state.where((t) => t.id != tripId).toList();
  }

  /// 짐 싸기 체크박스 토글
  void togglePackingItem(String tripId, String itemId) {
    state = [
      for (final trip in state)
        if (trip.id == tripId)
          trip.copyWith(
            packingList: [
              for (final p in trip.packingList)
                if (p.id == itemId) p.copyWith(isChecked: !p.isChecked) else p,
            ],
          )
        else
          trip,
    ];
  }

  /// 짐 싸기 항목 직접 추가
  void addPackingItem(String tripId, String title, [String category = '기타']) {
    final trimmed = title.trim();
    if (trimmed.isEmpty) return;

    final newItem = PackingCheckItem(
      id: 'pack-${DateTime.now().microsecondsSinceEpoch}',
      title: trimmed,
      category: category,
      isChecked: false,
    );

    state = [
      for (final trip in state)
        if (trip.id == tripId)
          trip.copyWith(
            packingList: [...trip.packingList, newItem],
          )
        else
          trip,
    ];
  }

  /// 짐 싸기 항목 삭제
  void removePackingItem(String tripId, String itemId) {
    state = [
      for (final trip in state)
        if (trip.id == tripId)
          trip.copyWith(
            packingList:
                trip.packingList.where((p) => p.id != itemId).toList(),
          )
        else
          trip,
    ];
  }

  /// 기본 필수 템플릿 불러오기
  void loadDefaultPackingList(String tripId) {
    final tpls = kDefaultPackingTemplates
        .map(
          (p) => PackingCheckItem(
            id: 'pack-tpl-${DateTime.now().microsecondsSinceEpoch}-${p.id}',
            title: p.title,
            category: p.category,
            isChecked: false,
          ),
        )
        .toList();

    state = [
      for (final trip in state)
        if (trip.id == tripId)
          trip.copyWith(
            packingList: [
              ...trip.packingList,
              for (final t in tpls)
                if (!trip.packingList.any((e) => e.title == t.title)) t,
            ],
          )
        else
          trip,
    ];
  }

  /// '이전 여행 짐 복사'
  void copyPackingListFrom(String toTripId, String fromTripId) {
    final matches = state.where((t) => t.id == fromTripId);
    if (matches.isEmpty) return;
    final fromTrip = matches.first;
    final copiedList = fromTrip.packingList
        .map(
          (p) => PackingCheckItem(
            id: 'copy-${DateTime.now().microsecondsSinceEpoch}-${p.id}',
            title: p.title,
            category: p.category,
            isChecked: false,
          ),
        )
        .toList();

    state = [
      for (final trip in state)
        if (trip.id == toTripId)
          trip.copyWith(
            packingList: [
              ...trip.packingList,
              for (final c in copiedList)
                if (!trip.packingList.any((e) => e.title == c.title)) c,
            ],
          )
        else
          trip,
    ];
  }

  /// Day별 세부 일정 추가 (insertAtDayIndex 지정 시 해당 일자 중간에 바로 삽입)
  void addDaySchedule(
    String tripId,
    DayScheduleItem item, {
    int? insertAtDayIndex,
  }) {
    state = [
      for (final trip in state)
        if (trip.id == tripId)
          trip.copyWith(
            daySchedules: _insertSchedule(
              trip.daySchedules,
              item,
              insertAtDayIndex: insertAtDayIndex,
            ),
          )
        else
          trip,
    ];
  }

  List<DayScheduleItem> _insertSchedule(
    List<DayScheduleItem> existing,
    DayScheduleItem item, {
    int? insertAtDayIndex,
  }) {
    final otherDays =
        existing.where((s) => s.dayNumber != item.dayNumber).toList();
    final sameDay =
        existing.where((s) => s.dayNumber == item.dayNumber).toList();

    if (insertAtDayIndex != null) {
      final safeIdx = insertAtDayIndex.clamp(0, sameDay.length);
      sameDay.insert(safeIdx, item);
    } else {
      sameDay.add(item);
    }

    final merged = [...otherDays, ...sameDay];
    return _groupByDayPreservingOrder(merged);
  }

  /// Day별 세부 일정 드래그 앤 드롭 순서 변경
  void reorderDaySchedules(
    String tripId,
    int dayNumber,
    int oldIndex,
    int newIndex,
  ) {
    state = [
      for (final trip in state)
        if (trip.id == tripId)
          trip.copyWith(
            daySchedules: _reorderInDay(
              trip.daySchedules,
              dayNumber,
              oldIndex,
              newIndex,
            ),
          )
        else
          trip,
    ];
  }

  List<DayScheduleItem> _reorderInDay(
    List<DayScheduleItem> existing,
    int dayNumber,
    int oldIndex,
    int newIndex,
  ) {
    final sameDay = existing.where((s) => s.dayNumber == dayNumber).toList();
    if (oldIndex < 0 || oldIndex >= sameDay.length) return existing;
    var targetIndex = newIndex;
    if (oldIndex < targetIndex) {
      targetIndex -= 1;
    }
    targetIndex = targetIndex.clamp(0, sameDay.length - 1);
    final moved = sameDay.removeAt(oldIndex);
    sameDay.insert(targetIndex, moved);

    final otherDays = existing.where((s) => s.dayNumber != dayNumber).toList();
    return _groupByDayPreservingOrder([...otherDays, ...sameDay]);
  }

  List<DayScheduleItem> _groupByDayPreservingOrder(
    List<DayScheduleItem> items,
  ) {
    final byDay = <int, List<DayScheduleItem>>{};
    for (final item in items) {
      byDay.putIfAbsent(item.dayNumber, () => []).add(item);
    }
    final sortedDays = byDay.keys.toList()..sort();
    return [
      for (final d in sortedDays) ...byDay[d]!,
    ];
  }

  /// Day별 세부 일정 수정
  void updateDaySchedule(String tripId, DayScheduleItem item) {
    state = [
      for (final trip in state)
        if (trip.id == tripId)
          trip.copyWith(
            daySchedules: _groupByDayPreservingOrder([
              for (final s in trip.daySchedules)
                if (s.id == item.id) item else s,
            ]),
          )
        else
          trip,
    ];
  }

  /// Day별 세부 일정 삭제
  void deleteDaySchedule(String tripId, String scheduleId) {
    state = [
      for (final trip in state)
        if (trip.id == tripId)
          trip.copyWith(
            daySchedules:
                trip.daySchedules.where((s) => s.id != scheduleId).toList(),
          )
        else
          trip,
    ];
  }

  /// 동행 친구 토글 (추가/제거)
  void toggleCompanion(String tripId, String userId, {String? nickname}) {
    state = [
      for (final trip in state)
        if (trip.id == tripId) _toggleCompanionOnTrip(trip, userId, nickname) else trip,
    ];
  }

  TripItem _toggleCompanionOnTrip(
    TripItem trip,
    String userId,
    String? nickname,
  ) {
    final exists = trip.companionUserIds.contains(userId);
    if (exists) {
      final idx = trip.companionUserIds.indexOf(userId);
      final nextIds = trip.companionUserIds.where((id) => id != userId).toList();
      final nextNames = List<String>.from(trip.companionNames);
      if (nickname != null && nickname.trim().isNotEmpty) {
        nextNames.remove(nickname.trim());
      } else if (idx >= 0 && idx < nextNames.length) {
        nextNames.removeAt(idx);
      }
      return trip.copyWith(
        companionUserIds: nextIds,
        companionNames: nextNames,
      );
    } else {
      final nextIds = [...trip.companionUserIds, userId];
      final nextNames = List<String>.from(trip.companionNames);
      if (nickname != null &&
          nickname.trim().isNotEmpty &&
          !nextNames.contains(nickname.trim())) {
        nextNames.add(nickname.trim());
      }
      return trip.copyWith(
        companionUserIds: nextIds,
        companionNames: nextNames,
      );
    }
  }

  /// 동행 친구 일괄 설정 (UID + 닉네임 스냅샷 영구 보존)
  ///
  /// 친구 목록에서 이미 삭제된 친구가 기존 `companionNames`에 남아있을 경우,
  /// 사용자가 명시적으로 제거하지 않는 한 `preservedNames`로 텍스트를 보존한다.
  void setCompanions(
    String tripId,
    List<String> userIds, {
    List<String>? companionNames,
  }) {
    state = [
      for (final trip in state)
        if (trip.id == tripId)
          trip.copyWith(
            companionUserIds: List<String>.from(userIds),
            companionNames: companionNames != null
                ? companionNames
                    .map((n) => n.trim())
                    .where((n) => n.isNotEmpty)
                    .toSet()
                    .toList()
                : trip.companionNames,
          )
        else
          trip,
    ];
  }

  /// 친구 삭제 이벤트 발생 시에도 여행 내 `companionNames` 텍스트는 절대 지우지 않고 보존
  void detachDeletedFriendSafely(String deletedFriendUid) {
    state = [
      for (final trip in state)
        if (trip.companionUserIds.contains(deletedFriendUid))
          trip.copyWith(
            companionUserIds: trip.companionUserIds
                .where((id) => id != deletedFriendUid)
                .toList(),
            // companionNames는 삭제하지 않고 원문 텍스트 영구 보존
            companionNames: trip.companionNames,
          )
        else
          trip,
    ];
  }

  /// 여행 가계부 지출 항목 추가
  void addExpense(String tripId, TripExpenseItem expense) {
    if (expense.amount <= 0 || expense.description.trim().isEmpty) return;
    state = [
      for (final trip in state)
        if (trip.id == tripId)
          trip.copyWith(
            expenses: [expense, ...trip.expenses],
          )
        else
          trip,
    ];
  }

  /// 여행 가계부 지출 항목 삭제
  void deleteExpense(String tripId, String expenseId) {
    state = [
      for (final trip in state)
        if (trip.id == tripId)
          trip.copyWith(
            expenses: trip.expenses.where((e) => e.id != expenseId).toList(),
          )
        else
          trip,
    ];
  }

  void _sortTrips(List<TripItem> list) {
    list.sort((a, b) => a.startDate.compareTo(b.startDate));
    state = list;
  }
}

/// 여행 목록 StateNotifierProvider
final travelTripListProvider =
    StateNotifierProvider<TravelTripListNotifier, List<TripItem>>((ref) {
  return TravelTripListNotifier();
});

/// 예정 또는 진행 중인 활성 여행 목록
final activeTripsProvider = Provider<List<TripItem>>((ref) {
  final trips = ref.watch(travelTripListProvider);
  final now = DateTime.now();
  return trips.where((t) => !t.isArchived(now)).toList()
    ..sort((a, b) => a.startDate.compareTo(b.startDate));
});

/// 종료일이 지나 자동 보관된 지난 여행 목록 (Archive)
final archivedTripsProvider = Provider<List<TripItem>>((ref) {
  final trips = ref.watch(travelTripListProvider);
  final now = DateTime.now();
  return trips.where((t) => t.isArchived(now)).toList()
    ..sort((a, b) => b.endDate.compareTo(a.endDate));
});

/// 여행 사이사이 계획 Notifier (레거시 호환 유지)
class InterTripPlanNotifier extends StateNotifier<List<InterTripPlan>> {
  InterTripPlanNotifier([List<InterTripPlan>? initial])
      : super(initial ?? getInitialMockInterPlans());

  void addPlan(InterTripPlan plan) {
    final next = [...state, plan]..sort((a, b) => a.date.compareTo(b.date));
    state = next;
  }

  void updatePlan(InterTripPlan plan) {
    final next = [
      for (final p in state)
        if (p.id == plan.id) plan else p,
    ]..sort((a, b) => a.date.compareTo(b.date));
    state = next;
  }

  void togglePlan(String planId) {
    state = [
      for (final p in state)
        if (p.id == planId) p.copyWith(isCompleted: !p.isCompleted) else p,
    ];
  }

  void deletePlan(String planId) {
    state = state.where((p) => p.id != planId).toList();
  }
}

/// 여행 사이사이 계획 StateNotifierProvider
final interTripPlanListProvider =
    StateNotifierProvider<InterTripPlanNotifier, List<InterTripPlan>>((ref) {
  return InterTripPlanNotifier();
});

/// 현재 진행 중이거나 가장 임박한 여행(Next Trip) 계산 Provider
final nextTripProvider = Provider<TripItem?>((ref) {
  final trips = ref.watch(travelTripListProvider);
  if (trips.isEmpty) return null;

  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);

  // 1. 현재 진행 중인 여행 최우선
  for (final trip in trips) {
    if (trip.isOngoing(now)) {
      return trip;
    }
  }

  // 2. 미래 여행 중 가장 임박한 여행
  final upcomingTrips = trips.where((t) {
    final sDate = DateTime(t.startDate.year, t.startDate.month, t.startDate.day);
    return !today.isAfter(sDate);
  }).toList()
    ..sort((a, b) => a.startDate.compareTo(b.startDate));

  if (upcomingTrips.isNotEmpty) {
    return upcomingTrips.first;
  }

  // 3. 미래 여행이 없으면 최근 다녀온 여행
  final sorted = [...trips]..sort((a, b) => b.endDate.compareTo(a.endDate));
  return sorted.first;
});

/// 고유 `categoryId` 인스턴스별 여행 목록 (`.family(categoryId)`)
///
/// - `trip.categoryId == categoryId` 인 여행만 해당 인스턴스에 노출
/// - `trip.categoryId == null` 인 레거시 여행은 1번째 여행 인스턴스에만 노출되고
///   새로 추가된 2번째 이상 여행 카테고리에는 절대 섞이지 않는다.
final travelTripsForCategoryProvider =
    Provider.family<List<TripItem>, String>((ref, categoryId) {
  final all = ref.watch(travelTripListProvider);
  final isPrimaryLegacy = ref.watch(
    isPrimaryLegacyCategoryProvider((
      categoryId: categoryId,
      categoryKey: 'travel',
    )),
  );
  return all.where((t) {
    if (t.categoryId != null && t.categoryId!.isNotEmpty) {
      return t.categoryId == categoryId;
    }
    return isPrimaryLegacy;
  }).toList();
});

final activeTripsForCategoryProvider =
    Provider.family<List<TripItem>, String>((ref, categoryId) {
  final trips = ref.watch(travelTripsForCategoryProvider(categoryId));
  final now = DateTime.now();
  return trips.where((t) => !t.isArchived(now)).toList()
    ..sort((a, b) => a.startDate.compareTo(b.startDate));
});

final archivedTripsForCategoryProvider =
    Provider.family<List<TripItem>, String>((ref, categoryId) {
  final trips = ref.watch(travelTripsForCategoryProvider(categoryId));
  final now = DateTime.now();
  return trips.where((t) => t.isArchived(now)).toList()
    ..sort((a, b) => b.endDate.compareTo(a.endDate));
});
