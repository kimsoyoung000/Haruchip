import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/compact_id.dart';
import '../../categories/logic/category_entry_mirrors.dart';
import '../../categories/logic/repeat_rule.dart';
import '../../categories/models/baby_profile.dart';
import '../../categories/models/birthday_profile.dart';
import '../../categories/models/category.dart';
import '../../categories/models/exam_model.dart';
import '../../categories/models/fandom_profile.dart';
import '../../categories/providers/category_provider.dart';
import '../../friends/providers/friend_system_provider.dart';
import '../../group/models/group_category_item.dart';
import '../../group/providers/group_category_provider.dart';
import '../../hobby/models/hobby_item.dart';
import '../../hobby/providers/hobby_provider.dart';
import '../../military/models/military_service.dart';
import '../../military/providers/military_provider.dart';
import '../../plan/models/plan_item.dart';
import '../../plan/providers/plan_provider.dart';
import '../../professional/models/goal_model.dart';
import '../../professional/models/routine_model.dart';
import '../../shared/widgets/add_event_bottom_sheet.dart'
    show generateRecurringDates;
import '../../travel/models/trip_item.dart';
import '../../travel/providers/travel_provider.dart';
import '../../wedding/models/wedding_extras_models.dart';
import '../../wedding/models/wedding_item.dart';
import '../../wedding/providers/wedding_extras_provider.dart';
import '../../wedding/providers/wedding_provider.dart';

/// `WidgetRef`와 `ProviderContainer` 모두에서 동일하게 라우터를 실행하기 위한
/// 경량 프로바이더 리더 어댑터.
class CalendarRouterReader {
  const CalendarRouterReader(this._read);

  final T Function<T>(ProviderListenable<T> provider) _read;

  factory CalendarRouterReader.fromWidgetRef(WidgetRef ref) =>
      CalendarRouterReader(ref.read);

  factory CalendarRouterReader.fromContainer(ProviderContainer container) =>
      CalendarRouterReader(container.read);

  T read<T>(ProviderListenable<T> provider) => _read<T>(provider);
}

/// 저장 전 사용자에게 확인을 요청할 수 있는 스마트 프롬프트 유형.
enum CalendarRoutePromptKind {
  /// 루틴 카테고리에서 주간 반복 외(단발·매월·매년 등)를 선택했을 때
  routineNonWeekly,

  /// 시험 카테고리에서 기존 등록 시험과 제목/키워드가 매칭되었을 때
  examKeywordMatch,

  /// 결혼 준비 카테고리에서 기존 준비 항목과 제목/키워드가 매칭되었을 때
  weddingKeywordMatch,

  /// 군대 카테고리에서 휴가·외박·외출 키워드가 감지되었을 때
  militaryLeaveKeyword,

  /// 아기 카테고리에서 기존 예방접종·영유아검진 항목과 매칭되었을 때
  babyHealthKeywordMatch,
}

/// 저장 직전 UI가 표시할 선택 확인 프롬프트 명세.
@immutable
class CalendarRoutePrompt {
  const CalendarRoutePrompt({
    required this.kind,
    required this.title,
    required this.message,
    required this.primaryLabel,
    required this.secondaryLabel,
    this.matchedTargetId,
    this.matchedTitle,
    this.inferredLeaveType,
  });

  final CalendarRoutePromptKind kind;
  final String title;
  final String message;
  final String primaryLabel;
  final String secondaryLabel;
  final String? matchedTargetId;
  final String? matchedTitle;
  final MilitaryLeaveType? inferredLeaveType;
}

/// 시험/자격증 캘린더 2차 선택에서 고르는 세부 일정 유형.
enum ExamCalendarStageChoice {
  application('원서접수', ExamStageType.application),
  writtenTest('필기', ExamStageType.writtenTest),
  practicalTest('실기', ExamStageType.practicalTest),
  finalResult('합격발표', ExamStageType.finalResult),
  other('기타', null);

  const ExamCalendarStageChoice(this.labelKo, this.stageType);

  final String labelKo;
  final ExamStageType? stageType;
}

/// 결혼 준비 캘린더 2차 선택('[항목 찾기 또는 추가]') 모드.
enum WeddingCalendarTargetMode {
  /// 기존 준비 항목에 날짜 연결/업데이트
  existingItem,

  /// 청첩장 모임(청모) 섹션에 등록
  invitationMeeting,

  /// 새 준비 항목으로 직접 추가
  newItem,
}

/// 캘린더/모임 일정 입력 폼에서 라우터로 전달하는 정규화 초안.
@immutable
class CalendarEventDraft {
  const CalendarEventDraft({
    required this.title,
    required this.category,
    required this.startDate,
    this.endDate,
    this.startTime,
    this.endTime,
    this.isAllDay = false,
    this.displayMode = DdayDisplayMode.dday,
    this.repeatConfig = RepeatConfig.none,
    this.repeatEndDate,
    this.reminder = EventReminder.none,
    this.calendarSync = const CalendarSyncFlags(haruchip: true),
    this.roomLinks = const [],
    this.sourceRoomId,
    this.ownerUserId,
    this.photoUrl,
    this.petTargetId,
    this.selectedHobbyId,
    this.selectedGoalType,
    this.selectedTripId,
    this.createNewTrip = false,
    this.travelCompanionUids = const [],
    this.travelCompanionNames = const [],
    this.selectedExamId,
    this.selectedExamStageChoice,
    this.createTemporaryExam = false,
    this.weddingTargetMode,
    this.selectedWeddingItemId,
    this.matchedTargetId,
    this.updateExistingMatch = false,
    this.rerouteToPlanCategory,
    this.registerMilitaryAsLeave,
  });

  final String title;
  final Category category;
  final DateTime startDate;
  final DateTime? endDate;
  final TimeOfDay? startTime;
  final TimeOfDay? endTime;
  final bool isAllDay;
  final DdayDisplayMode displayMode;
  final RepeatConfig repeatConfig;
  final DateTime? repeatEndDate;
  final EventReminder reminder;
  final CalendarSyncFlags calendarSync;
  final List<String> roomLinks;

  /// 모임(Room) 캘린더에서 일정을 등록한 경우 출처 모임방 고유 ID (`category.id`와 분리 보관)
  final String? sourceRoomId;

  /// 작성/소유 주체 사용자 ID (`userId`별 공유/보관 상태 격리용)
  final String? ownerUserId;
  final String? photoUrl;

  /// 반려동물 다중 프로필 대상 ID
  final String? petTargetId;

  /// 취미 2차 하위 선택 ID
  final String? selectedHobbyId;

  /// 목표 2차 하위 유형 (`yearly` / `monthly` / `bucket`)
  final GoalType? selectedGoalType;

  /// 여행 2차 하위 선택 Trip ID (`null`이면 자동 매칭 또는 새 여행 생성)
  final String? selectedTripId;

  /// 여행 카테고리에서 명시적으로 '새 여행 만들기'를 선택한 경우
  final bool createNewTrip;

  /// 새 여행 생성 시 함께 지정된 동행인 UID 목록
  final List<String> travelCompanionUids;

  /// 새 여행 생성 시 함께 지정된 동행인 이름 스냅샷 목록
  final List<String> travelCompanionNames;

  /// 시험 2차 하위 선택: 기존 시험 ID (`null`이면 신규/임시 또는 키워드 매칭)
  final String? selectedExamId;

  /// 시험 2차 하위 선택: 세부 일정 유형 (원서접수/필기/실기/합격발표/기타)
  final ExamCalendarStageChoice? selectedExamStageChoice;

  /// 시험 2차 하위 선택: '+ 새 시험 생성 / 임시로 넣기' 선택 시 `[임시]` 배지 생성
  final bool createTemporaryExam;

  /// 결혼 준비 2차 선택('[항목 찾기 또는 추가]') 모드
  final WeddingCalendarTargetMode? weddingTargetMode;

  /// 결혼 준비 2차 선택에서 고른 기존 준비 항목 ID
  final String? selectedWeddingItemId;

  /// 키워드 매칭으로 기존 항목을 업데이트할 대상 ID
  final String? matchedTargetId;

  /// true면 매칭된 기존 항목의 날짜를 업데이트, false면 신규 등록
  final bool updateExistingMatch;

  /// 루틴 비-주간 프롬프트에서 '일정 / 약속으로 등록'을 선택한 경우 대체 카테고리
  final Category? rerouteToPlanCategory;

  /// 군대 휴가·출타 프롬프트 응답 (null이면 키워드 기반 자동 판별)
  final bool? registerMilitaryAsLeave;

  CalendarEventDraft copyWith({
    String? title,
    Category? category,
    DateTime? startDate,
    DateTime? endDate,
    TimeOfDay? startTime,
    TimeOfDay? endTime,
    bool? isAllDay,
    DdayDisplayMode? displayMode,
    RepeatConfig? repeatConfig,
    DateTime? repeatEndDate,
    EventReminder? reminder,
    CalendarSyncFlags? calendarSync,
    List<String>? roomLinks,
    String? sourceRoomId,
    String? ownerUserId,
    String? photoUrl,
    String? petTargetId,
    String? selectedHobbyId,
    GoalType? selectedGoalType,
    String? selectedTripId,
    bool? createNewTrip,
    List<String>? travelCompanionUids,
    List<String>? travelCompanionNames,
    String? selectedExamId,
    ExamCalendarStageChoice? selectedExamStageChoice,
    bool? createTemporaryExam,
    WeddingCalendarTargetMode? weddingTargetMode,
    String? selectedWeddingItemId,
    String? matchedTargetId,
    bool? updateExistingMatch,
    Category? rerouteToPlanCategory,
    bool? registerMilitaryAsLeave,
  }) {
    return CalendarEventDraft(
      title: title ?? this.title,
      category: category ?? this.category,
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
      startTime: startTime ?? this.startTime,
      endTime: endTime ?? this.endTime,
      isAllDay: isAllDay ?? this.isAllDay,
      displayMode: displayMode ?? this.displayMode,
      repeatConfig: repeatConfig ?? this.repeatConfig,
      repeatEndDate: repeatEndDate ?? this.repeatEndDate,
      reminder: reminder ?? this.reminder,
      calendarSync: calendarSync ?? this.calendarSync,
      roomLinks: roomLinks ?? this.roomLinks,
      sourceRoomId: sourceRoomId ?? this.sourceRoomId,
      ownerUserId: ownerUserId ?? this.ownerUserId,
      photoUrl: photoUrl ?? this.photoUrl,
      petTargetId: petTargetId ?? this.petTargetId,
      selectedHobbyId: selectedHobbyId ?? this.selectedHobbyId,
      selectedGoalType: selectedGoalType ?? this.selectedGoalType,
      selectedTripId: selectedTripId ?? this.selectedTripId,
      createNewTrip: createNewTrip ?? this.createNewTrip,
      travelCompanionUids: travelCompanionUids ?? this.travelCompanionUids,
      travelCompanionNames: travelCompanionNames ?? this.travelCompanionNames,
      selectedExamId: selectedExamId ?? this.selectedExamId,
      selectedExamStageChoice:
          selectedExamStageChoice ?? this.selectedExamStageChoice,
      createTemporaryExam: createTemporaryExam ?? this.createTemporaryExam,
      weddingTargetMode: weddingTargetMode ?? this.weddingTargetMode,
      selectedWeddingItemId:
          selectedWeddingItemId ?? this.selectedWeddingItemId,
      matchedTargetId: matchedTargetId ?? this.matchedTargetId,
      updateExistingMatch: updateExistingMatch ?? this.updateExistingMatch,
      rerouteToPlanCategory:
          rerouteToPlanCategory ?? this.rerouteToPlanCategory,
      registerMilitaryAsLeave:
          registerMilitaryAsLeave ?? this.registerMilitaryAsLeave,
    );
  }
}

/// 라우팅 저장 결과 요약.
@immutable
class CalendarRouteResult {
  const CalendarRouteResult({
    required this.handlerKey,
    required this.targetCategoryId,
    required this.primaryId,
    required this.summaryMessage,
    this.updatedExisting = false,
    this.createdPlanItems = const [],
  });

  final String handlerKey;
  final String targetCategoryId;
  final String primaryId;
  final String summaryMessage;
  final bool updatedExisting;
  final List<PlanItem> createdPlanItems;
}

/// 카테고리별 캘린더 → 도메인 어댑터 인터페이스.
/// 추후 새 카테고리 타입을 추가할 때 이 인터페이스를 구현한 핸들러 1개만
/// [CalendarToCategoryRouter.registerHandler]에 등록하면 자동 호환된다.
abstract class CalendarCategoryHandler {
  const CalendarCategoryHandler();

  String get categoryKey;

  /// 저장 전 사용자 확인이 필요한 경우 [CalendarRoutePrompt]를 반환한다.
  CalendarRoutePrompt? inspectBeforeSave(
    CalendarRouterReader reader,
    CalendarEventDraft draft,
  ) =>
      null;

  /// 해당 카테고리 고유의 데이터 저장소(Provider / metadata)에 직접 등록한다.
  CalendarRouteResult save(
    CalendarRouterReader reader,
    CalendarEventDraft draft,
  );
}

DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

String _newId(String prefix) {
  // prefix에 기존 catId 등 긴 문자열이 섞여 들어와도 첫 토큰만 사용해
  // 항상 32자 이하 순수 ASCII(영문·숫자·`-`) 랜덤 ID를 발급한다.
  final head = prefix.split('-').first;
  return generateCompactId(head.isEmpty ? 'id' : head);
}

String _formatTimeOfDay(TimeOfDay t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

TimeOfDay _ensureEndAfterStart(TimeOfDay start, TimeOfDay? candidate) {
  final startMins = start.hour * 60 + start.minute;
  if (candidate != null) {
    final endMins = candidate.hour * 60 + candidate.minute;
    if (endMins > startMins) return candidate;
  }
  final nextMins = (startMins + 60).clamp(0, 23 * 60 + 59);
  return TimeOfDay(hour: nextMins ~/ 60, minute: nextMins % 60);
}

String _normalizeToken(String raw) =>
    raw.trim().toLowerCase().replaceAll(RegExp(r'\s+'), '');

/// 최신 카테고리 객체 조회 (`category_id` 엄격 일치).
Category _resolveLiveCategory(CalendarRouterReader reader, Category fallback) {
  final cats = reader.read(categoryListProvider);
  for (final c in cats) {
    if (c.id == fallback.id && !c.isDeleted) return c;
  }
  return fallback;
}

/// `PlanItem` 기반 표준 저장 헬퍼 (반복 포함, `categoryInstanceId` 엄격 유지).
List<PlanItem> _saveAsPlanItems(
  CalendarRouterReader reader,
  CalendarEventDraft draft, {
  String? overrideCategoryKey,
  String? overrideCategoryInstanceId,
  DdayDisplayMode? overrideDisplayMode,
  RepeatConfig? overrideRepeatConfig,
  String idPrefix = 'plan-cal',
}) {
  final effectiveKey = overrideCategoryKey ?? draft.category.categoryKey;
  final effectiveInstanceId = overrideCategoryInstanceId ?? draft.category.id;
  final effectiveDisplayMode = overrideDisplayMode ?? draft.displayMode;
  final effectiveRepeat = overrideRepeatConfig ?? draft.repeatConfig;
  final startDay = _dateOnly(draft.startDate);
  final endDay = draft.endDate != null ? _dateOnly(draft.endDate!) : null;
  final spanDays = endDay != null && endDay.isAfter(startDay)
      ? endDay.difference(startDay).inDays
      : 0;

  final items = <PlanItem>[];

  if (effectiveRepeat.type != RepeatType.none) {
    final dates = generateRecurringDates(
      startDate: startDay,
      repeatConfig: effectiveRepeat,
      repeatEndDate: draft.repeatEndDate,
    );
    for (int i = 0; i < dates.length; i++) {
      final d = dates[i];
      items.add(
        PlanItem(
          id: _newId(idPrefix),
          categoryKey: effectiveKey,
          categoryInstanceId: effectiveInstanceId,
          photoUrl: draft.photoUrl,
          title: draft.title.trim(),
          date: d,
          displayMode: effectiveDisplayMode,
          repeatConfig: effectiveRepeat,
          reminder: draft.reminder,
          calendarSync: draft.calendarSync,
          deadlineTime: draft.isAllDay ? null : draft.startTime,
          endDate: spanDays > 0 ? d.add(Duration(days: spanDays)) : endDay,
          endDeadlineTime: draft.isAllDay ? null : draft.endTime,
          isAllDay: draft.isAllDay,
          roomLinks: draft.roomLinks,
        ),
      );
    }
    reader.read(planListProvider.notifier).addItems(items);
  } else {
    final item = PlanItem(
      id: _newId(idPrefix),
      categoryKey: effectiveKey,
      categoryInstanceId: effectiveInstanceId,
      photoUrl: draft.photoUrl,
      title: draft.title.trim(),
      date: startDay,
      displayMode: effectiveDisplayMode,
      repeatConfig: effectiveRepeat,
      reminder: draft.reminder,
      calendarSync: draft.calendarSync,
      deadlineTime: draft.isAllDay ? null : draft.startTime,
      endDate: endDay,
      endDeadlineTime: draft.isAllDay ? null : draft.endTime,
      isAllDay: draft.isAllDay,
      roomLinks: draft.roomLinks,
    );
    reader.read(planListProvider.notifier).addItem(item);
    items.add(item);
  }

  return items;
}

// ============================================================================
// 1. 루틴 / 주간 계획표 (`routine`)
// ============================================================================

class RoutineCalendarHandler extends CalendarCategoryHandler {
  const RoutineCalendarHandler();

  @override
  String get categoryKey => 'routine';

  @override
  CalendarRoutePrompt? inspectBeforeSave(
    CalendarRouterReader reader,
    CalendarEventDraft draft,
  ) {
    if (draft.repeatConfig.type != RepeatType.weekly) {
      return const CalendarRoutePrompt(
        kind: CalendarRoutePromptKind.routineNonWeekly,
        title: '루틴은 주간 반복으로 등록돼요',
        message:
            '단발성 일정은 \'일정 / 약속\' 카테고리로 등록하시겠어요?\n아니면 선택한 요일의 주간 반복 루틴으로 시간표에 넣을까요?',
        primaryLabel: '주간 반복 루틴으로 등록',
        secondaryLabel: '일정 / 약속으로 등록',
      );
    }
    return null;
  }

  @override
  CalendarRouteResult save(
    CalendarRouterReader reader,
    CalendarEventDraft draft,
  ) {
    // 사용자가 '일정 / 약속으로 등록'을 선택한 경우
    if (draft.rerouteToPlanCategory != null) {
      return const PlanCalendarHandler().save(
        reader,
        draft.copyWith(category: draft.rerouteToPlanCategory),
      );
    }

    final liveCat = _resolveLiveCategory(reader, draft.category);
    final meta = Map<String, dynamic>.from(liveCat.metadata ?? const {});
    final rawList = (meta['routines'] as List<dynamic>?) ?? const [];
    final routines = <RoutineItem>[];
    for (final raw in rawList) {
      if (raw is Map) {
        try {
          routines.add(RoutineItem.fromJson(Map<String, dynamic>.from(raw)));
        } catch (_) {}
      }
    }

    final weekdays = draft.repeatConfig.weekdays
        .where((w) => w >= 1 && w <= 7)
        .toSet();
    final effectiveDays =
        weekdays.isEmpty ? <int>{draft.startDate.weekday} : weekdays;

    final startTime = draft.isAllDay
        ? const TimeOfDay(hour: 9, minute: 0)
        : (draft.startTime ?? const TimeOfDay(hour: 9, minute: 0));
    final endTime = _ensureEndAfterStart(startTime, draft.endTime);

    final routine = RoutineItem(
      id: _newId('routine-${liveCat.id}'),
      title: draft.title.trim(),
      daysOfWeek: effectiveDays,
      startTime: startTime,
      endTime: endTime,
      colorHex: liveCat.colorHex,
      isArchived: false,
      showInCalendar: true,
      syncGoogle: draft.calendarSync.google,
      syncNaver: draft.calendarSync.naver,
      roomLinks: draft.roomLinks,
    );

    routines.add(routine);
    meta['routines'] = routines.map((r) => r.toJson()).toList();
    reader
        .read(categoryListProvider.notifier)
        .updateCategory(liveCat.copyWith(metadata: meta));

    // 루틴은 PlanItem 105건 덤프를 절대 생성하지 않는다.
    // 캘린더 표시는 `allUnifiedSchedulesProvider`의 주간 프로젝션으로 처리한다.
    return CalendarRouteResult(
      handlerKey: categoryKey,
      targetCategoryId: liveCat.id,
      primaryId: routine.id,
      summaryMessage: '주간 시간표에 루틴으로 등록되었어요.',
      createdPlanItems: const [],
    );
  }
}

// ============================================================================
// 2. 생일 (`birthday`)
// ============================================================================

class BirthdayCalendarHandler extends CalendarCategoryHandler {
  const BirthdayCalendarHandler();

  @override
  String get categoryKey => 'birthday';

  @override
  CalendarRouteResult save(
    CalendarRouterReader reader,
    CalendarEventDraft draft,
  ) {
    final liveCat = _resolveLiveCategory(reader, draft.category);
    final meta = Map<String, dynamic>.from(liveCat.metadata ?? const {});
    final rawFriends = (meta['friends'] as List<dynamic>?) ?? const [];
    final friends = <BirthdayProfile>[];
    for (final raw in rawFriends) {
      if (raw is Map) {
        try {
          friends.add(BirthdayProfile.fromJson(Map<String, dynamic>.from(raw)));
        } catch (_) {}
      }
    }

    // 캘린더에서 입력한 제목(예: '엄마 생일', '지민이 생일') 그대로 생일 카드에 생성
    // 양력(isLunar: false), 이모지(🎂) 등 기본값으로 먼저 생성하고 카드에서 언제든 수정 가능
    final displayName = draft.title.trim();
    final birthDate = _dateOnly(draft.startDate);
    final profile = BirthdayProfile(
      id: _newId('bday-${liveCat.id}'),
      name: displayName,
      birthDate: birthDate,
      hasYear: true,
      isLunar: false,
      avatarType: BirthdayAvatarType.emoji,
      emoji: '🎂',
      syncGoogle: draft.calendarSync.google,
      syncNaver: draft.calendarSync.naver,
      roomLinks: draft.roomLinks,
    );

    friends.add(profile);
    meta['friends'] = friends.map((f) => f.toJson()).toList();
    meta['isInitialized'] = true;
    reader
        .read(categoryListProvider.notifier)
        .updateCategory(liveCat.copyWith(metadata: meta));

    // 캘린더·대시보드 동기화용 단일 미러 PlanItem (매년 반복 D-Day 1건)
    final mirror = birthdayMirror(profile, liveCat.id).copyWith(
      repeatConfig: RepeatConfig.yearlyDefault,
      reminder: draft.reminder,
      calendarSync: draft.calendarSync,
      roomLinks: draft.roomLinks,
    );
    reader.read(planListProvider.notifier).addItem(mirror);

    return CalendarRouteResult(
      handlerKey: categoryKey,
      targetCategoryId: liveCat.id,
      primaryId: profile.id,
      summaryMessage: '\'${profile.name}\'이(가) 생일 카드에 등록되었어요.',
      createdPlanItems: [mirror],
    );
  }
}

// ============================================================================
// 3. 여행 (`travel`)
// ============================================================================

class TravelCalendarHandler extends CalendarCategoryHandler {
  const TravelCalendarHandler();

  @override
  String get categoryKey => 'travel';

  /// 해당 여행 카테고리에 속한 여행 중 [targetDate]가 기간에 포함되거나
  /// 가장 가까운 진행/예정 여행을 찾는다.
  static TripItem? findMatchingTrip(
    List<TripItem> categoryTrips, {
    required DateTime startDate,
    DateTime? endDate,
    String? selectedTripId,
  }) {
    if (categoryTrips.isEmpty) return null;
    if (selectedTripId != null && selectedTripId.isNotEmpty) {
      for (final trip in categoryTrips) {
        if (trip.id == selectedTripId) return trip;
      }
    }
    final s = _dateOnly(startDate);
    final e = endDate != null ? _dateOnly(endDate) : s;
    final isMultiDay = e.isAfter(s);

    // 1순위: 시작일이 기존 여행 기간 [trip.startDate .. trip.endDate] 안에 포함되는 여행
    for (final trip in categoryTrips) {
      final ts = _dateOnly(trip.startDate);
      final te = _dateOnly(trip.endDate);
      if (!s.isBefore(ts) && !s.isAfter(te)) {
        return trip;
      }
    }

    // 다일(2일 이상) 기간 일정이 기존 여행 기간 밖이면 새 여행으로 생성하도록 null 반환
    if (isMultiDay) return null;

    // 2순위: 단일 일정이면 진행/예정 중인 가장 가까운 여행에 배치
    final upcoming = categoryTrips.where((t) => !t.isArchived()).toList()
      ..sort((a, b) => a.startDate.compareTo(b.startDate));
    if (upcoming.isNotEmpty) return upcoming.first;
    return null;
  }

  @override
  CalendarRouteResult save(
    CalendarRouterReader reader,
    CalendarEventDraft draft,
  ) {
    final liveCat = _resolveLiveCategory(reader, draft.category);
    final categoryTrips =
        reader.read(travelTripsForCategoryProvider(liveCat.id));
    final startDay = _dateOnly(draft.startDate);
    final endDay = draft.endDate != null && _dateOnly(draft.endDate!).isAfter(startDay)
        ? _dateOnly(draft.endDate!)
        : startDay;

    final targetTrip = draft.createNewTrip
        ? null
        : findMatchingTrip(
            categoryTrips,
            startDate: startDay,
            endDate: endDay,
            selectedTripId: draft.selectedTripId,
          );

    if (targetTrip != null) {
      final tripStart = _dateOnly(targetTrip.startDate);
      final rawDayNum = startDay.difference(tripStart).inDays + 1;
      final clampedDayNum = rawDayNum.clamp(1, targetTrip.durationInDays);
      final formattedTime = draft.isAllDay || draft.startTime == null
          ? null
          : _formatTimeOfDay(draft.startTime!);
      final effectiveLinkedRoomId = draft.sourceRoomId ??
          (draft.roomLinks.isNotEmpty ? draft.roomLinks.first : targetTrip.linkedRoomId);
      final schedItem = DayScheduleItem(
        id: _newId('trip-day-${liveCat.id}'),
        dayNumber: clampedDayNum,
        date: startDay,
        time: formattedTime,
        title: draft.title.trim(),
        ownerUserId: draft.ownerUserId,
        linkedRoomId: effectiveLinkedRoomId,
        detachedFromShared: false,
      );
      reader
          .read(travelTripListProvider.notifier)
          .addDaySchedule(targetTrip.id, schedItem);

      // 여행 동행인(또는 연결된 파트너)에게 해당 여행 캘린더 일정 자동 공유
      reader.read(friendSystemProvider.notifier).syncSharedCalendarEvent(
            eventId: 'travel-day-${liveCat.id}-${schedItem.id}',
            categoryKey: 'travel',
            categoryId: liveCat.id,
            title: '${targetTrip.destination} · ${schedItem.title}',
            startDate: startDay,
            sourceType: 'travel_day_schedule',
            isAllDay: formattedTime == null,
            time: formattedTime,
            targetUids: targetTrip.companionUserIds,
            targetNames: targetTrip.companionNames,
            explicitRoomId:
                effectiveLinkedRoomId ?? 'travel_${liveCat.id}_${targetTrip.id}',
          );

      return CalendarRouteResult(
        handlerKey: categoryKey,
        targetCategoryId: liveCat.id,
        primaryId: schedItem.id,
        updatedExisting: true,
        summaryMessage:
            '\'${targetTrip.destination}\' Day $clampedDayNum 일정에 추가되었어요.',
      );
    }

    final effectiveNewTripRoomId = draft.sourceRoomId ??
        (draft.roomLinks.isNotEmpty ? draft.roomLinks.first : null);
    final newTrip = TripItem(
      id: _newId('trip-${liveCat.id}'),
      categoryId: liveCat.id,
      destination: draft.title.trim(),
      emoji: liveCat.emoji,
      startDate: startDay,
      endDate: endDay,
      themeColorHex: liveCat.colorHex,
      companionUserIds: draft.travelCompanionUids,
      companionNames: draft.travelCompanionNames,
      ownerUserId: draft.ownerUserId,
      isSharedOwner: true,
      linkedRoomId: effectiveNewTripRoomId,
      detachedFromShared: false,
    );
    reader.read(travelTripListProvider.notifier).addTrip(newTrip);

    // 동행인(또는 연결된 파트너)과 새 여행 일정 자동 공유
    reader.read(friendSystemProvider.notifier).syncSharedCalendarEvent(
          eventId: 'travel-trip-${newTrip.id}',
          categoryKey: 'travel',
          categoryId: liveCat.id,
          title: newTrip.destination,
          startDate: startDay,
          endDate: endDay,
          sourceType: 'travel_trip',
          isAllDay: true,
          targetUids: newTrip.companionUserIds,
          targetNames: newTrip.companionNames,
          explicitRoomId:
              effectiveNewTripRoomId ?? 'travel_${liveCat.id}_${newTrip.id}',
        );

    return CalendarRouteResult(
      handlerKey: categoryKey,
      targetCategoryId: liveCat.id,
      primaryId: newTrip.id,
      summaryMessage: '새 여행 \'${newTrip.destination}\'(으)로 등록되었어요.',
    );
  }
}

// ============================================================================
// 4. 시험 / 자격증 (`exam`)
// ============================================================================

class ExamCalendarHandler extends CalendarCategoryHandler {
  const ExamCalendarHandler();

  @override
  String get categoryKey => 'exam';

  /// 해당 `category_id`에 등록된 시험 목록 반환 (`AddEventBottomSheet` 2차 선택과 공용).
  static List<ExamProfile> examsForCategory(Category cat) {
    final raw = (cat.metadata?['exams'] as List<dynamic>?) ?? const [];
    final exams = <ExamProfile>[];
    for (final item in raw) {
      if (item is Map) {
        try {
          exams.add(ExamProfile.fromJson(Map<String, dynamic>.from(item)));
        } catch (_) {}
      }
    }
    return exams;
  }

  static List<ExamProfile> _parseExams(Category cat) => examsForCategory(cat);

  static ExamStageType _inferStageType(String title) {
    final lower = title.toLowerCase();
    if (lower.contains('원서') || lower.contains('접수')) {
      return ExamStageType.application;
    }
    if (lower.contains('실기') || lower.contains('면접')) {
      return ExamStageType.practicalTest;
    }
    if (lower.contains('최종') && lower.contains('발표')) {
      return ExamStageType.finalResult;
    }
    if (lower.contains('발표') || lower.contains('성적')) {
      return ExamStageType.writtenResult;
    }
    return ExamStageType.writtenTest;
  }

  static ExamType _inferExamType(String title) {
    if (title.contains('중간')) return ExamType.midterm;
    if (title.contains('기말')) return ExamType.finalExam;
    return ExamType.qualification;
  }

  static ExamProfile? findMatchingExam(
    List<ExamProfile> exams,
    String rawTitle,
  ) {
    final query = _normalizeToken(rawTitle);
    if (query.isEmpty) return null;

    for (final exam in exams) {
      final normTitle = _normalizeToken(exam.title);
      final normClean = _normalizeToken(exam.cleanTitle);
      if (normTitle.isNotEmpty &&
          (query.contains(normTitle) || normTitle.contains(query))) {
        return exam;
      }
      if (normClean.length >= 2 &&
          (query.contains(normClean) || normClean.contains(query))) {
        return exam;
      }
      if (exam.type == ExamType.midterm && query.contains('중간')) {
        return exam;
      }
      if (exam.type == ExamType.finalExam && query.contains('기말')) {
        return exam;
      }
      // 공통 핵심 키워드 토큰 매칭 (2글자 이상 단어 교집합)
      final titleTokens = rawTitle
          .trim()
          .split(RegExp(r'[\s\(\)\[\]\-_/]+'))
          .where((t) => t.length >= 2)
          .map(_normalizeToken);
      for (final tok in titleTokens) {
        if (tok == '시험' || tok == '필기' || tok == '실기' || tok == '접수') {
          continue;
        }
        if (normTitle.contains(tok) || normClean.contains(tok)) {
          return exam;
        }
      }
    }
    return null;
  }

  @override
  CalendarRoutePrompt? inspectBeforeSave(
    CalendarRouterReader reader,
    CalendarEventDraft draft,
  ) {
    // 2차 선택 UI에서 이미 대상 시험 또는 '[임시] 새 시험 생성'을 명시한 경우 중복 팝업 생략
    if ((draft.selectedExamId != null && draft.selectedExamId!.isNotEmpty) ||
        draft.createTemporaryExam) {
      return null;
    }

    final liveCat = _resolveLiveCategory(reader, draft.category);
    final exams = _parseExams(liveCat);
    final matched = findMatchingExam(exams, draft.title);
    if (matched == null) return null;

    return CalendarRoutePrompt(
      kind: CalendarRoutePromptKind.examKeywordMatch,
      title: '기존 시험 일정 업데이트',
      message: '기존 \'${matched.title}\'의 날짜를 이 날짜로 변경할까요?',
      primaryLabel: '기존 시험 날짜 변경',
      secondaryLabel: '새 시험으로 등록',
      matchedTargetId: matched.id,
      matchedTitle: matched.title,
    );
  }

  void _syncExamMirrors(
    CalendarRouterReader reader,
    ExamProfile exam,
    String categoryId, {
    ExamProfile? previousExam,
  }) {
    final planNotifier = reader.read(planListProvider.notifier);
    if (previousExam != null) {
      for (final s in previousExam.stages) {
        planNotifier.removeItem('exam-plan-${s.id}');
      }
      for (final sub in previousExam.subjects) {
        planNotifier.removeItem('exam-plan-${sub.id}');
      }
    }
    final mirrors = examMirrors(exam, categoryId);
    if (mirrors.isNotEmpty) {
      planNotifier.addItems(mirrors);
    }
  }

  @override
  CalendarRouteResult save(
    CalendarRouterReader reader,
    CalendarEventDraft draft,
  ) {
    final liveCat = _resolveLiveCategory(reader, draft.category);
    final meta = Map<String, dynamic>.from(liveCat.metadata ?? const {});
    final exams = _parseExams(liveCat);
    final startDay = _dateOnly(draft.startDate);
    final endDay = draft.endDate != null && _dateOnly(draft.endDate!).isAfter(startDay)
        ? _dateOnly(draft.endDate!)
        : null;
    final timeStr = draft.isAllDay || draft.startTime == null
        ? null
        : _formatTimeOfDay(draft.startTime!);

    // 1) 2차 선택 UI에서 기존 시험 명시 선택 or 키워드 매칭 업데이트 승인
    ExamProfile? matched;
    if (!draft.createTemporaryExam &&
        draft.selectedExamId != null &&
        draft.selectedExamId!.isNotEmpty) {
      for (final e in exams) {
        if (e.id == draft.selectedExamId) {
          matched = e;
          break;
        }
      }
    } else if (!draft.createTemporaryExam && draft.updateExistingMatch) {
      if (draft.matchedTargetId != null) {
        for (final e in exams) {
          if (e.id == draft.matchedTargetId) {
            matched = e;
            break;
          }
        }
      }
      matched ??= findMatchingExam(exams, draft.title);
    }

    if (matched != null) {
      final explicitChoice = draft.selectedExamStageChoice;
      final inferredStageType =
          explicitChoice?.stageType ?? _inferStageType(draft.title);
      final isExplicitOther = explicitChoice == ExamCalendarStageChoice.other;
      ExamProfile updatedExam;

      if (matched.type == ExamType.midterm ||
          matched.type == ExamType.finalExam) {
        if (isExplicitOther) {
          // 학교시험에 '기타' 선택 시 새 과목/일정 항목으로 추가
          final nextSubjects = [
            ...matched.subjects,
            ExamSubjectItem(
              id: _newId('subj-${liveCat.id}'),
              subjectName: draft.title.trim(),
              examDate: startDay,
              period: matched.subjects.length + 1,
              startTime: timeStr,
            ),
          ];
          updatedExam = matched.copyWith(subjects: nextSubjects);
        } else if (matched.subjects.isNotEmpty) {
          final normQuery = _normalizeToken(draft.title);
          var hitIdx = matched.subjects.indexWhere(
            (s) =>
                _normalizeToken(s.subjectName).isNotEmpty &&
                normQuery.contains(_normalizeToken(s.subjectName)),
          );
          if (hitIdx < 0) hitIdx = 0;
          final nextSubjects = [
            for (int i = 0; i < matched.subjects.length; i++)
              i == hitIdx
                  ? matched.subjects[i].copyWith(
                      examDate: startDay,
                      startTime: timeStr ?? matched.subjects[i].startTime,
                    )
                  : matched.subjects[i],
          ];
          updatedExam = matched.copyWith(subjects: nextSubjects);
        } else {
          final nextStages = matched.stages.isNotEmpty
              ? [
                  matched.stages.first.copyWith(
                    startDate: startDay,
                    endDate: endDay,
                    testTime: timeStr ?? matched.stages.first.testTime,
                  ),
                  ...matched.stages.skip(1),
                ]
              : [
                  ExamStageItem(
                    id: _newId('exam-stage'),
                    stageType: ExamStageType.writtenTest,
                    name: draft.title.trim(),
                    startDate: startDay,
                    endDate: endDay,
                    testTime: timeStr,
                  ),
                ];
          updatedExam = matched.copyWith(stages: nextStages);
        }
      } else if (isExplicitOther) {
        // 기존 자격증 시험에 '기타' 일정(예: 가답안 확인, 모의고사 등)을 새 단계로 바로 추가
        final nextStages = [
          ...matched.stages,
          ExamStageItem(
            id: _newId('exam-stage-${liveCat.id}'),
            stageType: ExamStageType.writtenTest,
            name: draft.title.trim(),
            startDate: startDay,
            endDate: endDay,
            testTime: timeStr,
          ),
        ];
        updatedExam = matched.copyWith(stages: nextStages);
      } else {
        var stageIdx = matched.stages
            .indexWhere((s) => s.stageType == inferredStageType);
        if (stageIdx < 0 && explicitChoice == null) {
          stageIdx = matched.stages.indexWhere((s) => s.stageType.isExamDay);
        }
        if (stageIdx < 0 && explicitChoice == null && matched.stages.isNotEmpty) {
          stageIdx = 0;
        }
        final nextStages = stageIdx >= 0
            ? [
                for (int i = 0; i < matched.stages.length; i++)
                  i == stageIdx
                      ? matched.stages[i].copyWith(
                          startDate: startDay,
                          endDate: endDay ?? matched.stages[i].endDate,
                          testTime: timeStr ?? matched.stages[i].testTime,
                        )
                      : matched.stages[i],
              ]
            : [
                ...matched.stages,
                ExamStageItem(
                  id: _newId('exam-stage-${liveCat.id}'),
                  stageType: inferredStageType,
                  name: inferredStageType.labelKo,
                  startDate: startDay,
                  endDate: endDay,
                  testTime: timeStr,
                ),
              ];
        updatedExam = matched.copyWith(stages: nextStages);
      }

      final nextExams = exams
          .map((e) => e.id == updatedExam.id ? updatedExam : e)
          .toList();
      meta['exams'] = nextExams.map((e) => e.toJson()).toList();
      meta['isInitialized'] = true;
      reader
          .read(categoryListProvider.notifier)
          .updateCategory(liveCat.copyWith(metadata: meta));
      _syncExamMirrors(
        reader,
        updatedExam,
        liveCat.id,
        previousExam: matched,
      );

      return CalendarRouteResult(
        handlerKey: categoryKey,
        targetCategoryId: liveCat.id,
        primaryId: updatedExam.id,
        updatedExisting: true,
        summaryMessage: '\'${updatedExam.title}\' 시험 일정이 반영되었어요.',
        createdPlanItems: examMirrors(updatedExam, liveCat.id),
      );
    }

    // 2) 신규 시험 등록 ('+ 새 시험 생성 / 임시로 넣기' 선택 시 [임시] 배지 부여)
    final isTemp = draft.createTemporaryExam;
    final examType = isTemp ? ExamType.custom : _inferExamType(draft.title);
    final stageType =
        draft.selectedExamStageChoice?.stageType ?? _inferStageType(draft.title);
    final newExamId = _newId('exam-${liveCat.id}');
    final stageId = _newId('stage-${liveCat.id}');
    final newExam = ExamProfile(
      id: newExamId,
      title: draft.title.trim(),
      type: examType,
      categoryName: isTemp
          ? '임시 일정'
          : (examType == ExamType.midterm || examType == ExamType.finalExam
              ? '학교시험'
              : '자격증 / 시험'),
      colorHex: liveCat.colorHex,
      stages: !isTemp &&
              (examType == ExamType.midterm || examType == ExamType.finalExam)
          ? const []
          : [
              ExamStageItem(
                id: stageId,
                stageType: stageType,
                name: isTemp ? draft.title.trim() : stageType.labelKo,
                startDate: startDay,
                endDate: endDay,
                testTime: timeStr,
              ),
            ],
      subjects: !isTemp &&
              (examType == ExamType.midterm || examType == ExamType.finalExam)
          ? [
              ExamSubjectItem(
                id: _newId('subj-${liveCat.id}'),
                subjectName: draft.title.trim(),
                examDate: startDay,
                period: 1,
                startTime: timeStr,
              ),
            ]
          : const [],
      showInMainCalendar: true,
      isTemporary: isTemp,
      sortOrder: exams.length,
      createdAt: DateTime.now(),
      syncGoogle: draft.calendarSync.google,
      syncNaver: draft.calendarSync.naver,
      roomLinks: draft.roomLinks,
    );

    final nextExams = [...exams, newExam];
    meta['exams'] = nextExams.map((e) => e.toJson()).toList();
    meta['isInitialized'] = true;
    reader
        .read(categoryListProvider.notifier)
        .updateCategory(liveCat.copyWith(metadata: meta));
    _syncExamMirrors(reader, newExam, liveCat.id);

    return CalendarRouteResult(
      handlerKey: categoryKey,
      targetCategoryId: liveCat.id,
      primaryId: newExam.id,
      summaryMessage: isTemp
          ? '[임시] \'${newExam.title}\'이(가) 시험 카테고리에 등록되었어요.'
          : '\'${newExam.title}\' 시험 D-Day로 등록되었어요.',
      createdPlanItems: examMirrors(newExam, liveCat.id),
    );
  }
}

// ============================================================================
// 5. 결혼 준비 (`wedding`)
// ============================================================================

class WeddingCalendarHandler extends CalendarCategoryHandler {
  const WeddingCalendarHandler();

  @override
  String get categoryKey => 'wedding';

  static const List<List<String>> _kSynonymClusters = [
    ['청첩장', '청모', '청첩장모임'],
    ['스튜디오', '촬영', '스냅', '리허설'],
    ['드레스', '가봉', '투어'],
    ['본식', '결혼식', '예식'],
    ['상견례', '부모님', '인사'],
    ['웨딩홀', '예식장', '식장'],
    ['스드메', '플래너', '메이크업'],
    ['신혼여행', '허니문'],
    ['신혼집', '혼수', '가전', '가구'],
    ['예물', '웨딩밴드', '반지', '예복'],
  ];

  static WeddingItem? findMatchingWeddingItem(
    List<WeddingItem> items,
    String rawTitle,
  ) {
    final trimmed = rawTitle.trim();
    if (trimmed.isEmpty) return null;

    // 1순위: 직접 포함/초성 매칭
    for (final item in items) {
      if (matchesKoreanQuery(item.title, trimmed) ||
          matchesKoreanQuery(trimmed, item.title)) {
        return item;
      }
    }

    // 2순위: 핵심 결혼 준비 키워드 클러스터 매칭
    final normTitle = _normalizeToken(trimmed);
    for (final cluster in _kSynonymClusters) {
      final hitQuery = cluster.any((kw) => normTitle.contains(kw));
      if (!hitQuery) continue;
      for (final item in items) {
        final normItem = _normalizeToken(item.title);
        if (cluster.any((kw) => normItem.contains(kw))) {
          return item;
        }
      }
    }
    return null;
  }

  static WeddingStage _inferWeddingStage(String title) {
    final t = _normalizeToken(title);
    if (t.contains('상견례') || t.contains('웨딩홀') || t.contains('플래너')) {
      return WeddingStage.hallAndPlanner;
    }
    if (t.contains('스드메') || t.contains('드레스') || t.contains('반지') || t.contains('예물')) {
      return WeddingStage.studimeAndRing;
    }
    if (t.contains('스튜디오') || t.contains('촬영') || t.contains('셀렉')) {
      return WeddingStage.studioShoot;
    }
    if (t.contains('신혼집') || t.contains('혼수') || t.contains('가전') || t.contains('가구')) {
      return WeddingStage.houseAndLiving;
    }
    if (t.contains('청첩장') || t.contains('청모') || t.contains('하객')) {
      return WeddingStage.invitationAndGuest;
    }
    return WeddingStage.finalCheckAndCeremony;
  }

  @override
  CalendarRoutePrompt? inspectBeforeSave(
    CalendarRouterReader reader,
    CalendarEventDraft draft,
  ) {
    // 2차 선택 UI('[항목 찾기 또는 추가]')에서 대상이 이미 명시된 경우 중복 팝업 생략
    if (draft.weddingTargetMode ==
            WeddingCalendarTargetMode.invitationMeeting ||
        (draft.weddingTargetMode == WeddingCalendarTargetMode.existingItem &&
            draft.selectedWeddingItemId != null &&
            draft.selectedWeddingItemId!.isNotEmpty)) {
      return null;
    }

    final items = reader.read(weddingListByCategoryProvider(draft.category.id));
    final matched = findMatchingWeddingItem(items, draft.title);
    if (matched == null) return null;

    return CalendarRoutePrompt(
      kind: CalendarRoutePromptKind.weddingKeywordMatch,
      title: '결혼 준비 항목 날짜 연결',
      message: '기존 준비 항목 \'${matched.title}\'의 날짜를 이 날짜로 연결·변경할까요?',
      primaryLabel: '기존 항목 날짜 연결',
      secondaryLabel: '새 준비 항목으로 등록',
      matchedTargetId: matched.id,
      matchedTitle: matched.title,
    );
  }

  void _syncWeddingEventWithPartner(
    CalendarRouterReader reader, {
    required String eventId,
    required String categoryId,
    required String title,
    required DateTime startDay,
    required TimeOfDay? time,
    required String sourceType,
  }) {
    reader.read(friendSystemProvider.notifier).syncSharedCalendarEvent(
          eventId: eventId,
          categoryKey: 'wedding',
          categoryId: categoryId,
          title: title,
          startDate: startDay,
          sourceType: sourceType,
          isAllDay: time == null,
          time: time == null ? null : _formatTimeOfDay(time),
        );
  }

  @override
  CalendarRouteResult save(
    CalendarRouterReader reader,
    CalendarEventDraft draft,
  ) {
    final catId = draft.category.id;
    final items = reader.read(weddingListByCategoryProvider(catId));
    final notifier = reader.read(weddingListByCategoryProvider(catId).notifier);
    final startDay = _dateOnly(draft.startDate);
    final time = draft.isAllDay ? null : draft.startTime;

    // 1) '청첩장 모임' 선택 시 결혼 준비 청첩장 모임 섹션에 즉시 등록 + 캘린더/파트너 동기화
    if (draft.weddingTargetMode ==
        WeddingCalendarTargetMode.invitationMeeting) {
      final meetingId = 'm${generateCompactSuffix(12)}';
      final meeting = WeddingInvitationMeeting(
        id: meetingId,
        title: draft.title.trim(),
        meetingDate: startDay,
        affiliation: GuestAffiliation.joint,
      );
      reader
          .read(weddingExtrasByCategoryProvider(catId).notifier)
          .addMeeting(meeting);

      final syncedPlan = PlanItem(
        id: 'plan-wedding-meet-${meeting.id}',
        title: '💌 ${meeting.title}',
        date: startDay,
        categoryKey: 'wedding',
        categoryInstanceId: catId,
        deadlineTime: time,
        isAllDay: time == null,
        reminder: draft.reminder,
        calendarSync: draft.calendarSync,
        roomLinks: draft.roomLinks,
      );
      reader.read(planListProvider.notifier).addItem(syncedPlan);

      _syncWeddingEventWithPartner(
        reader,
        eventId: 'wed-meet-${meeting.id}',
        categoryId: catId,
        title: '💌 ${meeting.title}',
        startDay: startDay,
        time: time,
        sourceType: 'wedding_meeting',
      );

      return CalendarRouteResult(
        handlerKey: categoryKey,
        targetCategoryId: catId,
        primaryId: meeting.id,
        summaryMessage: '청첩장 모임 \'${meeting.title}\'이(가) 등록되었어요.',
        createdPlanItems: [syncedPlan],
      );
    }

    // 2) 기존 준비 항목 선택(2차 UI) 또는 키워드 매칭 업데이트
    WeddingItem? matched;
    if (draft.weddingTargetMode == WeddingCalendarTargetMode.existingItem &&
        draft.selectedWeddingItemId != null &&
        draft.selectedWeddingItemId!.isNotEmpty) {
      for (final item in items) {
        if (item.id == draft.selectedWeddingItemId) {
          matched = item;
          break;
        }
      }
    } else if (draft.updateExistingMatch) {
      if (draft.matchedTargetId != null) {
        for (final item in items) {
          if (item.id == draft.matchedTargetId) {
            matched = item;
            break;
          }
        }
      }
      matched ??= findMatchingWeddingItem(items, draft.title);
    }

    if (matched != null) {
      final updated = matched.copyWith(
        targetDate: startDay,
        deadlineTime: time,
        clearTime: time == null,
      );
      notifier.updateItem(updated);
      _syncWeddingEventWithPartner(
        reader,
        eventId: 'wedding-item-$catId-${updated.id}',
        categoryId: catId,
        title: '💍 ${updated.title}',
        startDay: startDay,
        time: time,
        sourceType: 'wedding_item',
      );
      return CalendarRouteResult(
        handlerKey: categoryKey,
        targetCategoryId: catId,
        primaryId: updated.id,
        updatedExisting: true,
        summaryMessage: '결혼 준비 \'${updated.title}\' 날짜가 연결되었어요.',
      );
    }

    // 3) 새 결혼 준비 항목 직접 추가 + 파트너 자동 공유
    final newItem = WeddingItem(
      id: _newId('wedding-custom-$catId'),
      orderIndex: items.length,
      title: draft.title.trim(),
      standardOffsetDays: 30,
      stage: _inferWeddingStage(draft.title),
      targetDate: startDay,
      deadlineTime: time,
    );
    notifier.addItem(newItem);
    _syncWeddingEventWithPartner(
      reader,
      eventId: 'wedding-item-$catId-${newItem.id}',
      categoryId: catId,
      title: '💍 ${newItem.title}',
      startDay: startDay,
      time: time,
      sourceType: 'wedding_item',
    );

    return CalendarRouteResult(
      handlerKey: categoryKey,
      targetCategoryId: catId,
      primaryId: newItem.id,
      summaryMessage: '결혼 준비 리스트에 \'${newItem.title}\'이(가) 등록되었어요.',
    );
  }
}

// ============================================================================
// 6. 군대 (곰신) (`military`)
// ============================================================================

class MilitaryCalendarHandler extends CalendarCategoryHandler {
  const MilitaryCalendarHandler();

  @override
  String get categoryKey => 'military';

  static MilitaryLeaveType? detectLeaveType(String rawTitle) {
    final t = _normalizeToken(rawTitle);
    if (t.contains('정기휴가') || t.contains('연가') || t.contains('신병위로')) {
      return MilitaryLeaveType.regular;
    }
    if (t.contains('포상휴가') || t.contains('포상')) {
      return MilitaryLeaveType.reward;
    }
    if (t.contains('외박')) {
      return MilitaryLeaveType.overnight;
    }
    if (t.contains('외출')) {
      return MilitaryLeaveType.outing;
    }
    if (t.contains('휴가')) {
      return MilitaryLeaveType.regular;
    }
    if (t.contains('면회')) {
      return MilitaryLeaveType.custom;
    }
    return null;
  }

  @override
  CalendarRoutePrompt? inspectBeforeSave(
    CalendarRouterReader reader,
    CalendarEventDraft draft,
  ) {
    final leaveType = detectLeaveType(draft.title);
    if (leaveType == null) return null;

    return CalendarRoutePrompt(
      kind: CalendarRoutePromptKind.militaryLeaveKeyword,
      title: '휴가·외박·외출 관리에 등록할까요?',
      message:
          '\'${draft.title.trim()}\' 일정을 \'휴가·외박·외출 관리(${leaveType.labelKo})\'에 바로 등록할까요?',
      primaryLabel: '휴가·출타 관리에 등록',
      secondaryLabel: '일반 D-Day 리스트로 등록',
      inferredLeaveType: leaveType,
    );
  }

  @override
  CalendarRouteResult save(
    CalendarRouterReader reader,
    CalendarEventDraft draft,
  ) {
    final catId = draft.category.id;
    final leaveType = detectLeaveType(draft.title);
    final shouldRegisterLeave =
        draft.registerMilitaryAsLeave ?? (leaveType != null);

    if (shouldRegisterLeave && leaveType != null) {
      final startDay = _dateOnly(draft.startDate);
      final endDay = draft.endDate != null && _dateOnly(draft.endDate!).isAfter(startDay)
          ? _dateOnly(draft.endDate!)
          : startDay;
      final record = MilitaryLeaveRecord(
        id: _newId('leave-$catId'),
        type: leaveType,
        title: draft.title.trim(),
        startDate: startDay,
        endDate: endDay,
      );
      reader.read(militaryServiceByCategoryProvider(catId).notifier).addLeave(record);

      return CalendarRouteResult(
        handlerKey: categoryKey,
        targetCategoryId: catId,
        primaryId: record.id,
        summaryMessage: '군대 휴가·출타 관리(${leaveType.labelKo})에 등록되었어요.',
      );
    }

    // 전역·진급·일반 군대 D-Day는 군대 D-Day 리스트(planListProvider)에 직접 저장
    final items = _saveAsPlanItems(
      reader,
      draft,
      idPrefix: 'mil-dday-$catId',
    );
    return CalendarRouteResult(
      handlerKey: categoryKey,
      targetCategoryId: catId,
      primaryId: items.first.id,
      summaryMessage: '군대 D-Day 리스트에 등록되었어요.',
      createdPlanItems: items,
    );
  }
}

// ============================================================================
// 7. 아기 (`baby`)
// ============================================================================

class BabyCalendarHandler extends CalendarCategoryHandler {
  const BabyCalendarHandler();

  @override
  String get categoryKey => 'baby';

  static const List<String> _kHealthKeywords = [
    '예방접종',
    '접종',
    '영유아검진',
    '검진',
    '백신',
    'bcg',
    'dtap',
    'mmr',
  ];

  static bool _isHealthTitle(String raw) {
    final norm = _normalizeToken(raw);
    return _kHealthKeywords.any(norm.contains);
  }

  static ({String id, String title, bool isPlanItem})? findMatchingBabyItem(
    CalendarRouterReader reader,
    Category liveCat,
    String rawTitle,
  ) {
    final query = _normalizeToken(rawTitle);
    if (query.isEmpty) return null;

    // 1) 기존 아기 카테고리 PlanItem 중 유사 키워드 매칭
    final plans = reader.read(
      planItemsForCategoryProvider((
        categoryId: liveCat.id,
        categoryKey: 'baby',
      )),
    );
    for (final plan in plans) {
      final normPlan = _normalizeToken(plan.title);
      if (normPlan.isNotEmpty &&
          (normPlan.contains(query) || query.contains(normPlan))) {
        return (id: plan.id, title: plan.title, isPlanItem: true);
      }
      if (_isHealthTitle(rawTitle) && _isHealthTitle(plan.title)) {
        final sameCheckup =
            query.contains('검진') && normPlan.contains('검진');
        final sameVaccine =
            (query.contains('접종') || query.contains('백신')) &&
                (normPlan.contains('접종') || normPlan.contains('백신'));
        if (sameCheckup || sameVaccine) {
          return (id: plan.id, title: plan.title, isPlanItem: true);
        }
      }
    }

    // 2) BabyProfile의 미완료 예방접종 / 영유아검진 항목 매칭
    final rawProfile = liveCat.metadata?['babyProfile'];
    if (rawProfile is Map) {
      try {
        final profile =
            BabyProfile.fromJson(Map<String, dynamic>.from(rawProfile));
        if (query.contains('검진')) {
          final pending =
              profile.checkupDoses.where((c) => !c.isCompleted).toList();
          for (final c in pending) {
            final normName = _normalizeToken(c.name);
            if (query.contains(normName) || normName.contains(query)) {
              return (
                id: 'baby-checkup-${c.stage}',
                title: c.name,
                isPlanItem: false,
              );
            }
          }
          if (pending.isNotEmpty) {
            return (
              id: 'baby-checkup-${pending.first.stage}',
              title: pending.first.name,
              isPlanItem: false,
            );
          }
        }
        if (query.contains('접종') || query.contains('백신')) {
          final pending =
              profile.vaccineDoses.where((v) => !v.isCompleted).toList();
          for (final v in pending) {
            final normName = _normalizeToken(v.name);
            if (normName.isNotEmpty &&
                (query.contains(normName) || normName.contains(query))) {
              return (
                id: 'baby-vaccine-${v.id}',
                title: v.name,
                isPlanItem: false,
              );
            }
          }
        }
      } catch (_) {}
    }

    return null;
  }

  @override
  CalendarRoutePrompt? inspectBeforeSave(
    CalendarRouterReader reader,
    CalendarEventDraft draft,
  ) {
    if (!_isHealthTitle(draft.title)) return null;
    final liveCat = _resolveLiveCategory(reader, draft.category);
    final matched = findMatchingBabyItem(reader, liveCat, draft.title);
    if (matched == null) return null;

    return CalendarRoutePrompt(
      kind: CalendarRoutePromptKind.babyHealthKeywordMatch,
      title: '아기 건강 일정 날짜 연결',
      message: '기존 \'${matched.title}\' 일정의 날짜를 이 날짜로 등록·변경할까요?',
      primaryLabel: '기존 항목 날짜 변경',
      secondaryLabel: '새 아기 D-Day로 등록',
      matchedTargetId: matched.id,
      matchedTitle: matched.title,
    );
  }

  @override
  CalendarRouteResult save(
    CalendarRouterReader reader,
    CalendarEventDraft draft,
  ) {
    final liveCat = _resolveLiveCategory(reader, draft.category);
    final startDay = _dateOnly(draft.startDate);

    if (draft.updateExistingMatch) {
      final matched = findMatchingBabyItem(reader, liveCat, draft.title);
      final targetId = draft.matchedTargetId ?? matched?.id;
      if (targetId != null) {
        final plans = reader.read(planListProvider);
        final existingPlan = plans.where((p) => p.id == targetId);
        if (existingPlan.isNotEmpty) {
          final updated = existingPlan.first.copyWith(
            date: startDay,
            deadlineTime: draft.isAllDay ? null : draft.startTime,
            isAllDay: draft.isAllDay,
          );
          reader.read(planListProvider.notifier).updateItem(updated);
          return CalendarRouteResult(
            handlerKey: categoryKey,
            targetCategoryId: liveCat.id,
            primaryId: updated.id,
            updatedExisting: true,
            summaryMessage: '아기 일정 \'${updated.title}\' 날짜가 변경되었어요.',
            createdPlanItems: [updated],
          );
        }

        // BabyProfile 예방접종/검진 항목과 연결된 D-Day PlanItem 업서트 (전역 PK 충돌 방지를 위해 랜덤 ID 사용)
        final displayTitle = matched?.title ?? draft.title.trim();
        final existingLinked = plans.where(
          (p) =>
              p.categoryKey == 'baby' &&
              p.categoryInstanceId == liveCat.id &&
              p.title == displayTitle,
        );
        final linkedPlanId = existingLinked.isNotEmpty
            ? existingLinked.first.id
            : generateCompactId('baby-h');
        final planItem = PlanItem(
          id: linkedPlanId,
          title: displayTitle,
          date: startDay,
          categoryKey: 'baby',
          categoryInstanceId: liveCat.id,
          displayMode: DdayDisplayMode.dday,
          deadlineTime: draft.isAllDay ? null : draft.startTime,
          isAllDay: draft.isAllDay,
          reminder: draft.reminder,
          calendarSync: draft.calendarSync,
          roomLinks: draft.roomLinks,
        );
        if (existingLinked.isNotEmpty) {
          reader.read(planListProvider.notifier).updateItem(planItem);
        } else {
          reader.read(planListProvider.notifier).addItem(planItem);
        }
        return CalendarRouteResult(
          handlerKey: categoryKey,
          targetCategoryId: liveCat.id,
          primaryId: planItem.id,
          updatedExisting: true,
          summaryMessage: '아기 건강 일정 \'$displayTitle\'에 날짜가 연결되었어요.',
          createdPlanItems: [planItem],
        );
      }
    }

    final items = _saveAsPlanItems(
      reader,
      draft,
      idPrefix: 'baby-dday-${liveCat.id}',
    );
    return CalendarRouteResult(
      handlerKey: categoryKey,
      targetCategoryId: liveCat.id,
      primaryId: items.first.id,
      summaryMessage: '아기 D-Day 일정에 등록되었어요.',
      createdPlanItems: items,
    );
  }
}

// ============================================================================
// 8. 취미 (`hobby`)
// ============================================================================

class HobbyCalendarHandler extends CalendarCategoryHandler {
  const HobbyCalendarHandler();

  @override
  String get categoryKey => 'hobby';

  @override
  CalendarRouteResult save(
    CalendarRouterReader reader,
    CalendarEventDraft draft,
  ) {
    final liveCat = _resolveLiveCategory(reader, draft.category);
    final categoryHobbies =
        reader.read(hobbiesForCategoryProvider(liveCat.id));

    String targetHobbyId;
    String targetHobbyName;

    HobbyItem? matchedHobby;
    if (draft.selectedHobbyId != null && draft.selectedHobbyId!.isNotEmpty) {
      for (final h in categoryHobbies) {
        if (h.id == draft.selectedHobbyId) {
          matchedHobby = h;
          break;
        }
      }
    }
    matchedHobby ??= categoryHobbies.isNotEmpty ? categoryHobbies.first : null;

    if (matchedHobby == null) {
      final createdHobby = HobbyItem(
        id: _newId('hobby-${liveCat.id}'),
        categoryId: liveCat.id,
        name: liveCat.name,
        icon: liveCat.emoji,
        startDate: _dateOnly(draft.startDate),
        colorHex: liveCat.colorHex,
        createdAt: DateTime.now(),
      );
      reader.read(hobbyListProvider.notifier).addHobby(createdHobby);
      targetHobbyId = createdHobby.id;
      targetHobbyName = createdHobby.name;
    } else {
      targetHobbyId = matchedHobby.id;
      targetHobbyName = matchedHobby.name;
    }

    final hasTime = !draft.isAllDay && draft.startTime != null;
    final dateTime = hasTime
        ? DateTime(
            draft.startDate.year,
            draft.startDate.month,
            draft.startDate.day,
            draft.startTime!.hour,
            draft.startTime!.minute,
          )
        : _dateOnly(draft.startDate);

    final schedule = HobbyScheduleItem(
      id: _newId('hobby-sched-${liveCat.id}'),
      hobbyId: targetHobbyId,
      title: draft.title.trim(),
      date: dateTime,
      hasTime: hasTime,
      createdAt: DateTime.now(),
    );
    reader.read(hobbyScheduleListProvider.notifier).addSchedule(schedule);

    return CalendarRouteResult(
      handlerKey: categoryKey,
      targetCategoryId: liveCat.id,
      primaryId: schedule.id,
      summaryMessage: '\'$targetHobbyName\' 취미 일정에 등록되었어요.',
    );
  }
}

// ============================================================================
// 9. 목표 / 버킷리스트 (`goal`)
// ============================================================================

class GoalCalendarHandler extends CalendarCategoryHandler {
  const GoalCalendarHandler();

  @override
  String get categoryKey => 'goal';

  @override
  CalendarRouteResult save(
    CalendarRouterReader reader,
    CalendarEventDraft draft,
  ) {
    final liveCat = _resolveLiveCategory(reader, draft.category);
    final meta = Map<String, dynamic>.from(liveCat.metadata ?? const {});
    final rawGoals = (meta['goals'] as List<dynamic>?) ?? const [];
    final goals = <GoalItem>[];
    for (final raw in rawGoals) {
      if (raw is Map) {
        try {
          goals.add(GoalItem.fromJson(Map<String, dynamic>.from(raw)));
        } catch (_) {}
      }
    }

    final goalType = draft.selectedGoalType ?? GoalType.yearly;
    final startDay = _dateOnly(draft.startDate);
    final goal = GoalItem(
      id: _newId('goal-${liveCat.id}'),
      title: draft.title.trim(),
      goalType: goalType,
      targetYear: goalType == GoalType.bucket ? null : startDay.year,
      targetMonth: goalType == GoalType.monthly ? startDay.month : null,
      deadline: goalType == GoalType.bucket ? null : startDay,
      status: GoalStatus.inProgress,
      showInCalendar: true,
      syncGoogle: draft.calendarSync.google,
      syncNaver: draft.calendarSync.naver,
      roomLinks: draft.roomLinks,
    );

    goals.add(goal);
    meta['goals'] = goals.map((g) => g.toJson()).toList();
    reader
        .read(categoryListProvider.notifier)
        .updateCategory(liveCat.copyWith(metadata: meta));

    final mirror = goalMirror(goal, liveCat.id);
    final createdPlans = <PlanItem>[];
    if (mirror != null) {
      final enriched = mirror.copyWith(
        reminder: draft.reminder,
        calendarSync: draft.calendarSync,
        roomLinks: draft.roomLinks,
      );
      reader.read(planListProvider.notifier).addItem(enriched);
      createdPlans.add(enriched);
    }

    return CalendarRouteResult(
      handlerKey: categoryKey,
      targetCategoryId: liveCat.id,
      primaryId: goal.id,
      summaryMessage: '${goalType.labelKo}에 등록되었어요.',
      createdPlanItems: createdPlans,
    );
  }
}

// ============================================================================
// 10. 커플 (`couple`)
// ============================================================================

class CoupleCalendarHandler extends CalendarCategoryHandler {
  const CoupleCalendarHandler();

  @override
  String get categoryKey => 'couple';

  @override
  CalendarRouteResult save(
    CalendarRouterReader reader,
    CalendarEventDraft draft,
  ) {
    final liveCat = _resolveLiveCategory(reader, draft.category);
    final items = _saveAsPlanItems(
      reader,
      draft,
      idPrefix: 'couple-dday-${liveCat.id}',
    );
    final primary = items.first;
    final formattedTime = draft.isAllDay || draft.startTime == null
        ? null
        : _formatTimeOfDay(draft.startTime!);

    // 연결된 연인(파트너)에게 커플 캘린더·기념일 일정 자동 공유
    reader.read(friendSystemProvider.notifier).syncSharedCalendarEvent(
          eventId: primary.id,
          categoryKey: 'couple',
          categoryId: liveCat.id,
          title: primary.title,
          startDate: _dateOnly(draft.startDate),
          endDate: draft.endDate != null ? _dateOnly(draft.endDate!) : null,
          sourceType: 'couple_event',
          isAllDay: formattedTime == null,
          time: formattedTime,
        );

    return CalendarRouteResult(
      handlerKey: categoryKey,
      targetCategoryId: liveCat.id,
      primaryId: primary.id,
      summaryMessage: '커플 기념일·일정에 등록되었어요.',
      createdPlanItems: items,
    );
  }
}

// ============================================================================
// 11. 덕질 (`fandom`)
// ============================================================================

class FandomCalendarHandler extends CalendarCategoryHandler {
  const FandomCalendarHandler();

  @override
  String get categoryKey => 'fandom';

  List<FandomMember> _parseMembers(Map<String, dynamic>? metadata) {
    final raw = metadata?['members'];
    if (raw is! List) return const [];
    final result = <FandomMember>[];
    for (final item in raw) {
      if (item is Map) {
        try {
          result.add(FandomMember.fromJson(Map<String, dynamic>.from(item)));
        } catch (_) {}
      }
    }
    return result;
  }

  DateTime? _parseDebutDate(Map<String, dynamic>? metadata) {
    final raw = metadata?['debutDate'];
    if (raw is String && raw.trim().isNotEmpty) {
      return DateTime.tryParse(raw.trim());
    }
    return null;
  }

  @override
  CalendarRouteResult save(
    CalendarRouterReader reader,
    CalendarEventDraft draft,
  ) {
    final liveCat = _resolveLiveCategory(reader, draft.category);
    final members = _parseMembers(liveCat.metadata);
    final debutDate = _parseDebutDate(liveCat.metadata);
    final normTitle = _normalizeToken(draft.title);

    // 기존 자동 연동(멤버 생일 / 데뷔 N주년)과 중복되는 항목인지 검사
    if (normTitle.contains('생일')) {
      for (final member in members) {
        final normMember = _normalizeToken(member.name);
        if (normMember.isNotEmpty && normTitle.contains(normMember)) {
          // 동일 날짜면 중복 생성 방지, 날짜가 다르면 멤버 생일 업데이트
          final sameMonthDay = member.birthDate.month == draft.startDate.month &&
              member.birthDate.day == draft.startDate.day;
          if (!sameMonthDay) {
            final updatedMembers = members
                .map(
                  (m) => m.id == member.id
                      ? m.copyWith(birthDate: _dateOnly(draft.startDate))
                      : m,
                )
                .toList();
            final nextMeta = Map<String, dynamic>.from(
              liveCat.metadata ?? const {},
            )..['members'] = updatedMembers.map((m) => m.toJson()).toList();
            reader
                .read(categoryListProvider.notifier)
                .updateCategory(liveCat.copyWith(metadata: nextMeta));
          }
          return CalendarRouteResult(
            handlerKey: categoryKey,
            targetCategoryId: liveCat.id,
            primaryId: 'fandom-${liveCat.id}-bday-${member.id}',
            updatedExisting: true,
            summaryMessage:
                '${member.name} 생일은 덕질 일정에 자동 연동되어 중복 없이 반영되었어요.',
          );
        }
      }
    }

    if (debutDate != null &&
        (normTitle == '데뷔일' ||
            (normTitle.contains('데뷔') && normTitle.contains('주년')))) {
      return CalendarRouteResult(
        handlerKey: categoryKey,
        targetCategoryId: liveCat.id,
        primaryId: 'fandom-${liveCat.id}-debut',
        updatedExisting: true,
        summaryMessage: '데뷔 기념일은 덕질 일정에 자동 연동되어 있어요.',
      );
    }

    // 주의: buildFandomUpcomingSchedules는 'fandom-' 접두사를 자동 연동 레거시로 간주하므로
    // 사용자 추가 일정은 'plan-cal-fandom-' 접두사를 사용한다.
    final items = _saveAsPlanItems(
      reader,
      draft,
      idPrefix: 'plan-cal-fandom-${liveCat.id}',
    );
    return CalendarRouteResult(
      handlerKey: categoryKey,
      targetCategoryId: liveCat.id,
      primaryId: items.first.id,
      summaryMessage: '덕질 일정에 등록되었어요.',
      createdPlanItems: items,
    );
  }
}

// ============================================================================
// 12. 반려동물 (`pet`)
// ============================================================================

class PetCalendarHandler extends CalendarCategoryHandler {
  const PetCalendarHandler();

  @override
  String get categoryKey => 'pet';

  @override
  CalendarRouteResult save(
    CalendarRouterReader reader,
    CalendarEventDraft draft,
  ) {
    final normTitle = _normalizeToken(draft.title);
    final isBirthday = normTitle.contains('생일');
    final effectiveRepeat =
        isBirthday && draft.repeatConfig.type == RepeatType.none
            ? RepeatConfig.yearlyDefault
            : draft.repeatConfig;

    final effectiveTargetId =
        (draft.petTargetId != null && draft.petTargetId!.isNotEmpty)
            ? draft.petTargetId!
            : draft.category.id;

    final items = _saveAsPlanItems(
      reader,
      draft,
      overrideCategoryInstanceId: effectiveTargetId,
      overrideDisplayMode: DdayDisplayMode.dday,
      overrideRepeatConfig: effectiveRepeat,
      idPrefix: 'pet-ev-$effectiveTargetId',
    );
    return CalendarRouteResult(
      handlerKey: categoryKey,
      targetCategoryId: effectiveTargetId,
      primaryId: items.first.id,
      summaryMessage: isBirthday
          ? '반려동물 매년 생일 D-Day로 등록되었어요.'
          : '반려동물 케어·D-Day 일정에 등록되었어요.',
      createdPlanItems: items,
    );
  }
}

// ============================================================================
// 13. 일정 / 약속 (`plan`)
// ============================================================================

class PlanCalendarHandler extends CalendarCategoryHandler {
  const PlanCalendarHandler();

  @override
  String get categoryKey => 'plan';

  @override
  CalendarRouteResult save(
    CalendarRouterReader reader,
    CalendarEventDraft draft,
  ) {
    final items = _saveAsPlanItems(
      reader,
      draft,
      overrideCategoryKey: 'plan',
      idPrefix: 'plan-ev-${draft.category.id}',
    );
    return CalendarRouteResult(
      handlerKey: categoryKey,
      targetCategoryId: draft.category.id,
      primaryId: items.first.id,
      summaryMessage: '일정 / 약속에 등록되었어요.',
      createdPlanItems: items,
    );
  }
}

// ============================================================================
// 14. 모임 (`group`) & 나만의 카테고리 / 확장 기본 핸들러 (`default`)
// ============================================================================

class GroupCalendarHandler extends CalendarCategoryHandler {
  const GroupCalendarHandler();

  @override
  String get categoryKey => 'group';

  @override
  CalendarRouteResult save(
    CalendarRouterReader reader,
    CalendarEventDraft draft,
  ) {
    final liveCat = _resolveLiveCategory(reader, draft.category);
    final allGroups = reader.read(groupListProvider);
    final matchedGroups = allGroups
        .where((g) => g.categoryId == liveCat.id)
        .toList();
    final targetGroup = matchedGroups.isNotEmpty
        ? matchedGroups.first
        : (allGroups.isNotEmpty &&
                reader.read(
                  isPrimaryLegacyCategoryProvider((
                    categoryId: liveCat.id,
                    categoryKey: 'group',
                  )),
                )
            ? allGroups.first
            : null);

    if (targetGroup != null) {
      final hasTime = !draft.isAllDay && draft.startTime != null;
      final dt = hasTime
          ? DateTime(
              draft.startDate.year,
              draft.startDate.month,
              draft.startDate.day,
              draft.startTime!.hour,
              draft.startTime!.minute,
            )
          : _dateOnly(draft.startDate);
      final sched = GroupMeetingScheduleItem(
        id: _newId('group-sched-${liveCat.id}'),
        groupId: targetGroup.id,
        title: draft.title.trim(),
        dateTime: dt,
        isRegular: draft.repeatConfig.type != RepeatType.none,
        createdAt: DateTime.now(),
      );
      reader.read(groupScheduleListProvider.notifier).addSchedule(sched);
      return CalendarRouteResult(
        handlerKey: categoryKey,
        targetCategoryId: liveCat.id,
        primaryId: sched.id,
        summaryMessage: '\'${targetGroup.name}\' 모임 일정에 등록되었어요.',
      );
    }

    return const DefaultCategoryCalendarHandler().save(reader, draft);
  }
}

/// `custom_*` 및 추후 신규 추가되는 모든 카테고리 타입을 자동 호환하는 기본 핸들러.
class DefaultCategoryCalendarHandler extends CalendarCategoryHandler {
  const DefaultCategoryCalendarHandler();

  @override
  String get categoryKey => 'default';

  @override
  CalendarRouteResult save(
    CalendarRouterReader reader,
    CalendarEventDraft draft,
  ) {
    final items = _saveAsPlanItems(
      reader,
      draft,
      idPrefix: 'cat-ev-${draft.category.id}',
    );
    return CalendarRouteResult(
      handlerKey: categoryKey,
      targetCategoryId: draft.category.id,
      primaryId: items.first.id,
      summaryMessage: '\'${draft.category.name}\' 일정에 등록되었어요.',
      createdPlanItems: items,
    );
  }
}

// ============================================================================
// 공용 라우터 레지스트리 (`CalendarToCategoryRouter`)
// ============================================================================

/// 캘린더·모임에서 새 일정을 저장할 때 선택한 `categoryKey` + `categoryInstanceId`에 따라
/// 각 카테고리의 본래 도메인 모델/프로바이더로 직접 분기 저장하는 공용 라우터.
class CalendarToCategoryRouter {
  CalendarToCategoryRouter({
    List<CalendarCategoryHandler>? handlers,
    CalendarCategoryHandler? defaultHandler,
  }) : _defaultHandler = defaultHandler ?? const DefaultCategoryCalendarHandler() {
    final list = handlers ??
        const <CalendarCategoryHandler>[
          RoutineCalendarHandler(),
          BirthdayCalendarHandler(),
          TravelCalendarHandler(),
          ExamCalendarHandler(),
          WeddingCalendarHandler(),
          MilitaryCalendarHandler(),
          BabyCalendarHandler(),
          HobbyCalendarHandler(),
          GoalCalendarHandler(),
          CoupleCalendarHandler(),
          FandomCalendarHandler(),
          PetCalendarHandler(),
          PlanCalendarHandler(),
          GroupCalendarHandler(),
        ];
    for (final h in list) {
      _handlers[h.categoryKey] = h;
    }
  }

  static final CalendarToCategoryRouter instance = CalendarToCategoryRouter();

  final Map<String, CalendarCategoryHandler> _handlers = {};
  final CalendarCategoryHandler _defaultHandler;

  /// 추후 새 카테고리 타입 추가 시 핸들러 1개만 등록하면 즉시 자동 확장된다.
  void registerHandler(CalendarCategoryHandler handler) {
    _handlers[handler.categoryKey] = handler;
  }

  CalendarCategoryHandler handlerFor(String categoryKey) {
    return _handlers[categoryKey] ?? _defaultHandler;
  }

  /// 저장 전 스마트 확인 프롬프트 검사.
  CalendarRoutePrompt? inspectBeforeSave(
    CalendarRouterReader reader,
    CalendarEventDraft draft,
  ) {
    return handlerFor(draft.category.categoryKey)
        .inspectBeforeSave(reader, draft);
  }

  /// 카테고리 고유 저장소로 직접 라우팅 저장.
  CalendarRouteResult save(
    CalendarRouterReader reader,
    CalendarEventDraft draft,
  ) {
    return handlerFor(draft.category.categoryKey).save(reader, draft);
  }
}
