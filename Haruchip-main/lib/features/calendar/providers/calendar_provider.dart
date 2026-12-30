import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/icons/haruchip_icon_registry.dart';
import '../../../models/calendar/unified_schedule_item.dart';
import '../../categories/data/category_types.dart' as cat_types;
import '../../categories/models/category.dart';
import '../../categories/providers/category_provider.dart';
import '../../group/providers/group_category_provider.dart';
import '../../hobby/providers/hobby_provider.dart';
import '../../plan/providers/plan_provider.dart';
import '../../professional/models/routine_model.dart';
import '../../travel/providers/travel_provider.dart';
import '../../wedding/providers/wedding_extras_provider.dart';
import '../../wedding/providers/wedding_provider.dart';
import '../models/calendar_event.dart';

const Object _unset = Object();

DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// 캘린더 상단 뷰 전환 모드
enum CalendarViewMode { month, week, list }

final calendarViewModeProvider = StateProvider<CalendarViewMode>((ref) => CalendarViewMode.month);

/// 캘린더 카테고리 단일 필터 (하위 호환용, null = '전체')
final calendarCategoryFilterProvider = StateProvider<String?>((ref) => null);

/// 캘린더 카테고리 다중 선택 필터 (빈 Set = '전체' 선택, 비어있지 않으면 선택된 카테고리들만 동시 노출)
final calendarSelectedCategoriesProvider =
    StateProvider<Set<String>>((ref) => const <String>{});

/// 카테고리별 테마 Hex 색상 매핑 (파스텔 톤 통일)
String getCategoryColorHex(String categoryKey) {
  return cat_types.getCategoryColorHex(categoryKey);
}

/// 캘린더 화면에서 사용자가 보고 있는 연/월과 선택한 날짜.
class CalendarSelectionState {
  const CalendarSelectionState({
    required this.focusedMonth,
    this.selectedDate,
  });

  /// 현재 보고 있는 달의 1일 (연/월 내비게이션용).
  final DateTime focusedMonth;

  /// 사용자가 탭한 날짜. 아직 선택 안 했으면 null.
  final DateTime? selectedDate;

  CalendarSelectionState copyWith({
    DateTime? focusedMonth,
    Object? selectedDate = _unset,
  }) {
    return CalendarSelectionState(
      focusedMonth: focusedMonth ?? this.focusedMonth,
      selectedDate: identical(selectedDate, _unset)
          ? this.selectedDate
          : selectedDate as DateTime?,
    );
  }
}

class CalendarSelectionNotifier extends Notifier<CalendarSelectionState> {
  @override
  CalendarSelectionState build() {
    final today = _dateOnly(DateTime.now());
    return CalendarSelectionState(
      focusedMonth: DateTime(today.year, today.month, 1),
      selectedDate: today,
    );
  }

  void selectDate(DateTime date) {
    state = state.copyWith(selectedDate: _dateOnly(date));
  }

  /// 검색 결과 등 특정 날짜의 월과 일자로 즉시 포커스 이동
  void focusDate(DateTime date) {
    final target = _dateOnly(date);
    state = CalendarSelectionState(
      focusedMonth: DateTime(target.year, target.month, 1),
      selectedDate: target,
    );
  }

  void changeMonth(DateTime month) {
    state = state.copyWith(
      focusedMonth: DateTime(month.year, month.month, 1),
      selectedDate: null,
    );
  }

  void goToToday() {
    final today = _dateOnly(DateTime.now());
    state = state.copyWith(
      focusedMonth: DateTime(today.year, today.month, 1),
      selectedDate: today,
    );
  }

  void nextMonth() {
    final m = state.focusedMonth;
    changeMonth(DateTime(m.year, m.month + 1, 1));
  }

  void previousMonth() {
    final m = state.focusedMonth;
    changeMonth(DateTime(m.year, m.month - 1, 1));
  }
}

final calendarSelectionProvider =
    NotifierProvider<CalendarSelectionNotifier, CalendarSelectionState>(
  CalendarSelectionNotifier.new,
);

final selectedMonthProvider = Provider<DateTime>(
  (ref) => ref.watch(calendarSelectionProvider).focusedMonth,
);

final selectedDateProvider = Provider<DateTime?>(
  (ref) => ref.watch(calendarSelectionProvider).selectedDate,
);

/// 단일 표준 일정 원본 프로바이더 (`UnifiedScheduleItem`)
///
/// PlanItem, 여행(Travel), 사이 계획(Inter-Trip), 취미(Hobby), 기본 목업 일정을
/// 단일 `UnifiedScheduleItem` 리스트로 정규화한다.
/// 캘린더 뷰와 D-Day 위젯은 이 프로바이더에서 직접 필요한 데이터를 파생(Projection)한다.
final allUnifiedSchedulesProvider = Provider<List<UnifiedScheduleItem>>((ref) {
  final planItems = ref.watch(planListProvider);
  final allCategories = ref.watch(categoryListProvider);
  final activeCategories = allCategories.where((c) => !c.isDeleted).toList();
  final activeById = <String, Category>{
    for (final c in activeCategories) c.id: c,
  };
  final deletedIds = <String>{
    for (final c in allCategories)
      if (c.isDeleted) c.id,
  };
  final travelTrips = ref.watch(travelTripListProvider);
  final hobbyList = ref.watch(hobbyListProvider);
  final hobbySchedules = ref.watch(hobbyScheduleListProvider);
  final groupList = ref.watch(groupListProvider);
  final groupSchedules = ref.watch(groupScheduleListProvider);

  Category? resolveCategory({
    String? instanceId,
    required String categoryKey,
  }) {
    final trimmedId = instanceId?.trim();
    if (trimmedId != null && trimmedId.isNotEmpty) {
      final exact = activeById[trimmedId];
      if (exact != null) return exact;
      if (deletedIds.contains(trimmedId)) return null;
    }
    for (final c in activeCategories) {
      if (c.categoryKey == categoryKey || c.id == categoryKey) {
        return c;
      }
    }
    return null;
  }

  String safeInlineEmoji(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty ||
        trimmed.startsWith(HaruChipIconRegistry.filePrefix) ||
        HaruChipIconRegistry.isSafeRegistryKey(trimmed) ||
        HaruChipIconRegistry.isAssetKeyAttempt(trimmed)) {
      return '';
    }
    return '$trimmed ';
  }

  final dynamicSchedules = <UnifiedScheduleItem>[];
  for (final item in planItems) {
    final instanceId = item.categoryInstanceId?.trim();
    if (instanceId != null &&
        instanceId.isNotEmpty &&
        deletedIds.contains(instanceId)) {
      // 휴지통에 버려진 카테고리 인스턴스 소속 일정은 캘린더 노출 차단
      continue;
    }
    final matchedCat = resolveCategory(
      instanceId: instanceId,
      categoryKey: item.categoryKey,
    );
    final colorHex = matchedCat?.colorHex ?? getCategoryColorHex(item.categoryKey);
    final fillBg = matchedCat?.fillCalendarLabelBg ?? false;
    final resolvedCategoryId = matchedCat?.id ??
        (instanceId != null && instanceId.isNotEmpty ? instanceId : null);
    dynamicSchedules.add(
      UnifiedScheduleItem.fromPlanItem(
        item,
        labelColorHex: colorHex,
        fillLabelBackground: fillBg,
      ).copyWith(categoryId: resolvedCategoryId),
    );
  }

  final travelSchedules = <UnifiedScheduleItem>[];
  // 메인 전역 캘린더에는 여행 전체 기간(여행명 D-Day) 1건만 연동하고,
  // Day별 세부 일정 및 사이 계획은 여행 탭 내부에서만 조회되도록 차단한다.
  for (final trip in travelTrips) {
    final tripCatId = trip.categoryId?.trim();
    if (tripCatId != null &&
        tripCatId.isNotEmpty &&
        deletedIds.contains(tripCatId)) {
      continue;
    }
    final matchedCat = resolveCategory(
      instanceId: tripCatId,
      categoryKey: 'travel',
    );
    final s = _dateOnly(trip.startDate);
    final e = _dateOnly(trip.endDate);
    final tripColor = matchedCat?.colorHex ?? trip.themeColorHex;
    final tripFillBg = matchedCat?.fillCalendarLabelBg ?? false;
    travelSchedules.add(UnifiedScheduleItem(
      id: 'cal-trip-${trip.id}',
      categoryId: matchedCat?.id ??
          (tripCatId != null && tripCatId.isNotEmpty ? tripCatId : null),
      title: trip.destination,
      startDate: s,
      endDate: e.isBefore(s) ? s : e,
      isAllDay: true,
      labelColorHex: tripColor,
      ddayType: 'countdown',
      categoryKey: 'travel',
      source: 'personal',
      fillLabelBackground: tripFillBg || e.isAfter(s),
    ));
  }

  final hobbyUnified = <UnifiedScheduleItem>[];
  for (final sched in hobbySchedules) {
    final matching = hobbyList.where((h) => h.id == sched.hobbyId);
    final hobby = matching.isNotEmpty ? matching.first : null;
    final hobbyCatId = hobby?.categoryId?.trim();
    if (hobbyCatId != null &&
        hobbyCatId.isNotEmpty &&
        deletedIds.contains(hobbyCatId)) {
      continue;
    }
    final matchedCat = resolveCategory(
      instanceId: hobbyCatId,
      categoryKey: 'hobby',
    );
    final prefix = safeInlineEmoji(hobby?.icon ?? '🎨');
    hobbyUnified.add(UnifiedScheduleItem(
      id: 'cal-hobby-${sched.id}',
      categoryId: matchedCat?.id ??
          (hobbyCatId != null && hobbyCatId.isNotEmpty ? hobbyCatId : null),
      title: '$prefix${sched.title}',
      startDate: sched.date,
      endDate: sched.date,
      isAllDay: !sched.hasTime,
      labelColorHex: matchedCat?.colorHex ?? '#354235',
      ddayType: 'countdown',
      categoryKey: 'hobby',
      source: 'personal',
      fillLabelBackground: matchedCat?.fillCalendarLabelBg ?? false,
    ));
  }

  final groupUnified = <UnifiedScheduleItem>[];
  for (final sched in groupSchedules) {
    final matching = groupList.where((g) => g.id == sched.groupId);
    final group = matching.isNotEmpty ? matching.first : null;
    final groupCatId = group?.categoryId?.trim();
    if (groupCatId != null &&
        groupCatId.isNotEmpty &&
        deletedIds.contains(groupCatId)) {
      continue;
    }
    final matchedCat = resolveCategory(
      instanceId: groupCatId,
      categoryKey: 'group',
    );
    if (matchedCat == null) continue;
    final prefix = safeInlineEmoji(group?.icon ?? '👥');
    groupUnified.add(UnifiedScheduleItem(
      id: 'cal-group-${sched.id}',
      categoryId: matchedCat.id,
      title: '$prefix${sched.title}',
      startDate: sched.dateTime,
      endDate: sched.dateTime,
      isAllDay: false,
      labelColorHex: matchedCat.colorHex,
      ddayType: 'countdown',
      categoryKey: 'group',
      source: 'personal',
      fillLabelBackground: matchedCat.fillCalendarLabelBg,
    ));
  }

  final weddingUnified = <UnifiedScheduleItem>[];
  final existingPlanIds = {for (final p in planItems) p.id};
  for (final cat in activeCategories) {
    if (cat.categoryKey != 'wedding') continue;
    final weddingItems = ref.watch(weddingListByCategoryProvider(cat.id));
    for (final item in weddingItems) {
      if (item.isCompleted || item.targetDate == null) continue;
      if (item.syncedPlanId != null &&
          existingPlanIds.contains(item.syncedPlanId)) {
        // planListProvider에 이미 미러링된 결혼 일정은 중복 노출 방지
        continue;
      }
      final d = _dateOnly(item.targetDate!);
      weddingUnified.add(UnifiedScheduleItem(
        id: 'cal-wedding-${cat.id}-${item.id}',
        categoryId: cat.id,
        title: item.title,
        startDate: d,
        endDate: d,
        isAllDay: true,
        labelColorHex: cat.colorHex,
        ddayType: 'countdown',
        categoryKey: 'wedding',
        source: 'personal',
        fillLabelBackground: cat.fillCalendarLabelBg,
      ));
    }

    // 결혼 준비 상세에서 직접 추가한 청첩장 모임도 캘린더에 양방향 투영
    final extras = ref.watch(weddingExtrasByCategoryProvider(cat.id));
    for (final meeting in extras.meetings) {
      if (meeting.isCompleted || meeting.meetingDate == null) continue;
      final mirrorPlanId = 'plan-wedding-meet-${cat.id}-${meeting.id}';
      if (existingPlanIds.contains(mirrorPlanId)) {
        // 캘린더에서 추가되어 이미 PlanItem 미러가 존재하면 중복 투영 방지
        continue;
      }
      final d = _dateOnly(meeting.meetingDate!);
      weddingUnified.add(UnifiedScheduleItem(
        id: 'cal-wedding-meet-${cat.id}-${meeting.id}',
        categoryId: cat.id,
        title: '💌 ${meeting.title}',
        startDate: d,
        endDate: d,
        isAllDay: true,
        labelColorHex: cat.colorHex,
        ddayType: 'countdown',
        categoryKey: 'wedding',
        source: 'personal',
        fillLabelBackground: cat.fillCalendarLabelBg,
      ));
    }
  }

  // 주간 루틴(category.metadata['routines']) 동적 캘린더 프로젝션:
  // PlanItem에 105건씩 덤프하지 않고 현재 보고 있는 월 ±1개월 범위만 가볍게 투영한다.
  final focusedMonth = ref.watch(selectedMonthProvider);
  final routineWindowStart =
      DateTime(focusedMonth.year, focusedMonth.month - 1, 1);
  final routineWindowEnd =
      DateTime(focusedMonth.year, focusedMonth.month + 2, 0);
  final routineUnified = <UnifiedScheduleItem>[];
  for (final cat in activeCategories) {
    if (cat.categoryKey != 'routine') continue;
    final rawRoutines = cat.metadata?['routines'];
    if (rawRoutines is! List || rawRoutines.isEmpty) continue;
    final routines = <RoutineItem>[];
    for (final raw in rawRoutines) {
      if (raw is Map) {
        try {
          final r = RoutineItem.fromJson(Map<String, dynamic>.from(raw));
          if (!r.isArchived && r.showInCalendar && r.daysOfWeek.isNotEmpty) {
            routines.add(r);
          }
        } catch (_) {}
      }
    }
    if (routines.isEmpty) continue;

    var cursor = routineWindowStart;
    while (!cursor.isAfter(routineWindowEnd)) {
      final wd = cursor.weekday;
      final iso =
          '${cursor.year}-${cursor.month.toString().padLeft(2, '0')}-${cursor.day.toString().padLeft(2, '0')}';
      for (final r in routines) {
        if (!r.daysOfWeek.contains(wd)) continue;
        final startDt = DateTime(
          cursor.year,
          cursor.month,
          cursor.day,
          r.startTime.hour,
          r.startTime.minute,
        );
        final endDt = DateTime(
          cursor.year,
          cursor.month,
          cursor.day,
          r.endTime.hour,
          r.endTime.minute,
        );
        routineUnified.add(UnifiedScheduleItem(
          id: 'cal-routine-${cat.id}-${r.id}-$iso',
          categoryId: cat.id,
          title: r.title,
          startDate: startDt,
          endDate: endDt.isAfter(startDt) ? endDt : startDt,
          isAllDay: false,
          labelColorHex: cat.colorHex,
          ddayType: 'countdown',
          categoryKey: 'routine',
          source: 'personal',
          fillLabelBackground: cat.fillCalendarLabelBg,
        ));
      }
      cursor = cursor.add(const Duration(days: 1));
    }
  }

  return [
    ...dynamicSchedules,
    ...travelSchedules,
    ...hobbyUnified,
    ...groupUnified,
    ...weddingUnified,
    ...routineUnified,
  ];
});

/// 카테고리 필터가 적용된 단일 표준 일정 프로바이더 (`UnifiedScheduleItem`)
///
/// - `calendarSelectedCategoriesProvider`에 고유 `category_id`가 들어오면
///   동일 `categoryKey`를 가진 다른 인스턴스와 완전히 독립적으로 필터링한다.
/// - 레거시 `categoryKey` 문자열 필터와도 하위 호환을 유지한다.
final filteredUnifiedSchedulesProvider = Provider<List<UnifiedScheduleItem>>((ref) {
  final all = ref.watch(allUnifiedSchedulesProvider);
  final legacyFilter = ref.watch(calendarCategoryFilterProvider);
  final selectedCategories = ref.watch(calendarSelectedCategoriesProvider);
  final allCategories = ref.watch(categoryListProvider);
  final activeCategories = allCategories.where((c) => !c.isDeleted).toList();
  final activeById = <String, Category>{
    for (final c in activeCategories) c.id: c,
  };
  final deletedIds = <String>{
    for (final c in allCategories)
      if (c.isDeleted) c.id,
  };

  final effectiveSelected = selectedCategories
      .where((token) => !deletedIds.contains(token))
      .toSet();

  if (effectiveSelected.isNotEmpty) {
    final selectedKeysFromIds = <String>{
      for (final token in effectiveSelected)
        if (activeById[token] != null) activeById[token]!.categoryKey,
    };
    return all.where((e) {
      final cid = e.categoryId;
      if (cid != null && cid.isNotEmpty) {
        if (effectiveSelected.contains(cid)) return true;
        // 동일 타입(categoryKey)의 다른 인스턴스 ID로 필터링 중이면 엄격 분리
        if (selectedKeysFromIds.contains(e.categoryKey)) return false;
      }
      return effectiveSelected.contains(e.categoryKey);
    }).toList();
  }
  if (legacyFilter != null && !deletedIds.contains(legacyFilter)) {
    return all
        .where((e) => e.categoryId == legacyFilter || e.categoryKey == legacyFilter)
        .toList();
  }
  return all;
});

/// 특정 날짜에 해당하는 단일 표준 일정 프로바이더 (`UnifiedScheduleItem`)
final unifiedSchedulesForDateProvider =
    Provider.family<List<UnifiedScheduleItem>, DateTime>((ref, date) {
  final target = _dateOnly(date);
  final all = ref.watch(filteredUnifiedSchedulesProvider);
  return all.where((e) {
    final start = e.startDateOnly;
    final end = e.endDateOnly;
    return !target.isBefore(start) && !target.isAfter(end);
  }).toList();
});

/// 필터 적용 전 전체 캘린더 일정 프로바이더 (`UnifiedScheduleItem` -> `CalendarEvent` 파생)
final allUnfilteredCalendarEventsProvider = Provider<List<CalendarEvent>>((ref) {
  return ref
      .watch(allUnifiedSchedulesProvider)
      .map((item) => item.toCalendarEvent())
      .toList();
});

/// 필터 적용 캘린더 일정 프로바이더 (`UnifiedScheduleItem` -> `CalendarEvent` 파생)
final allCalendarEventsProvider = Provider<List<CalendarEvent>>((ref) {
  return ref
      .watch(filteredUnifiedSchedulesProvider)
      .map((item) => item.toCalendarEvent())
      .toList();
});

/// 주어진 날짜의 CalendarEvent 목록 (`unifiedSchedulesForDateProvider`에서 직접 파생)
final eventsForDateProvider =
    Provider.family<List<CalendarEvent>, DateTime>((ref, date) {
  return ref
      .watch(unifiedSchedulesForDateProvider(date))
      .map((item) => item.toCalendarEvent())
      .toList();
});
