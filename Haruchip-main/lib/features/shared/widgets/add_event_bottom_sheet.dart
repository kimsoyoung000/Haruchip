import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/icons/haruchip_icon_viewer.dart';
import '../../../core/theme/category_theme_repository.dart';
import '../../../core/utils/compact_id.dart';
import '../../../design_system/app_spacing.dart';
import '../../../design_system/app_typography.dart';
import '../../calendar/logic/calendar_to_category_router.dart';
import '../../calendar/logic/smart_time_shift.dart';
import '../../calendar/models/schedule_room.dart';
import '../../calendar/providers/schedule_room_provider.dart';
import '../../calendar/services/external_calendar_connector.dart';
import '../../calendar/widgets/themed_color_palette_sheet.dart';
import '../../onboarding/providers/calendar_integration_provider.dart';
import '../../categories/logic/fandom_schedule_builder.dart';
import '../../categories/logic/repeat_rule.dart';
import '../../categories/models/category.dart';
import '../../categories/models/exam_model.dart';
import '../../categories/models/pet_profile.dart';
import '../../categories/providers/category_provider.dart';
import '../../categories/widgets/unified_category_create_sheet.dart';
import '../../friends/providers/friend_system_provider.dart';
import '../../hobby/providers/hobby_provider.dart';
import '../../hobby/widgets/add_hobby_modal.dart';
import '../../plan/models/plan_item.dart';
import '../../plan/providers/plan_provider.dart';
import '../../professional/models/goal_model.dart';
import '../../trash/logic/trash_service.dart';
import '../../trash/models/trash_item.dart';
import '../../travel/providers/travel_provider.dart';
import '../../travel/widgets/add_trip_modal.dart';
import '../../wedding/models/wedding_item.dart';
import '../../wedding/providers/wedding_extras_provider.dart';
import '../../wedding/providers/wedding_provider.dart';
import '../../widgets/providers/home_widget_provider.dart';
import '../../../services/calendar/external_calendar_push_service.dart';
import '../../../services/notification/local_push_notification_service.dart';
import 'common_date_time_picker.dart';
import 'smart_delete_confirmation_sheet.dart';
import '../../../shared/widgets/app_modal_bottom_sheet.dart';

// iOS Style Color Tokens
const Color _kSheetBg = Color(0xFFF2F2F7);
const Color _kGroupBg = Colors.white;
const Color _kDivider = Color(0xFFE5E5EA);
const Color _kLabel = Color(0xFF1C1C1E);
const Color _kSubLabel = Color(0xFF8E8E93);
const Color _kBlue = Color(0xFF007AFF);
const Color _kChipBg = Color(0xFFE5E5EA);
const Color _kChipSelected = Color(0xFF007AFF);

const List<({RepeatType type, String label})> _kRepeatOptions = [
  (type: RepeatType.none, label: '반복 안 함'),
  (type: RepeatType.daily, label: '매일'),
  (type: RepeatType.weekly, label: '매주'),
  (type: RepeatType.monthly, label: '매월'),
  (type: RepeatType.yearly, label: '매년'),
];

/// 이벤트/일정 추가 폼에서 사용하는 등록 카테고리 레코드 타입 (null safe 통일)
typedef EventCategoryOption = ({
  String key,
  String name,
  String emoji,
  Color color,
  String id,
});

const List<String> _kWeekdayLabels = ['일', '월', '화', '수', '목', '금', '토'];

/// 반복 설정에 따라 생성되는 일정 날짜 목록을 계산한다.
/// - `RepeatType.yearly`: 윤년(2/29) 평년 3/1 드리프트 없이 원본 월/일 기준으로 계산한다.
List<DateTime> generateRecurringDates({
  required DateTime startDate,
  required RepeatConfig repeatConfig,
  DateTime? repeatEndDate,
}) =>
    _generateRecurringDates(
      startDate: startDate,
      repeatConfig: repeatConfig,
      repeatEndDate: repeatEndDate,
    );

List<DateTime> _generateRecurringDates({
  required DateTime startDate,
  required RepeatConfig repeatConfig,
  DateTime? repeatEndDate,
}) {
  if (repeatConfig.type == RepeatType.none) return [startDate];

  final start = DateTime(startDate.year, startDate.month, startDate.day);
  final end = repeatEndDate != null
      ? DateTime(repeatEndDate.year, repeatEndDate.month, repeatEndDate.day)
      : (repeatConfig.type == RepeatType.yearly
          ? safeDateForYear(start.year + 5, start.month, start.day)
          : (repeatConfig.type == RepeatType.monthly
              ? safeDateForYear(start.year + 2, start.month, start.day)
              : (repeatConfig.type == RepeatType.daily
                  ? DateTime(start.year, start.month + 3, start.day)
                  : safeDateForYear(start.year + 1, start.month, start.day))));

  final results = <DateTime>[];

  switch (repeatConfig.type) {
    case RepeatType.none:
      results.add(start);
      break;

    case RepeatType.daily:
      var cur = start;
      while (!cur.isAfter(end)) {
        results.add(cur);
        cur = cur.add(const Duration(days: 1));
      }
      break;

    case RepeatType.weekly:
      final days = repeatConfig.weekdays.isEmpty ? [start.weekday] : repeatConfig.weekdays;
      var cur = start;
      while (!cur.isAfter(end)) {
        if (days.contains(cur.weekday)) {
          results.add(cur);
        }
        cur = cur.add(const Duration(days: 1));
      }
      break;

    case RepeatType.monthly:
      final targetDays = repeatConfig.daysOfMonth.isEmpty ? [start.day] : repeatConfig.daysOfMonth;
      var y = start.year;
      var m = start.month;
      while (true) {
        final lastDayOfMonth = DateTime(y, m + 1, 0).day;
        for (final d in targetDays) {
          if (d <= lastDayOfMonth) {
            final date = DateTime(y, m, d);
            if (!date.isBefore(start) && !date.isAfter(end)) {
              results.add(date);
            }
          }
        }
        m++;
        if (m > 12) {
          m = 1;
          y++;
        }
        if (DateTime(y, m, 1).isAfter(end)) break;
      }
      break;

    case RepeatType.yearly:
      if (repeatConfig.daysOfYear.isEmpty) {
        var y = start.year;
        while (true) {
          final cur = safeDateForYear(y, start.month, start.day);
          if (cur.isAfter(end)) break;
          if (!cur.isBefore(start)) {
            results.add(cur);
          }
          y++;
        }
      } else {
        for (var y = start.year; y <= end.year; y++) {
          for (final doy in repeatConfig.daysOfYear) {
            final parts = doy.split('-');
            if (parts.length == 2) {
              final m = (int.tryParse(parts[0]) ?? 1).clamp(1, 12);
              final d = (int.tryParse(parts[1]) ?? 1).clamp(1, 31);
              final date = safeDateForYear(y, m, d);
              if (!date.isBefore(start) && !date.isAfter(end)) {
                results.add(date);
              }
            }
          }
        }
      }
      break;
  }

  results.sort((a, b) => a.compareTo(b));
  return results.isNotEmpty ? results : [start];
}

Future<void> showAddEventBottomSheet(
  BuildContext context, {
  required String categoryKey,
  String? categoryInstanceId,
  String? initialRoomId,
  DateTime? initialDate,
  String? initialTitle,
  PlanItem? existingItem,
}) async {
  await showAppModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (context) => AddEventBottomSheet(
      categoryKey: categoryKey,
      categoryInstanceId: categoryInstanceId,
      initialRoomId: initialRoomId,
      initialDate: initialDate,
      initialTitle: initialTitle,
      existingItem: existingItem,
    ),
  );
}

class AddEventBottomSheet extends ConsumerStatefulWidget {
  const AddEventBottomSheet({
    super.key,
    required this.categoryKey,
    this.categoryInstanceId,
    this.initialRoomId,
    this.initialDate,
    this.initialTitle,
    this.existingItem,
  });

  final String categoryKey;
  final String? categoryInstanceId;
  final String? initialRoomId;
  final DateTime? initialDate;
  final String? initialTitle;
  final PlanItem? existingItem;

  @override
  ConsumerState<AddEventBottomSheet> createState() => _AddEventBottomSheetState();
}

class _AddEventBottomSheetState extends ConsumerState<AddEventBottomSheet> {
  late String _selectedCategoryKey;
  String? _selectedCategoryInstanceId;
  final _titleCtrl = TextEditingController();
  bool _titleError = false;

  // Pet Target Selection
  String? _selectedPetId;
  String? _selectedPetIcon;
  String? _selectedPetPhotoUrl;

  // Display Mode
  DdayDisplayMode _displayMode = DdayDisplayMode.dday;

  // Date & Time
  bool _isAllDay = false;
  late DateTime _startDate;
  TimeOfDay? _startTime;
  bool _hasEndDate = true;
  DateTime? _endDate;
  TimeOfDay? _endTime;
  String _selectedTimeZone = '서울';
  String? _dateTimeError;

  // Repeat
  RepeatType _repeatType = RepeatType.none;
  final List<int> _selectedWeekdays = [];
  final List<int> _selectedDaysOfMonth = [];
  final List<String> _selectedDaysOfYear = [];
  DateTime? _repeatEndDate;

  // Pre-event Reminder
  EventReminder _reminder = EventReminder.none;

  // Calendar Sync
  bool _syncGoogle = false;
  bool _syncNaver = false;
  String _selectedGoogleCalendarId = 'primary';
  String _selectedNaverCalendarId = 'default';

  // Room Links
  final List<String> _selectedRoomIds = [];
  final Set<String> _selectedParticipantUids = <String>{};
  bool _participantsInitialized = false;

  /// 모임(Room) 일정 추가 시 내 개인 카테고리에도 동시 연동할지 여부
  bool _linkPersonalCategoryInRoom = true;

  // 2차 하위 카테고리 선택 상태 (취미 / 목표 / 여행 / 시험 / 결혼)
  String? _selectedHobbyId;
  GoalType _selectedGoalType = GoalType.yearly;
  String? _selectedTripId;
  bool _createNewTrip = false;
  String? _selectedExamId;
  ExamCalendarStageChoice _selectedExamStageChoice =
      ExamCalendarStageChoice.writtenTest;
  bool _createTemporaryExam = false;
  final TextEditingController _weddingSearchCtrl = TextEditingController();
  WeddingCalendarTargetMode _weddingTargetMode =
      WeddingCalendarTargetMode.newItem;
  String? _selectedWeddingItemId;

  void _applyCategorySmartDefaults(String categoryKey) {
    _selectedHobbyId = null;
    _selectedTripId = null;
    _createNewTrip = false;
    _selectedExamId = null;
    _selectedExamStageChoice = ExamCalendarStageChoice.writtenTest;
    _createTemporaryExam = false;
    _weddingSearchCtrl.clear();
    _weddingTargetMode = WeddingCalendarTargetMode.newItem;
    _selectedWeddingItemId = null;

    if (categoryKey == 'routine') {
      _repeatType = RepeatType.weekly;
      if (_selectedWeekdays.isEmpty) {
        _selectedWeekdays.add(_startDate.weekday);
      }
      _isAllDay = false;
    } else if (categoryKey == 'birthday') {
      _repeatType = RepeatType.yearly;
      _displayMode = DdayDisplayMode.dday;
    } else if (_repeatType == RepeatType.weekly &&
        widget.existingItem == null) {
      // 루틴에서 타 카테고리로 전환 시 강제 주간 반복 잔류 방지
      _repeatType = RepeatType.none;
    }
  }

  @override
  void initState() {
    super.initState();
    final rawKey = widget.categoryKey.trim();
    _selectedCategoryKey =
        (rawKey.isEmpty || kRemovedDdayCategoryKeys.contains(rawKey))
            ? 'plan'
            : rawKey;
    _selectedCategoryInstanceId =
        widget.existingItem?.categoryInstanceId ?? widget.categoryInstanceId;
    final now = DateTime.now();
    _startDate = widget.initialDate ?? DateTime(now.year, now.month, now.day);
    _endDate = _startDate;
    _startTime = const TimeOfDay(hour: 9, minute: 0);
    _endTime = const TimeOfDay(hour: 10, minute: 0);
    _hasEndDate = true;

    if (widget.initialTitle != null) {
      _titleCtrl.text = widget.initialTitle!;
    }
    if (widget.existingItem != null) {
      final item = widget.existingItem!;
      _selectedCategoryKey = item.categoryKey;
      _selectedPetId = item.categoryInstanceId;
      _selectedPetPhotoUrl = item.photoUrl;
      _titleCtrl.text = item.title;
      _startDate = item.date;
      _displayMode = item.displayMode;
      _isAllDay = item.isAllDay;
      _startTime = item.deadlineTime ?? const TimeOfDay(hour: 9, minute: 0);
      _hasEndDate = true;
      _endDate = item.endDate ?? item.date;
      _endTime = item.endDeadlineTime ??
          (_startTime != null
              ? TimeOfDay(hour: (_startTime!.hour + 1) % 24, minute: _startTime!.minute)
              : const TimeOfDay(hour: 10, minute: 0));
      _repeatType = item.repeatConfig.type;
      _reminder = item.reminder;
      _selectedWeekdays.addAll(item.repeatConfig.weekdays);
      _selectedDaysOfMonth.addAll(item.repeatConfig.daysOfMonth);
      _selectedDaysOfYear.addAll(item.repeatConfig.daysOfYear);
      _syncGoogle = item.calendarSync.google;
      _syncNaver = item.calendarSync.naver;
      _selectedRoomIds.addAll(item.roomLinks);
    } else {
      final integrated = ref.read(calendarIntegrationProvider);
      _syncGoogle = integrated.contains('google');
      _syncNaver = integrated.contains('naver');
      if (widget.initialRoomId != null) {
        _selectedRoomIds.add(widget.initialRoomId!);
      }
      if (widget.categoryInstanceId != null) {
        _selectedPetId = widget.categoryInstanceId;
      }
      _applyCategorySmartDefaults(_selectedCategoryKey);
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _weddingSearchCtrl.dispose();
    super.dispose();
  }

  Future<bool?> _showRoutePromptDialog(CalendarRoutePrompt prompt) {
    return showDialog<bool>(
      context: context,
      builder: (dCtx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(
          prompt.title,
          style: const TextStyle(
            fontSize: 16.5,
            fontWeight: FontWeight.w800,
            color: _kLabel,
          ),
        ),
        content: Text(
          prompt.message,
          style: const TextStyle(
            fontSize: 14,
            height: 1.45,
            color: Color(0xFF4B5563),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dCtx, false),
            child: Text(
              prompt.secondaryLabel,
              style: const TextStyle(
                color: _kSubLabel,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dCtx, true),
            child: Text(
              prompt.primaryLabel,
              style: const TextStyle(
                color: _kBlue,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _handleSave() async {
    final title = _titleCtrl.text.trim();
    if (title.isEmpty) {
      setState(() => _titleError = true);
      return;
    }

    // 종료 일시가 시작 일시보다 앞선 비정상 역전 상태 저장 차단
    if (_hasEndDate && _endDate != null) {
      final startCheck = _isAllDay
          ? DateTime(_startDate.year, _startDate.month, _startDate.day)
          : DateTime(
              _startDate.year,
              _startDate.month,
              _startDate.day,
              _startTime?.hour ?? 0,
              _startTime?.minute ?? 0,
            );
      final endCheck = _isAllDay
          ? DateTime(_endDate!.year, _endDate!.month, _endDate!.day)
          : DateTime(
              _endDate!.year,
              _endDate!.month,
              _endDate!.day,
              _endTime?.hour ?? _startTime?.hour ?? 0,
              _endTime?.minute ?? _startTime?.minute ?? 0,
            );
      if (!isValidScheduleTimeRange(
        start: startCheck,
        end: endCheck,
        isAllDay: _isAllDay,
      )) {
        setState(() => _dateTimeError = '종료일시는 시작일시 이후여야 합니다.');
        return;
      }
      if (_dateTimeError != null) {
        setState(() => _dateTimeError = null);
      }
    }

    final config = RepeatConfig(
      type: _repeatType,
      weekdays: _repeatType == RepeatType.weekly ? List<int>.from(_selectedWeekdays) : const [],
      daysOfMonth: _repeatType == RepeatType.monthly ? List<int>.from(_selectedDaysOfMonth) : const [],
      daysOfYear: _repeatType == RepeatType.yearly ? List<String>.from(_selectedDaysOfYear) : const [],
    );

    final effectiveInstanceId = _selectedCategoryKey == 'pet'
        ? (_selectedPetId ?? _selectedCategoryInstanceId)
        : _selectedCategoryInstanceId;

    final effectivePhotoUrl = _selectedCategoryKey == 'pet'
        ? (_selectedPetPhotoUrl ?? (_selectedPetIcon != null ? 'emoji:$_selectedPetIcon' : null))
        : widget.existingItem?.photoUrl;

    final categories =
        ref.read(categoryListProvider).where((c) => !c.isDeleted).toList();
    final catMatch = (_selectedCategoryInstanceId != null &&
            _selectedCategoryInstanceId!.isNotEmpty)
        ? categories.where((c) => c.id == _selectedCategoryInstanceId)
        : categories.where(
            (c) => c.categoryKey == _selectedCategoryKey || c.id == _selectedCategoryKey,
          );
    final resolvedCategory = catMatch.isNotEmpty
        ? catMatch.first
        : Category(
            id: (_selectedCategoryInstanceId != null &&
                    _selectedCategoryInstanceId!.isNotEmpty)
                ? _selectedCategoryInstanceId!
                : _selectedCategoryKey,
            categoryKey: _selectedCategoryKey,
            name: _selectedCategoryKey,
            emoji: '📅',
            colorHex: '#60A5FA',
            createdAt: DateTime.now(),
          );
    final selectedCatColorHex = resolvedCategory.colorHex;

    if (widget.existingItem != null) {
      // Edit mode: update single or base item
      final previousRoomIds = widget.existingItem!.roomLinks
          .where((id) => id.isNotEmpty)
          .toSet();
      final item = widget.existingItem!.copyWith(
        title: title,
        date: _startDate,
        categoryKey: _selectedCategoryKey,
        categoryInstanceId: effectiveInstanceId,
        photoUrl: effectivePhotoUrl,
        displayMode: _displayMode,
        repeatConfig: config,
        reminder: _reminder,
        calendarSync: CalendarSyncFlags(google: _syncGoogle, naver: _syncNaver, haruchip: true),
        deadlineTime: _startTime,
        endDate: _hasEndDate ? _endDate : null,
        endDeadlineTime: _hasEndDate ? _endTime : null,
        isAllDay: _isAllDay,
        roomLinks: _selectedRoomIds,
      );
      ref.read(planListProvider.notifier).updateItem(item);
      ref.read(scheduleRoomsProvider.notifier).syncPlanMirrorsForEdit(
            item: item,
            authorUid: ref.read(currentUserProfileProvider).uid,
            previousRoomIds: previousRoomIds,
            previousTitle: widget.existingItem!.title,
            previousDate: widget.existingItem!.date,
          );
      _syncEditedPlanReverseToSource(
        item: item,
        resolvedCategory: resolvedCategory,
      );
      unawaited(syncHomeWidgetsFromWidgetRef(ref));
      LocalPushNotificationService.instance.schedulePlanReminder(item);

      // External calendar push
      final messenger = ScaffoldMessenger.maybeOf(context);
      unawaited(
        ExternalCalendarPushService.instance
            .pushPlanItem(
              item: item,
              googleCalendarId: _selectedGoogleCalendarId,
              naverCalendarId: _selectedNaverCalendarId,
              categoryColorHex: selectedCatColorHex,
            )
            .then((res) => notifyExternalCalendarPushResults(messenger, res)),
      );
    } else {
      final isRoomMode =
          widget.initialRoomId != null && widget.initialRoomId!.isNotEmpty;
      final myProfileForRouting = ref.read(currentUserProfileProvider);
      final targetRoomIds = <String>{
        if (isRoomMode) widget.initialRoomId!,
        ..._selectedRoomIds,
      }.toList();

      CalendarRouteResult? routeResult;
      if (!isRoomMode || _linkPersonalCategoryInRoom) {
        // Add mode: CalendarToCategoryRouter를 통해 선택한 category_id의 본래 도메인으로 직접 등록
        final reader = CalendarRouterReader.fromWidgetRef(ref);
        final visibleExamsForCat = resolvedCategory.categoryKey == 'exam'
            ? ExamCalendarHandler.examsForCategory(resolvedCategory)
                .where((e) => !e.isHidden)
                .toList()
            : const <ExamProfile>[];
        final effectiveCreateTempExam = resolvedCategory.categoryKey == 'exam' &&
            (_createTemporaryExam || visibleExamsForCat.isEmpty);
        final effectiveExamId = resolvedCategory.categoryKey == 'exam' &&
                !effectiveCreateTempExam
            ? (_selectedExamId != null &&
                    visibleExamsForCat.any((e) => e.id == _selectedExamId)
                ? _selectedExamId
                : visibleExamsForCat.first.id)
            : null;

        var draft = CalendarEventDraft(
          title: title,
          category: resolvedCategory,
          startDate: _startDate,
          endDate: _hasEndDate ? _endDate : null,
          startTime: _startTime,
          endTime: _hasEndDate ? _endTime : null,
          isAllDay: _isAllDay,
          displayMode: _displayMode,
          repeatConfig: config,
          repeatEndDate: _repeatEndDate,
          reminder: _reminder,
          calendarSync: CalendarSyncFlags(
            google: _syncGoogle,
            naver: _syncNaver,
            haruchip: true,
          ),
          roomLinks: targetRoomIds,
          sourceRoomId: isRoomMode ? widget.initialRoomId : null,
          ownerUserId: myProfileForRouting.uid,
          photoUrl: effectivePhotoUrl,
          petTargetId: _selectedCategoryKey == 'pet' ? effectiveInstanceId : null,
          selectedHobbyId: _selectedHobbyId,
          selectedGoalType: _selectedGoalType,
          selectedTripId: _selectedTripId,
          createNewTrip: _createNewTrip,
          selectedExamId: effectiveExamId,
          selectedExamStageChoice:
              effectiveExamId != null ? _selectedExamStageChoice : null,
          createTemporaryExam: effectiveCreateTempExam,
          weddingTargetMode: resolvedCategory.categoryKey == 'wedding'
              ? _weddingTargetMode
              : null,
          selectedWeddingItemId: resolvedCategory.categoryKey == 'wedding' &&
                  _weddingTargetMode == WeddingCalendarTargetMode.existingItem
              ? _selectedWeddingItemId
              : null,
        );

        final prompt =
            CalendarToCategoryRouter.instance.inspectBeforeSave(reader, draft);
        if (prompt != null && mounted) {
          final primaryChosen = await _showRoutePromptDialog(prompt);
          if (primaryChosen == null || !mounted) return; // 사용자가 바깥 탭으로 취소

          switch (prompt.kind) {
            case CalendarRoutePromptKind.routineNonWeekly:
              if (primaryChosen) {
                // 주간 반복 루틴으로 전환 등록
                draft = draft.copyWith(
                  repeatConfig: RepeatConfig(
                    type: RepeatType.weekly,
                    weekdays: _selectedWeekdays.isNotEmpty
                        ? List<int>.from(_selectedWeekdays)
                        : <int>[_startDate.weekday],
                  ),
                );
              } else {
                // 단발성 일정은 '일정 / 약속' 카테고리로 등록
                final planCats =
                    categories.where((c) => c.categoryKey == 'plan');
                final planCat = planCats.isNotEmpty
                    ? planCats.first
                    : Category(
                        id: generateCompactId('cat'),
                        categoryKey: 'plan',
                        name: '일정 / 약속',
                        emoji: '📝',
                        colorHex: '#60A5FA',
                        createdAt: DateTime.now(),
                      );
                draft = draft.copyWith(rerouteToPlanCategory: planCat);
              }
              break;

            case CalendarRoutePromptKind.examKeywordMatch:
            case CalendarRoutePromptKind.weddingKeywordMatch:
            case CalendarRoutePromptKind.babyHealthKeywordMatch:
              draft = draft.copyWith(
                matchedTargetId: prompt.matchedTargetId,
                updateExistingMatch: primaryChosen,
              );
              break;

            case CalendarRoutePromptKind.militaryLeaveKeyword:
              draft = draft.copyWith(registerMilitaryAsLeave: primaryChosen);
              break;
          }
        }

        final saved = CalendarToCategoryRouter.instance.save(reader, draft);
        routeResult = saved;

        for (final created in saved.createdPlanItems) {
          LocalPushNotificationService.instance.schedulePlanReminder(created);
        }
      }

      // 외부 캘린더(구글 / 네이버) 단방향 Push:
      // 개인 카테고리 연동 여부나 도메인 저장 방식(여행/취미/루틴/결혼/모임 전용)과 무관하게
      // 사용자가 구글 또는 네이버 연동을 켰다면 반드시 Push 실행
      if (_syncGoogle || _syncNaver) {
        final pushItem = (routeResult != null &&
                routeResult.createdPlanItems.isNotEmpty)
            ? routeResult.createdPlanItems.first
            : PlanItem(
                id: routeResult?.primaryId ??
                    'ext-${DateTime.now().microsecondsSinceEpoch}',
                title: title,
                date: _startDate,
                endDate: _hasEndDate ? _endDate : null,
                categoryKey: resolvedCategory.categoryKey,
                categoryInstanceId: resolvedCategory.id,
                displayMode: _displayMode,
                repeatConfig: config,
                reminder: _reminder,
                calendarSync: CalendarSyncFlags(
                  google: _syncGoogle,
                  naver: _syncNaver,
                  haruchip: !isRoomMode || _linkPersonalCategoryInRoom,
                ),
                deadlineTime: _isAllDay ? null : _startTime,
                endDeadlineTime:
                    (_isAllDay || !_hasEndDate) ? null : _endTime,
                isAllDay: _isAllDay || _startTime == null,
                roomLinks: targetRoomIds,
              );
        final messenger = ScaffoldMessenger.maybeOf(context);
        unawaited(
          ExternalCalendarPushService.instance
              .pushPlanItem(
                item: pushItem,
                googleCalendarId: _selectedGoogleCalendarId,
                naverCalendarId: _selectedNaverCalendarId,
                categoryColorHex: selectedCatColorHex,
              )
              .then((res) => notifyExternalCalendarPushResults(messenger, res)),
        );
      }

      // 현재 모임방 + 선택된 타 모임방 공유 캘린더에 동시 연동 등록
      // (roomId와 개인 category_id는 RoomSharedEvent에 서로 분리 보관)
      if (targetRoomIds.isNotEmpty) {
        final effectiveParticipants = isRoomMode
            ? <String>{
                myProfileForRouting.uid,
                ..._selectedParticipantUids,
              }.toList()
            : <String>[myProfileForRouting.uid];
        final isSharedGroup = isRoomMode && effectiveParticipants.length >= 2;
        final createdPlans = routeResult?.createdPlanItems ?? const <PlanItem>[];
        final primaryPlanId = createdPlans.isNotEmpty
            ? createdPlans.first.id
            : (routeResult?.primaryId ??
                DateTime.now().microsecondsSinceEpoch.toString());
        final effectiveAllDay = _isAllDay || _startTime == null;
        final sharedEvent = RoomSharedEvent(
          id: 'room-plan-$primaryPlanId',
          roomId: targetRoomIds.first,
          title: title,
          authorUid: myProfileForRouting.uid,
          date: _startDate,
          endDate: _hasEndDate ? _endDate : null,
          isAllDay: effectiveAllDay,
          time: effectiveAllDay
              ? null
              : '${_startTime!.hour.toString().padLeft(2, '0')}:${_startTime!.minute.toString().padLeft(2, '0')}',
          participantUids: effectiveParticipants,
          isSharedGroupEvent: isSharedGroup,
          linkedCategoryId: routeResult?.targetCategoryId,
          linkedCategoryKey: routeResult != null
              ? resolvedCategory.categoryKey
              : null,
          linkedEntityId: primaryPlanId,
          isSharedOwner: true,
          detachedFromShared: false,
        );
        ref.read(scheduleRoomsProvider.notifier).addRoomEventToMultipleRooms(
              roomIds: targetRoomIds,
              baseEvent: sharedEvent,
            );
      }
    }

    if (mounted) {
      Navigator.pop(context);
    }
  }

  /// 캘린더 수정 모드(`existingItem != null`)에서 저장한 변경 사항을
  /// 원본 카테고리 metadata(생일·시험·목표·약속), 결혼 준비 미러, 연결 파트너 공유 큐에 역동기화한다.
  void _syncEditedPlanReverseToSource({
    required PlanItem item,
    required Category resolvedCategory,
  }) {
    final targetCatId = item.categoryInstanceId ?? resolvedCategory.id;
    final cleanDate = DateTime(item.date.year, item.date.month, item.date.day);
    final formattedTime = item.isAllDay || item.deadlineTime == null
        ? null
        : '${item.deadlineTime!.hour.toString().padLeft(2, '0')}:${item.deadlineTime!.minute.toString().padLeft(2, '0')}';

    // 1) 카테고리 metadata 역동기화 (생일 친구 / 시험 일정 / 목표 / 약속)
    final liveCat = ref
        .read(categoryListProvider)
        .where((c) => !c.isDeleted && c.id == targetCatId)
        .firstOrNull;
    if (liveCat != null && liveCat.metadata != null) {
      final meta = Map<String, dynamic>.from(liveCat.metadata!);
      bool metaChanged = false;

      // 1-a) 생일(friends)
      if (meta['friends'] is List) {
        final friends = List<dynamic>.from(meta['friends'] as List);
        for (int i = 0; i < friends.length; i++) {
          final raw = friends[i];
          if (raw is Map && raw['id']?.toString() == item.id) {
            final map = Map<String, dynamic>.from(raw);
            final stripped = item.title.trim().endsWith(' 생일')
                ? item.title
                    .trim()
                    .substring(0, item.title.trim().length - 3)
                    .trim()
                : item.title.trim();
            if (stripped.isNotEmpty) map['name'] = stripped;
            final prevBirthRaw = map['birthDate']?.toString();
            final prevBirth =
                prevBirthRaw != null ? DateTime.tryParse(prevBirthRaw) : null;
            final preservedYear = prevBirth?.year ?? cleanDate.year;
            map['birthDate'] = DateTime(
              preservedYear,
              cleanDate.month,
              cleanDate.day,
            ).toIso8601String();
            map['syncGoogle'] = item.calendarSync.google;
            map['syncNaver'] = item.calendarSync.naver;
            map['roomLinks'] = item.roomLinks;
            friends[i] = map;
            metaChanged = true;
          }
        }
        if (metaChanged) meta['friends'] = friends;
      }

      // 1-b) 시험(exams — exam.id 또는 'exam-plan-<stage/subject id>')
      if (meta['exams'] is List) {
        final exams = List<dynamic>.from(meta['exams'] as List);
        bool examChanged = false;
        final subTargetId = item.id.startsWith('exam-plan-')
            ? item.id.substring('exam-plan-'.length)
            : null;
        for (int i = 0; i < exams.length; i++) {
          final raw = exams[i];
          if (raw is! Map) continue;
          final map = Map<String, dynamic>.from(raw);
          bool touched = false;
          if (map['id']?.toString() == item.id) {
            map['title'] = item.title;
            map['name'] = item.title;
            map['examDate'] = cleanDate.toIso8601String();
            touched = true;
          }
          if (subTargetId != null) {
            if (map['stages'] is List) {
              final stages = List<dynamic>.from(map['stages'] as List);
              for (int j = 0; j < stages.length; j++) {
                final s = stages[j];
                if (s is Map && s['id']?.toString() == subTargetId) {
                  final sm = Map<String, dynamic>.from(s);
                  sm['startDate'] = cleanDate.toIso8601String();
                  stages[j] = sm;
                  touched = true;
                }
              }
              if (touched) map['stages'] = stages;
            }
            if (map['subjects'] is List) {
              final subjects = List<dynamic>.from(map['subjects'] as List);
              for (int j = 0; j < subjects.length; j++) {
                final s = subjects[j];
                if (s is Map && s['id']?.toString() == subTargetId) {
                  final sm = Map<String, dynamic>.from(s);
                  sm['examDate'] = cleanDate.toIso8601String();
                  subjects[j] = sm;
                  touched = true;
                }
              }
              if (touched) map['subjects'] = subjects;
            }
          }
          if (touched) {
            exams[i] = map;
            examChanged = true;
          }
        }
        if (examChanged) {
          meta['exams'] = exams;
          metaChanged = true;
        }
      }

      // 1-c) 목표(goals)
      if (meta['goals'] is List) {
        final goals = List<dynamic>.from(meta['goals'] as List);
        bool goalChanged = false;
        for (int i = 0; i < goals.length; i++) {
          final raw = goals[i];
          if (raw is Map && raw['id']?.toString() == item.id) {
            final map = Map<String, dynamic>.from(raw);
            map['title'] = item.title;
            map['deadline'] = cleanDate.toIso8601String();
            map['syncGoogle'] = item.calendarSync.google;
            map['syncNaver'] = item.calendarSync.naver;
            map['roomLinks'] = item.roomLinks;
            goals[i] = map;
            goalChanged = true;
          }
        }
        if (goalChanged) {
          meta['goals'] = goals;
          metaChanged = true;
        }
      }

      // 1-d) 일정/약속(appointments)
      if (meta['appointments'] is List) {
        final appts = List<dynamic>.from(meta['appointments'] as List);
        bool apptChanged = false;
        for (int i = 0; i < appts.length; i++) {
          final raw = appts[i];
          if (raw is Map && raw['id']?.toString() == item.id) {
            final map = Map<String, dynamic>.from(raw);
            map['title'] = item.title;
            map['date'] = cleanDate.toIso8601String();
            map['isAllDay'] = item.isAllDay;
            if (item.isAllDay || item.deadlineTime == null) {
              map['time'] = null;
            } else {
              map['time'] = {
                'hour': item.deadlineTime!.hour,
                'minute': item.deadlineTime!.minute,
              };
            }
            map['syncGoogle'] = item.calendarSync.google;
            map['syncNaver'] = item.calendarSync.naver;
            map['roomLinks'] = item.roomLinks;
            appts[i] = map;
            apptChanged = true;
          }
        }
        if (apptChanged) {
          meta['appointments'] = appts;
          metaChanged = true;
        }
      }

      if (metaChanged) {
        ref
            .read(categoryListProvider.notifier)
            .updateCategory(liveCat.copyWith(metadata: meta));
      }
    }

    // 2) 결혼 준비 청첩장 모임 / 체크리스트 미러 역동기화
    if (item.categoryKey == 'wedding' && targetCatId.isNotEmpty) {
      if (item.id.startsWith('plan-wedding-meet-')) {
        final extras = ref.read(weddingExtrasByCategoryProvider(targetCatId));
        final matchedMeeting = extras.meetings
            .where((m) => item.id.endsWith('-${m.id}'))
            .firstOrNull;
        if (matchedMeeting != null) {
          final strippedTitle = item.title.replaceFirst(RegExp(r'^💌\s*'), '');
          ref
              .read(weddingExtrasByCategoryProvider(targetCatId).notifier)
              .updateMeeting(
                matchedMeeting.copyWith(
                  title: strippedTitle.isNotEmpty ? strippedTitle : item.title,
                  meetingDate: cleanDate,
                ),
              );
        }
      } else if (item.id.startsWith('plan-wedding-')) {
        final wedItems = ref.read(weddingListByCategoryProvider(targetCatId));
        final matchedWed = wedItems
            .where((w) => w.syncedPlanId == item.id || item.id.endsWith('-${w.id}'))
            .firstOrNull;
        if (matchedWed != null) {
          final strippedTitle = item.title.replaceFirst(RegExp(r'^💍\s*'), '');
          ref
              .read(weddingListByCategoryProvider(targetCatId).notifier)
              .updateItem(
                matchedWed.copyWith(
                  title: strippedTitle.isNotEmpty ? strippedTitle : item.title,
                  targetDate: cleanDate,
                  deadlineTime: item.isAllDay ? null : item.deadlineTime,
                  clearTime: item.isAllDay || item.deadlineTime == null,
                ),
              );
        }
      }
    }

    // 3) 연결된 파트너 공유 캘린더 큐 역동기화
    final partnerLink =
        ref.read(friendSystemProvider.notifier).resolvePartnerLink(
              categoryKey: item.categoryKey,
              categoryId: targetCatId,
              categoryMetadata: liveCat?.metadata,
            );
    if (partnerLink != null) {
      ref.read(friendSystemProvider.notifier).syncSharedCalendarEvent(
            eventId: 'shared-edit-${item.id}',
            categoryKey: item.categoryKey,
            categoryId: targetCatId,
            title: item.title,
            startDate: cleanDate,
            endDate: item.endDate,
            isAllDay: item.isAllDay,
            time: formattedTime,
            sourceType: 'calendar_edit_sync',
            targetUids: [partnerLink.partner.id],
            targetNames: [partnerLink.partner.nickname],
            explicitRoomId: partnerLink.roomId,
          );
    }
  }

  @override
  Widget build(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);
    final categoriesState = ref
        .watch(categoryListProvider)
        .where(
          (c) => !c.isDeleted && !kRemovedDdayCategoryKeys.contains(c.categoryKey),
        )
        .toList();
    final List<EventCategoryOption> categories = categoriesState.isNotEmpty
        ? categoriesState
            .map((c) => (
                  key: c.categoryKey,
                  name: c.name,
                  emoji: c.emoji,
                  color: colorFromHex(c.colorHex),
                  id: c.id.isNotEmpty ? c.id : c.categoryKey,
                ))
            .toList()
        : const [
            (key: 'plan', name: '내 일정', emoji: '📝', color: Color(0xFF60A5FA), id: 'plan'),
            (key: 'couple', name: '커플', emoji: '❤️', color: Color(0xFFFF8DA1), id: 'couple'),
            (key: 'fandom', name: '덕질', emoji: '⭐', color: Color(0xFFFBBF24), id: 'fandom'),
            (key: 'exam', name: '시험', emoji: '📚', color: Color(0xFF818CF8), id: 'exam'),
            (key: 'birthday', name: '생일', emoji: '🎂', color: Color(0xFFF472B6), id: 'birthday'),
            (key: 'baby', name: '아기', emoji: '👶', color: Color(0xFFFDE047), id: 'baby'),
            (key: 'pet', name: '반려동물', emoji: '🐾', color: Color(0xFFFB923C), id: 'pet'),
            (key: 'military', name: '군대', emoji: '🎖️', color: Color(0xFFA3E635), id: 'military'),
            (key: 'wedding', name: '결혼', emoji: '💍', color: Color(0xFFFDA4AF), id: 'wedding'),
            (key: 'travel', name: '여행', emoji: '✈️', color: Color(0xFF38BDF8), id: 'travel'),
            (key: 'hobby', name: '취미', emoji: '🎨', color: Color(0xFF6EE7B7), id: 'hobby'),
          ];

    final currentCategory = categories.firstWhere(
      (c) => _selectedCategoryInstanceId != null &&
              _selectedCategoryInstanceId!.isNotEmpty
          ? c.id == _selectedCategoryInstanceId
          : c.key == _selectedCategoryKey,
      orElse: () => categories.firstWhere(
        (c) => c.key == _selectedCategoryKey,
        // '내 일정' 카테고리를 만들지 않아도 저장은 'plan'으로 되므로, 화면도 같게 보여준다
        orElse: () => _selectedCategoryKey == 'plan'
            ? (key: 'plan', name: '내 일정', emoji: '📝', color: const Color(0xFF60A5FA), id: 'plan')
            : categories.first,
      ),
    );

    final isEdit = widget.existingItem != null;
    final isGroupRoomMode =
        widget.initialRoomId != null && widget.initialRoomId!.isNotEmpty;
    final headerTitle = isGroupRoomMode
        ? (isEdit ? '모임 일정 수정' : '모임 일정 추가')
        : (isEdit
            ? '${currentCategory.name} 일정 수정'
            : '${currentCategory.name} 일정 추가');

    return Container(
      height: mediaQuery.size.height * 0.92,
      decoration: const BoxDecoration(
        color: _kSheetBg,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        children: [
          // Drag handle
          Center(
            child: Container(
              margin: const EdgeInsets.only(top: 10, bottom: 6),
              width: 38,
              height: 4.5,
              decoration: BoxDecoration(
                color: const Color(0xFFD1D1D6),
                borderRadius: BorderRadius.circular(2.5),
              ),
            ),
          ),
          // Top Navigation Bar (16dp 외곽 기준선 + 48dp 터치 영역)
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: AppSpacing.xs,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                TextButton(
                  onPressed: () => dismissBottomSheetSafely(context),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(
                      AppSpacing.minTouchTarget,
                      AppSpacing.minTouchTarget,
                    ),
                  ),
                  child: Text(
                    '취소',
                    style: AppTypography.cardTitleMedium.copyWith(color: _kLabel),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Center(
                    child: Text(
                      headerTitle,
                      style: AppTypography.sectionTitle.copyWith(color: _kLabel),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                TextButton(
                  onPressed: _handleSave,
                  style: TextButton.styleFrom(
                    minimumSize: const Size(
                      AppSpacing.minTouchTarget,
                      AppSpacing.minTouchTarget,
                    ),
                  ),
                  child: Text(
                    widget.existingItem != null ? '완료' : '추가',
                    style: AppTypography.cardTitle.copyWith(
                      color: _kBlue,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          // Form Scroll View (16dp 왼쪽/오른쪽 시작선 통일)
          Expanded(
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                AppSpacing.lg,
                0,
                AppSpacing.lg,
                mediaQuery.viewInsets.bottom + AppSpacing.xl,
              ),
              children: [
                // 0-0. 모임 연동 상태 안내 배너 (연동된 일정 클릭 시 어느 모임인지 즉시 표시)
                if (isEdit && _selectedRoomIds.isNotEmpty)
                  _buildLinkedRoomsBanner(),

                // 0-1. Pet Target Selector (반려동물 카테고리 선택 시 노출)
                _buildPetTargetSection(),

                // 1. Title Input (단일 깔끔한 텍스트 필드)
                _buildTitleSection(),
                const SizedBox(height: 14),

                // 2. Display Mode Segment (D-Day | N일째 | 개월수)
                _buildDisplayModeSection(),
                const SizedBox(height: 14),

                // 3. Date & Time Section (All Day, Start Date/Time, End Date/Time)
                _buildDateTimeSection(),
                const SizedBox(height: 14),

                // 4. White Cards: 반복 & 카테고리
                _buildRepeatAndCalendarCards(currentCategory, categories),
                const SizedBox(height: 14),

                // 5. Pre-event Reminder
                _buildReminderSection(),
                const SizedBox(height: 14),

                // 6. Calendar Sync (Google / Naver One-way Outbound Push)
                _buildCalendarSyncSection(),
                const SizedBox(height: 14),

                // 7. Room Links
                _buildRoomSection(),

                // 8. Edit Mode: 일정 삭제 버튼
                if (isEdit) ...[
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final deletedItem = widget.existingItem!;
                        final targetCatId = deletedItem.categoryInstanceId;
                        final matchedCat =
                            targetCatId == null || targetCatId.isEmpty
                                ? null
                                : ref
                                    .read(categoryListProvider)
                                    .where((c) => c.id == targetCatId)
                                    .firstOrNull;
                        final partnerLink = ref
                            .read(friendSystemProvider.notifier)
                            .resolvePartnerLink(
                              categoryKey: deletedItem.categoryKey,
                              categoryId: targetCatId,
                              categoryMetadata: matchedCat?.metadata,
                            );

                        final targets = <SmartDeleteTarget>[
                          const SmartDeleteTarget(
                            scope: DeleteTargetScope.personalCalendar,
                            title: '내 캘린더',
                            subtitle: '캘린더 일정에서 제거하고 내 휴지통으로 이동해요',
                            initialSelected: true,
                          ),
                          if (matchedCat != null &&
                              matchedCat.categoryKey != 'plan')
                            SmartDeleteTarget(
                              scope: DeleteTargetScope.linkedCategory,
                              title: '연결된 카테고리 (${matchedCat.name})',
                              subtitle: '카테고리 내부 목록에서도 제거하며 개별 복원 가능해요',
                              initialSelected: true,
                            ),
                          if (deletedItem.roomLinks.isNotEmpty)
                            const SmartDeleteTarget(
                              scope: DeleteTargetScope.roomShared,
                              title: '모임 공유 일정',
                              subtitle: '연결된 모임 캘린더의 공유 일정도 휴지통으로 이동해요',
                              initialSelected: false,
                            ),
                          if (partnerLink != null)
                            SmartDeleteTarget(
                              scope:
                                  DeleteTargetScope.sharedPartnerOrCompanions,
                              title:
                                  '상대방(${partnerLink.partner.nickname})에게서도 함께 삭제',
                              subtitle:
                                  '해제하면 내 것만 삭제(공유 격리)되고 상대방 데이터는 그대로 유지돼요',
                              initialSelected: false,
                            ),
                        ];

                        SmartDeleteSelection? selection;
                        if (targets.length > 1) {
                          selection = await showSmartDeleteConfirmationSheet(
                            context,
                            itemTitle: deletedItem.title,
                            targets: targets,
                          );
                          if (selection == null || !context.mounted) return;
                        } else {
                          final confirm = await showDialog<bool>(
                            context: context,
                            builder: (dCtx) => AlertDialog(
                              backgroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(18),
                              ),
                              title: const Text(
                                '일정 삭제',
                                style: TextStyle(
                                  fontSize: 16.5,
                                  fontWeight: FontWeight.w800,
                                  color: _kLabel,
                                ),
                              ),
                              content: Text(
                                '\'${deletedItem.title}\' 일정을 휴지통으로 이동할까요?',
                                style: const TextStyle(
                                  fontSize: 14,
                                  color: Color(0xFF4B5563),
                                ),
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(dCtx, false),
                                  child: const Text(
                                    '취소',
                                    style: TextStyle(color: _kSubLabel),
                                  ),
                                ),
                                TextButton(
                                  onPressed: () => Navigator.pop(dCtx, true),
                                  child: const Text(
                                    '삭제',
                                    style: TextStyle(
                                      color: Color(0xFFE11D48),
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                          if (confirm != true || !context.mounted) return;
                          selection = const SmartDeleteSelection({
                            DeleteTargetScope.personalCalendar,
                          });
                        }

                        final myUid =
                            ref.read(friendSystemProvider).myProfile.id;
                        final trashService = ref.read(trashServiceProvider);
                        final delCal = selection.deletePersonalCalendar;
                        final delCat = selection.deleteLinkedCategory;
                        final delRoom = selection.deleteRoomShared;
                        final delOthers = selection.deleteForSharedOthers;

                        if (delCal) {
                          trashService.trashPlanSeparately(
                            plan: deletedItem,
                            ownerUserId: myUid,
                            detachedFromShared: !delRoom && !delOthers,
                          );
                        }

                        // 카테고리 metadata(일정·목표·생일 등)에 미러링된 동일 ID도 선택 시 별도 휴지통 이동
                        if (delCat && matchedCat != null) {
                          final meta = Map<String, dynamic>.from(
                            matchedCat.metadata ?? const {},
                          );
                          bool metaChanged = false;
                          const keyToType = {
                            'appointments': TrashEntityType.appointment,
                            'goals': TrashEntityType.goal,
                            'friends': TrashEntityType.birthday,
                            'exams': TrashEntityType.exam,
                          };
                          final examSubId =
                              deletedItem.id.startsWith('exam-plan-')
                                  ? deletedItem.id
                                      .substring('exam-plan-'.length)
                                  : null;
                          for (final entry in keyToType.entries) {
                            final list = meta[entry.key];
                            if (list is List) {
                              if (entry.key == 'exams' && examSubId != null) {
                                final updatedExams = <dynamic>[];
                                for (final e in list) {
                                  if (e is! Map) {
                                    updatedExams.add(e);
                                    continue;
                                  }
                                  final em = Map<String, dynamic>.from(e);
                                  var examTouched = false;
                                  if (em['stages'] is List) {
                                    final stages =
                                        List<dynamic>.from(em['stages'] as List);
                                    final beforeLen = stages.length;
                                    stages.removeWhere(
                                      (s) =>
                                          s is Map &&
                                          s['id']?.toString() == examSubId,
                                    );
                                    if (stages.length != beforeLen) {
                                      em['stages'] = stages;
                                      examTouched = true;
                                    }
                                  }
                                  if (em['subjects'] is List) {
                                    final subjects = List<dynamic>.from(
                                      em['subjects'] as List,
                                    );
                                    final beforeLen = subjects.length;
                                    subjects.removeWhere(
                                      (s) =>
                                          s is Map &&
                                          s['id']?.toString() == examSubId,
                                    );
                                    if (subjects.length != beforeLen) {
                                      em['subjects'] = subjects;
                                      examTouched = true;
                                    }
                                  }
                                  if (examTouched) metaChanged = true;
                                  updatedExams.add(em);
                                }
                                if (metaChanged) {
                                  meta['exams'] = updatedExams;
                                }
                                continue;
                              }
                              Map<String, dynamic>? removedEntry;
                              final filtered = <dynamic>[];
                              for (final e in list) {
                                if (e is Map &&
                                    e['id']?.toString() == deletedItem.id) {
                                  removedEntry = Map<String, dynamic>.from(e);
                                } else {
                                  filtered.add(e);
                                }
                              }
                              if (removedEntry != null) {
                                meta[entry.key] = filtered;
                                metaChanged = true;
                                trashService.trashCategoryEntry(
                                  type: entry.value,
                                  category: matchedCat,
                                  metaKey: entry.key,
                                  entry: removedEntry,
                                  title: deletedItem.title,
                                  ownerUserId: myUid,
                                  detachedFromShared: !delOthers,
                                );
                              }
                            }
                          }
                          if (metaChanged) {
                            ref
                                .read(categoryListProvider.notifier)
                                .updateCategory(
                                  matchedCat.copyWith(metadata: meta),
                                );
                          }
                        }

                        // 모임 공유 일정 함께 삭제 선택 시: 해시 매핑 ID(온라인) + 레거시 ID 모두 일원화 삭제
                        if (delRoom && deletedItem.roomLinks.isNotEmpty) {
                          final roomNotifier =
                              ref.read(scheduleRoomsProvider.notifier);
                          final rooms = ref.read(scheduleRoomsProvider);
                          final legacyMirrorId = 'room-plan-${deletedItem.id}';
                          final trashedRoomIds = <String>{};
                          for (final roomId in deletedItem.roomLinks) {
                            final room =
                                rooms.where((r) => r.id == roomId).firstOrNull;
                            if (room == null) continue;
                            final mappedId = roomNotifier.mirrorEventIdFor(
                              deletedItem.id,
                              roomId,
                            );
                            final roomMirrors = room.events.where(
                              (e) =>
                                  e.id == mappedId ||
                                  e.id == legacyMirrorId ||
                                  e.linkedEntityId == deletedItem.id,
                            );
                            for (final ev in roomMirrors.toList()) {
                              trashedRoomIds.add(roomId);
                              trashService.trashRoomEventSeparately(
                                roomId: roomId,
                                event: ev,
                                ownerUserId: myUid,
                                detachedFromShared: !delOthers,
                              );
                            }
                          }
                          // 미러 이벤트가 아직 남아 있는 모임방도 원격·로컬에서 확실히 제거
                          final remainingRoomIds = deletedItem.roomLinks
                              .where((id) => !trashedRoomIds.contains(id))
                              .toSet();
                          if (remainingRoomIds.isNotEmpty) {
                            roomNotifier.removePlanMirrorsFromRooms(
                              planId: deletedItem.id,
                              roomIds: remainingRoomIds,
                              authorUid: myUid,
                              title: deletedItem.title,
                              date: deletedItem.date,
                            );
                          }
                        }

                        // 상대방에게서도 함께 삭제를 명시 체크한 경우에만 삭제 동기화 기록
                        if (delOthers && partnerLink != null) {
                          ref
                              .read(friendSystemProvider.notifier)
                              .syncSharedCalendarEvent(
                                eventId: 'shared-del-${deletedItem.id}',
                                categoryKey: deletedItem.categoryKey,
                                categoryId:
                                    targetCatId ?? deletedItem.categoryKey,
                                title: deletedItem.title,
                                startDate: deletedItem.date,
                                endDate: deletedItem.endDate,
                                sourceType: 'shared_event_delete',
                                targetUids: [partnerLink.partner.id],
                                targetNames: [partnerLink.partner.nickname],
                                explicitRoomId: partnerLink.roomId,
                              );
                        }

                        if (context.mounted) {
                          Navigator.pop(context);
                        }
                      },
                      icon: const Icon(
                        Icons.delete_outline_rounded,
                        size: 18,
                        color: Color(0xFFE11D48),
                      ),
                      label: const Text(
                        '이 일정 삭제',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFFE11D48),
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        backgroundColor: Colors.white,
                        side: const BorderSide(color: Color(0xFFFECDD3)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLinkedRoomsBanner() {
    final rooms = ref.watch(scheduleRoomsProvider);
    final linkedNames = <String>[];
    for (final rid in _selectedRoomIds) {
      final matched = rooms.where((r) => r.id == rid).firstOrNull;
      if (matched != null) {
        linkedNames.add(matched.name);
      }
    }
    if (linkedNames.isEmpty) return const SizedBox.shrink();

    final summary = linkedNames.join(', ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        key: const Key('add_event_linked_rooms_banner'),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF8E1),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFFFE082)),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.groups_rounded,
              size: 17,
              color: Color(0xFF78350F),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '모임에 연동되어 있음 · $summary',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF78350F),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPetTargetSection() {
    if (_selectedCategoryKey != 'pet') return const SizedBox.shrink();

    final categories =
        ref.watch(categoryListProvider).where((c) => !c.isDeleted).toList();
    final petCategories = categories.where((c) => c.categoryKey == 'pet').toList();
    List<PetProfile> pets = [];
    if (petCategories.isNotEmpty) {
      final petListJson = petCategories.first.metadata?['pets'] as List<dynamic>?;
      if (petListJson != null) {
        pets = petListJson.map((e) => PetProfile.fromJson(e as Map<String, dynamic>)).toList();
      }
    }

    if (pets.isEmpty) return const SizedBox.shrink();

    if (_selectedPetId == null && pets.isNotEmpty) {
      _selectedPetId = pets.first.id;
      _selectedPetIcon = pets.first.icon;
      _selectedPetPhotoUrl = pets.first.photoUrl;
    }

    return Column(
      children: [
        _buildGroupCard(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.pets_rounded, size: 16, color: Color(0xFFD97706)),
                    SizedBox(width: 6),
                    Text(
                      '대상 반려동물 선택',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: _kLabel),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final pet in pets)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: InkWell(
                            onTap: () {
                              setState(() {
                                _selectedPetId = pet.id;
                                _selectedPetIcon = pet.icon;
                                _selectedPetPhotoUrl = pet.photoUrl;
                              });
                            },
                            borderRadius: BorderRadius.circular(16),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              decoration: BoxDecoration(
                                color: _selectedPetId == pet.id
                                    ? const Color(0xFFFEF3C7)
                                    : _kChipBg,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: _selectedPetId == pet.id
                                      ? const Color(0xFFD97706)
                                      : Colors.transparent,
                                  width: 1.5,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (pet.photoUrl != null && pet.photoUrl!.isNotEmpty)
                                    Container(
                                      width: 20,
                                      height: 20,
                                      margin: const EdgeInsets.only(right: 6),
                                      decoration: const BoxDecoration(
                                        shape: BoxShape.circle,
                                      ),
                                      child: ClipOval(
                                        child: Image(
                                          image: getPetAvatarImageProvider(pet.photoUrl)!,
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, __, ___) => Center(
                                            child: Text(pet.icon, style: const TextStyle(fontSize: 12)),
                                          ),
                                        ),
                                      ),
                                    )
                                  else ...[
                                    Text(pet.icon, style: const TextStyle(fontSize: 16)),
                                    const SizedBox(width: 6),
                                  ],
                                  Text(
                                    pet.name,
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: _selectedPetId == pet.id ? FontWeight.bold : FontWeight.w600,
                                      color: _selectedPetId == pet.id ? const Color(0xFFB45309) : _kLabel,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
      ],
    );
  }

  Widget _buildTitleSection() {
    return _buildGroupCard(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: TextField(
          controller: _titleCtrl,
          maxLength: 200,
          style: const TextStyle(fontSize: 16, color: _kLabel, fontWeight: FontWeight.w500),
          onChanged: (v) => setState(() {
            if (v.trim().isNotEmpty) _titleError = false;
          }),
          decoration: InputDecoration(
            counterText: '',
            hintText: '일정 제목을 입력하세요',
            hintStyle: const TextStyle(color: _kSubLabel, fontSize: 15),
            border: InputBorder.none,
            contentPadding: const EdgeInsets.symmetric(vertical: 14),
            errorText: _titleError ? '내용을 입력해주세요' : null,
            errorStyle: const TextStyle(fontSize: 12.5, color: Color(0xFFF04452)),
          ),
        ),
      ),
    );
  }

  Widget _buildDisplayModeSection() {
    return _buildGroupCard(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '표시 방식',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: _kLabel),
            ),
            const SizedBox(height: 12),
            Wrap(
              runSpacing: 8,
              children: [
                for (final opt in [
                  (DdayDisplayMode.dday, 'D-Day'),
                  (DdayDisplayMode.daysCount, 'N일째'),
                  (DdayDisplayMode.monthsCount, '개월수'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: InkWell(
                      onTap: () => setState(() => _displayMode = opt.$1),
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        decoration: BoxDecoration(
                          color: _displayMode == opt.$1 ? _kChipSelected : _kChipBg,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Text(
                          opt.$2,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: _displayMode == opt.$1 ? Colors.white : _kLabel,
                          ),
                        ),
                      ),
                    ),
                  )
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDateTimeSection() {
    final startDateTime = DateTime(
      _startDate.year,
      _startDate.month,
      _startDate.day,
      _startTime?.hour ?? 9,
      _startTime?.minute ?? 0,
    );
    final effectiveEndDate = _endDate ?? _startDate;
    final endDateTime = DateTime(
      effectiveEndDate.year,
      effectiveEndDate.month,
      effectiveEndDate.day,
      _endTime?.hour ?? 10,
      _endTime?.minute ?? 0,
    );

    return CommonDateTimePicker(
      initialStartDate: startDateTime,
      initialEndDate: endDateTime,
      isAllDay: _isAllDay,
      showAllDayToggle: true,
      hasEndDate: true,
      timeZone: _selectedTimeZone,
      externalValidationError: _dateTimeError,
      onTimeZoneChanged: (tz) {
        setState(() => _selectedTimeZone = tz);
      },
      onDateTimeChanged: (start, end, isAllDay) {
        setState(() {
          _startDate = DateTime(start.year, start.month, start.day);
          _startTime = isAllDay ? null : TimeOfDay(hour: start.hour, minute: start.minute);
          _isAllDay = isAllDay;
          _hasEndDate = true;
          if (end != null) {
            _endDate = DateTime(end.year, end.month, end.day);
            _endTime = isAllDay ? null : TimeOfDay(hour: end.hour, minute: end.minute);
          } else {
            _endDate = _isAllDay ? _startDate : _startDate.add(const Duration(hours: 1));
            _endTime = _isAllDay ? null : TimeOfDay(hour: (_startTime?.hour ?? 9) + 1, minute: _startTime?.minute ?? 0);
          }
          final effectiveEnd = end ?? _endDate!;
          if (isValidScheduleTimeRange(
            start: isAllDay ? _startDate : start,
            end: isAllDay ? _endDate! : effectiveEnd,
            isAllDay: isAllDay,
          )) {
            _dateTimeError = null;
          }
        });
      },
    );
  }

  Widget _buildRepeatAndCalendarCards(
    EventCategoryOption currentCategory,
    List<EventCategoryOption> categories,
  ) {
    final repeatLabel = _kRepeatOptions.firstWhere((o) => o.type == _repeatType).label;

    return Column(
      children: [
        // Card 1: 반복
        Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          child: Column(
            children: [
              InkWell(
                onTap: _showRepeatPickerModal,
                borderRadius: BorderRadius.circular(16),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
                  child: Row(
                    children: [
                      const Text(
                        '반복',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: _kLabel,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        _repeatType == RepeatType.none ? '안 함' : repeatLabel,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                          color: _repeatType == RepeatType.none
                              ? const Color(0xFF6B7280)
                              : _kBlue,
                        ),
                      ),
                      const SizedBox(width: 4),
                      const Icon(
                        Icons.keyboard_arrow_down,
                        size: 20,
                        color: Color(0xFF9CA3AF),
                      ),
                    ],
                  ),
                ),
              ),

              // 루틴 카테고리 전용 주간 반복 안내 배너
              if (_selectedCategoryKey == 'routine') ...[
                const Divider(height: 1, color: _kDivider),
                Builder(
                  builder: (context) {
                    final tokens = ref.watch(
                      categoryThemeTokensByIdProvider((
                        categoryId: currentCategory.id,
                        categoryKey: 'routine',
                      )),
                    );
                    return Container(
                      key: const Key('routine_weekly_repeat_notice'),
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                        vertical: AppSpacing.sm + 2,
                      ),
                      color: tokens.cardTintColor,
                      child: Row(
                        children: [
                          Icon(
                            Icons.event_repeat_rounded,
                            size: 16,
                            color: tokens.accentTextColor,
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: Text(
                              '루틴은 주간(요일별) 반복으로 시간표에 등록됩니다',
                              style: AppTypography.caption.copyWith(
                                color: tokens.accentTextColor,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ],

              // Weekly multi-day selector
              if (_repeatType == RepeatType.weekly) ...[
                const Divider(height: 1, color: _kDivider),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('반복 요일 선택', style: TextStyle(fontSize: 13, color: _kSubLabel, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: List.generate(7, (i) {
                          final weekdayNum = i == 0 ? 7 : i;
                          final isSelected = _selectedWeekdays.contains(weekdayNum);
                          return InkWell(
                            onTap: () {
                              setState(() {
                                if (isSelected) {
                                  _selectedWeekdays.remove(weekdayNum);
                                } else {
                                  _selectedWeekdays.add(weekdayNum);
                                }
                              });
                            },
                            borderRadius: BorderRadius.circular(18),
                            child: Container(
                              width: 36,
                              height: 36,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: isSelected ? _kBlue : _kChipBg,
                                shape: BoxShape.circle,
                              ),
                              child: Text(
                                _kWeekdayLabels[i],
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                  color: isSelected ? Colors.white : _kLabel,
                                ),
                              ),
                            ),
                          );
                        }),
                      ),
                    ],
                  ),
                ),
              ],

              // Monthly day of month selector
              if (_repeatType == RepeatType.monthly) ...[
                const Divider(height: 1, color: _kDivider),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('반복 날짜 선택 (매월)', style: TextStyle(fontSize: 13, color: _kSubLabel, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: List.generate(31, (index) {
                          final day = index + 1;
                          final isSelected = _selectedDaysOfMonth.contains(day);
                          return InkWell(
                            onTap: () {
                              setState(() {
                                if (isSelected) {
                                  _selectedDaysOfMonth.remove(day);
                                } else {
                                  _selectedDaysOfMonth.add(day);
                                }
                              });
                            },
                            borderRadius: BorderRadius.circular(8),
                            child: Container(
                              width: 38,
                              height: 32,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: isSelected ? _kBlue : _kChipBg,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                '$day일',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: isSelected ? Colors.white : _kLabel,
                                ),
                              ),
                            ),
                          );
                        }),
                      ),
                    ],
                  ),
                ),
              ],

              // Repeat End Date (루틴 주간 반복은 주간 시간표에 직접 등록되므로 종료일 불필요)
              if (_repeatType != RepeatType.none &&
                  !(_selectedCategoryKey == 'routine' &&
                      _repeatType == RepeatType.weekly)) ...[
                const Divider(height: 1, color: _kDivider),
                ListTile(
                  title: const Text('반복 종료일', style: TextStyle(fontSize: 15, color: _kLabel)),
                  trailing: Text(
                    _repeatEndDate != null
                        ? '${_repeatEndDate!.year}.${_repeatEndDate!.month.toString().padLeft(2, '0')}.${_repeatEndDate!.day.toString().padLeft(2, '0')}'
                        : '계속 반복 (없음)',
                    style: const TextStyle(fontSize: 15, color: _kBlue, fontWeight: FontWeight.bold),
                  ),
                  onTap: () async {
                    final picked = await showCommonDatePickerModal(
                      context,
                      initialDate: _repeatEndDate ?? _startDate.add(const Duration(days: 365)),
                    );
                    if (picked != null && mounted) {
                      setState(() => _repeatEndDate = picked);
                    }
                  },
                ),
              ],
            ],
          ),
        ),
        // Card 2: 카테고리 (일반 캘린더: 기존 카테고리 선택 카드 / 모임 내부: 내 카테고리 연동 카드)
        if (widget.initialRoomId == null || widget.initialRoomId!.isEmpty) ...[
          const SizedBox(height: 12),
          Material(
            key: const Key('add_event_category_selector'),
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              onTap: () => _showCategoryPickerModal(categories),
              borderRadius: BorderRadius.circular(16),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
                child: Row(
                  children: [
                    const Text(
                      '카테고리',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: _kLabel,
                      ),
                    ),
                    const Spacer(),
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: currentCategory.color,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      currentCategory.name,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: _kLabel,
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(
                      Icons.keyboard_arrow_down,
                      size: 20,
                      color: Color(0xFF9CA3AF),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ] else ...[
          const SizedBox(height: 12),
          Material(
            key: const Key('room_event_personal_category_link_card'),
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                children: [
                  Expanded(
                    child: InkWell(
                      key: const Key('room_event_personal_category_picker_btn'),
                      onTap: () {
                        if (!_linkPersonalCategoryInRoom) {
                          setState(() => _linkPersonalCategoryInRoom = true);
                        }
                        _showCategoryPickerModal(categories);
                      },
                      borderRadius: BorderRadius.circular(10),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          children: [
                            const Text(
                              '내 카테고리 연동',
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w600,
                                color: _kLabel,
                              ),
                            ),
                            const SizedBox(width: 8),
                            if (_linkPersonalCategoryInRoom) ...[
                              Expanded(
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.end,
                                  children: [
                                    Container(
                                      width: 10,
                                      height: 10,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: currentCategory.color,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Flexible(
                                      child: Text(
                                        currentCategory.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w600,
                                          color: _kLabel,
                                        ),
                                      ),
                                    ),
                                    const Icon(
                                      Icons.keyboard_arrow_down,
                                      size: 18,
                                      color: Color(0xFF9CA3AF),
                                    ),
                                  ],
                                ),
                              ),
                            ] else
                              const Expanded(
                                child: Align(
                                  alignment: Alignment.centerRight,
                                  child: Text(
                                    '모임만 등록',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: _kSubLabel,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Switch.adaptive(
                    key: const Key('room_event_personal_category_toggle'),
                    value: _linkPersonalCategoryInRoom,
                    activeTrackColor: _kBlue,
                    onChanged: (v) =>
                        setState(() => _linkPersonalCategoryInRoom = v),
                  ),
                ],
              ),
            ),
          ),
        ],
        // Card 2-B: 취미 / 시험 / 결혼 / 커플 / 목표 / 여행 2차 하위 선택 칩 (캘린더·모임 공통!)
        if (widget.existingItem == null &&
            ((widget.initialRoomId == null || widget.initialRoomId!.isEmpty) ||
                _linkPersonalCategoryInRoom))
          _buildCategorySubSelectorSection(currentCategory),
      ],
    );
  }

  /// 취미(`hobby`), 시험(`exam`), 결혼(`wedding`), 커플(`couple`), 목표(`goal`), 여행(`travel`)
  /// 선택 시 노출되는 2차 하위 선택 칩 & 파트너/동행인 공유 안내 카드.
  Widget _buildCategorySubSelectorSection(EventCategoryOption currentCategory) {
    final key = _selectedCategoryKey;
    if (key != 'hobby' &&
        key != 'exam' &&
        key != 'wedding' &&
        key != 'couple' &&
        key != 'goal' &&
        key != 'travel') {
      return const SizedBox.shrink();
    }

    final tokens = ref.watch(
      categoryThemeTokensByIdProvider((
        categoryId: currentCategory.id,
        categoryKey: key,
      )),
    );

    if (key == 'couple') {
      final allCats = ref.watch(categoryListProvider);
      final liveCat = allCats
          .where((c) => !c.isDeleted && c.id == currentCategory.id)
          .firstOrNull;
      final partner = ref.read(friendSystemProvider.notifier).resolvePartnerLink(
            categoryKey: 'couple',
            categoryId: currentCategory.id,
            categoryMetadata: liveCat?.metadata,
          );
      if (partner == null) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Container(
          key: const Key('couple_partner_auto_share_banner'),
          width: double.infinity,
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm + 2,
          ),
          decoration: BoxDecoration(
            color: tokens.cardTintColor,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: tokens.borderColor),
          ),
          child: Row(
            children: [
              Icon(
                Icons.favorite_rounded,
                size: 16,
                color: tokens.accentTextColor,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  '연결된 연인(${partner.partner.nickname}) 캘린더에도 자동 공유돼요',
                  style: AppTypography.caption.copyWith(
                    color: tokens.accentTextColor,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (key == 'wedding') {
      final weddingItems =
          ref.watch(weddingListByCategoryProvider(currentCategory.id));
      final allCats = ref.watch(categoryListProvider);
      final liveCat = allCats
          .where((c) => !c.isDeleted && c.id == currentCategory.id)
          .firstOrNull;
      final partner = ref.read(friendSystemProvider.notifier).resolvePartnerLink(
            categoryKey: 'wedding',
            categoryId: currentCategory.id,
            categoryMetadata: liveCat?.metadata,
          );

      final query = _weddingSearchCtrl.text.trim();
      final filteredItems = weddingItems
          .where((item) => !item.isCompleted && matchesKoreanQuery(item.title, query))
          .take(8)
          .toList();

      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: _buildGroupCard(
          child: Padding(
            key: const Key('add_event_wedding_sub_selector'),
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '항목 찾기 또는 추가',
                  style: AppTypography.caption.copyWith(
                    color: _kSubLabel,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                TextField(
                  key: const Key('wedding_sub_search_input'),
                  controller: _weddingSearchCtrl,
                  onChanged: (_) => setState(() {}),
                  style: const TextStyle(fontSize: 13, color: _kLabel),
                  decoration: InputDecoration(
                    hintText: '준비 항목 검색 (예: 스튜디오, 드레스, 본식)',
                    hintStyle: const TextStyle(fontSize: 12.5, color: _kSubLabel),
                    prefixIcon: const Icon(Icons.search_rounded, size: 17, color: _kSubLabel),
                    isDense: true,
                    filled: true,
                    fillColor: const Color(0xFFF3F4F6),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm,
                      vertical: AppSpacing.sm,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: [
                    _buildSubSelectorChip(
                      key: const Key('wedding_sub_chip_invitation_meeting'),
                      label: '💌 청첩장 모임',
                      selected: _weddingTargetMode ==
                          WeddingCalendarTargetMode.invitationMeeting,
                      tokens: tokens,
                      onTap: () => setState(() {
                        _weddingTargetMode =
                            WeddingCalendarTargetMode.invitationMeeting;
                        _selectedWeddingItemId = null;
                      }),
                    ),
                    _buildSubSelectorChip(
                      key: const Key('wedding_sub_chip_new_item'),
                      label: '+ 직접 새 항목 추가',
                      selected: _weddingTargetMode ==
                          WeddingCalendarTargetMode.newItem,
                      tokens: tokens,
                      onTap: () => setState(() {
                        _weddingTargetMode = WeddingCalendarTargetMode.newItem;
                        _selectedWeddingItemId = null;
                      }),
                    ),
                    for (final item in filteredItems)
                      _buildSubSelectorChip(
                        key: Key('wedding_sub_chip_${item.id}'),
                        label: item.title,
                        selected: _weddingTargetMode ==
                                WeddingCalendarTargetMode.existingItem &&
                            _selectedWeddingItemId == item.id,
                        tokens: tokens,
                        onTap: () => setState(() {
                          _weddingTargetMode =
                              WeddingCalendarTargetMode.existingItem;
                          _selectedWeddingItemId = item.id;
                          if (_titleCtrl.text.trim().isEmpty) {
                            _titleCtrl.text = item.title;
                          }
                        }),
                      ),
                  ],
                ),
                if (partner != null) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    key: const Key('wedding_partner_auto_share_badge'),
                    children: [
                      Icon(
                        Icons.sync_rounded,
                        size: 14,
                        color: tokens.accentTextColor,
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          '연결된 파트너(${partner.partner.nickname}) 캘린더에도 자동 공유돼요',
                          style: AppTypography.caption.copyWith(
                            color: tokens.accentTextColor,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    if (key == 'exam') {
      final allCats = ref.watch(categoryListProvider);
      final liveCatMatch = allCats.where(
        (c) => !c.isDeleted && c.id == currentCategory.id,
      );
      final exams = liveCatMatch.isNotEmpty
          ? ExamCalendarHandler.examsForCategory(liveCatMatch.first)
              .where((e) => !e.isHidden)
              .toList()
          : const <ExamProfile>[];
      final isTempSelected = _createTemporaryExam || exams.isEmpty;
      final effectiveExamId = !isTempSelected
          ? (_selectedExamId != null &&
                  exams.any((e) => e.id == _selectedExamId)
              ? _selectedExamId!
              : exams.first.id)
          : null;

      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: _buildGroupCard(
          child: Padding(
            key: const Key('add_event_exam_sub_selector'),
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '어떤 시험인가요?',
                  style: AppTypography.caption.copyWith(
                    color: _kSubLabel,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: [
                    for (final exam in exams)
                      _buildSubSelectorChip(
                        key: Key('exam_sub_chip_${exam.id}'),
                        label: exam.isTemporary
                            ? '[임시] ${exam.title}'
                            : exam.title,
                        selected: !isTempSelected && exam.id == effectiveExamId,
                        tokens: tokens,
                        onTap: () => setState(() {
                          _createTemporaryExam = false;
                          _selectedExamId = exam.id;
                        }),
                      ),
                    _buildSubSelectorChip(
                      key: const Key('exam_sub_chip_new_temp'),
                      label: '+ 새 시험 생성 / 임시로 넣기',
                      selected: isTempSelected,
                      tokens: tokens,
                      onTap: () => setState(() {
                        _createTemporaryExam = true;
                        _selectedExamId = null;
                      }),
                    ),
                  ],
                ),
                if (!isTempSelected && effectiveExamId != null) ...[
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    '어떤 일정인가요?',
                    style: AppTypography.caption.copyWith(
                      color: _kSubLabel,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    children: [
                      for (final choice in ExamCalendarStageChoice.values)
                        _buildSubSelectorChip(
                          key: Key('exam_stage_chip_${choice.name}'),
                          label: choice.labelKo,
                          selected: _selectedExamStageChoice == choice,
                          tokens: tokens,
                          onTap: () => setState(
                            () => _selectedExamStageChoice = choice,
                          ),
                        ),
                    ],
                  ),
                ] else ...[
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    '시험 카테고리 내부에 [임시] 배지로 먼저 들어가며, 나중에 수정해 정식 시험으로 바꿀 수 있어요.',
                    style: AppTypography.caption.copyWith(
                      color: tokens.accentTextColor,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    if (key == 'hobby') {
      final hobbies = ref.watch(hobbiesForCategoryProvider(currentCategory.id));
      final effectiveId = hobbies.isEmpty
          ? null
          : ((_selectedHobbyId != null &&
                  hobbies.any((h) => h.id == _selectedHobbyId))
              ? _selectedHobbyId!
              : hobbies.first.id);
      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: _buildGroupCard(
          child: Padding(
            key: const Key('add_event_hobby_sub_selector'),
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '어떤 취미인가요?',
                  style: AppTypography.caption.copyWith(
                    color: _kSubLabel,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: [
                    for (final h in hobbies)
                      _buildSubSelectorChip(
                        key: Key('hobby_sub_chip_${h.id}'),
                        label: '${h.icon} ${h.name}',
                        selected: h.id == effectiveId,
                        tokens: tokens,
                        onTap: () => setState(() => _selectedHobbyId = h.id),
                      ),
                    _buildSubSelectorChip(
                      key: const Key('hobby_sub_chip_create_and_return'),
                      label: '+ 새 취미 만들고 돌아오기',
                      selected: hobbies.isEmpty,
                      tokens: tokens,
                      onTap: () async {
                        final created = await AddHobbyModal.show(
                          context,
                          categoryId: currentCategory.id,
                        );
                        if (created != null && mounted) {
                          setState(() => _selectedHobbyId = created.id);
                        }
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (key == 'goal') {
      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: _buildGroupCard(
          child: Padding(
            key: const Key('add_event_goal_sub_selector'),
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '목표 유형',
                  style: AppTypography.caption.copyWith(
                    color: _kSubLabel,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: [
                    for (final type in GoalType.values)
                      _buildSubSelectorChip(
                        key: Key('goal_sub_chip_${type.name}'),
                        label: type.labelKo,
                        selected: _selectedGoalType == type,
                        tokens: tokens,
                        onTap: () => setState(() => _selectedGoalType = type),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    }

    // key == 'travel'
    final trips = ref
        .watch(travelTripsForCategoryProvider(currentCategory.id))
        .where((t) => !t.isArchived())
        .toList();
    final matchedTrip = !_createNewTrip
        ? TravelCalendarHandler.findMatchingTrip(
            trips,
            startDate: _startDate,
            endDate: _hasEndDate ? _endDate : null,
            selectedTripId: _selectedTripId,
          )
        : null;
    final selectedTripIdEffective = matchedTrip?.id;

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: _buildGroupCard(
        child: Padding(
          key: const Key('add_event_travel_sub_selector'),
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '어디 여행인가요?',
                style: AppTypography.caption.copyWith(
                  color: _kSubLabel,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  for (final trip in trips)
                    _buildSubSelectorChip(
                      key: Key('travel_sub_chip_${trip.id}'),
                      label: trip.companionUserIds.isNotEmpty
                          ? '${trip.destination} (동행 ${trip.companionUserIds.length}명)'
                          : trip.destination,
                      selected: !_createNewTrip &&
                          selectedTripIdEffective == trip.id,
                      tokens: tokens,
                      onTap: () => setState(() {
                        _createNewTrip = false;
                        _selectedTripId = trip.id;
                      }),
                    ),
                  _buildSubSelectorChip(
                    key: const Key('travel_sub_chip_new'),
                    label: '+ 새 여행 추가',
                    selected: _createNewTrip || trips.isEmpty,
                    tokens: tokens,
                    onTap: () async {
                      final created = await AddTripModal.show(
                        context,
                        categoryId: currentCategory.id,
                        initialDestination: _titleCtrl.text.trim().isNotEmpty
                            ? _titleCtrl.text.trim()
                            : null,
                        initialStartDate: _startDate,
                        initialEndDate: _hasEndDate ? _endDate : _startDate,
                      );
                      if (created != null && mounted) {
                        setState(() {
                          _createNewTrip = false;
                          _selectedTripId = created.id;
                        });
                      }
                    },
                  ),
                ],
              ),
              if (matchedTrip != null &&
                  matchedTrip.companionUserIds.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.sm),
                Row(
                  key: const Key('travel_companion_auto_share_badge'),
                  children: [
                    Icon(
                      Icons.group_rounded,
                      size: 14,
                      color: tokens.accentTextColor,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        '동행인(${matchedTrip.companionNames.isNotEmpty ? matchedTrip.companionNames.join(', ') : '${matchedTrip.companionUserIds.length}명'})과 이 여행·캘린더 일정이 자동 공유돼요',
                        style: AppTypography.caption.copyWith(
                          color: tokens.accentTextColor,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSubSelectorChip({
    Key? key,
    required String label,
    required bool selected,
    required dynamic tokens,
    required VoidCallback onTap,
  }) {
    return InkWell(
      key: key,
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: selected ? tokens.borderAndBadgeColor : _kChipBg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? tokens.accentColor : Colors.transparent,
            width: 1.2,
          ),
        ),
        child: Text(
          label,
          style: AppTypography.caption.copyWith(
            fontSize: 13,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? tokens.accentTextColor : _kLabel,
          ),
        ),
      ),
    );
  }

  void _showRepeatPickerModal() {
    showAppModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Material(
          color: Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFD1D1D6),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 14),
                  child: Text(
                    '반복',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: _kLabel),
                  ),
                ),
                const Divider(height: 1, color: _kDivider),
                for (final opt in _kRepeatOptions)
                  ListTile(
                    leading: opt.type == _repeatType
                        ? const Icon(Icons.check, size: 20, color: _kBlue)
                        : const SizedBox(width: 20),
                    title: Text(
                      opt.label,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: opt.type == _repeatType ? FontWeight.bold : FontWeight.normal,
                        color: opt.type == _repeatType ? _kBlue : _kLabel,
                      ),
                    ),
                    onTap: () {
                      setState(() => _repeatType = opt.type);
                      Navigator.pop(ctx);
                    },
                  ),
                const SizedBox(height: 10),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showCategoryPickerModal(
    List<EventCategoryOption> initialCategories,
  ) {
    showAppModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        return Consumer(
          builder: (context, modalRef, _) {
            final liveCats = modalRef
                .watch(categoryListProvider)
                .where(
                  (c) =>
                      !c.isDeleted &&
                      !kRemovedDdayCategoryKeys.contains(c.categoryKey),
                )
                .toList();
            final categories = liveCats.isNotEmpty
                ? liveCats
                    .map(
                      (c) => (
                        key: c.categoryKey,
                        name: c.name,
                        emoji: c.emoji,
                        color: colorFromHex(c.colorHex),
                        id: c.id.isNotEmpty ? c.id : c.categoryKey,
                      ),
                    )
                    .toList()
                : initialCategories;

            return Material(
              color: Colors.white,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
              child: SafeArea(
                top: false,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.sizeOf(context).height * 0.68,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 36,
                          height: 4,
                          decoration: BoxDecoration(
                            color: const Color(0xFFD1D1D6),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        const Padding(
                          padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
                          child: Text(
                            '카테고리 선택',
                            style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.bold, color: _kLabel),
                          ),
                        ),
                        const Padding(
                          padding: EdgeInsets.only(bottom: 10),
                          child: Text(
                            '카테고리명 탭: 선택  •  우측 컬러 도트 탭: 색상 변경',
                            style: TextStyle(fontSize: 11, color: _kSubLabel),
                          ),
                        ),
                        const Divider(height: 1, color: _kDivider),
                        Flexible(
                          child: ListView.separated(
                            shrinkWrap: true,
                            itemCount: categories.length,
                            separatorBuilder: (_, __) => const Divider(height: 1, color: Color(0xFFF3F4F6)),
                            itemBuilder: (context, index) {
                              final item = categories[index];
                              final isSelected = (_selectedCategoryInstanceId != null &&
                                      _selectedCategoryInstanceId!.isNotEmpty)
                                  ? item.id == _selectedCategoryInstanceId
                                  : item.key == _selectedCategoryKey;
                              final r = (item.color.r * 255).round().toRadixString(16).padLeft(2, '0');
                              final g = (item.color.g * 255).round().toRadixString(16).padLeft(2, '0');
                              final b = (item.color.b * 255).round().toRadixString(16).padLeft(2, '0');
                              final itemHex = '#${r.toUpperCase()}${g.toUpperCase()}${b.toUpperCase()}';

                              return Row(
                                children: [
                                  // [좌측 영역]: 아이콘 + 카테고리명 -> 터치 시 즉시 선택 후 바텀시트 닫기
                                  Expanded(
                                    child: InkWell(
                                      onTap: () {
                                        setState(() {
                                          _selectedCategoryKey = item.key;
                                          _selectedCategoryInstanceId = item.id;
                                          if (widget.existingItem == null) {
                                            _applyCategorySmartDefaults(item.key);
                                          }
                                        });
                                        Navigator.pop(ctx);
                                      },
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                                        child: Row(
                                          children: [
                                            SizedBox(
                                              width: 22,
                                              child: isSelected
                                                  ? const Icon(Icons.check, size: 19, color: _kBlue)
                                                  : null,
                                            ),
                                            const SizedBox(width: 6),
                                            HaruChipIconViewer(
                                              iconKey: item.emoji,
                                              size: 20,
                                            ),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: Text(
                                                item.name,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 15.5,
                                                  fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                                                  color: _kLabel,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                  // [우측 영역]: 컬러 도트 -> 터치 시 테마별 팔레트 색상 변경 모달 호출
                                  InkWell(
                                    key: Key('category_color_dot_${item.id.isNotEmpty ? item.id : item.key}'),
                                    onTap: () async {
                                      final matchedCat = item.id.isNotEmpty
                                          ? liveCats.where((c) => c.id == item.id)
                                          : liveCats.where((c) => c.categoryKey == item.key);
                                      bool currentFillBg = matchedCat.isNotEmpty
                                          ? matchedCat.first.fillCalendarLabelBg
                                          : false;
                                      final pickedHex = await showThemedColorPickerSheet(
                                        context,
                                        title: '${item.name} 색상 변경',
                                        iconKey: item.emoji,
                                        currentHex: itemHex,
                                        initialFillLabelBg: currentFillBg,
                                        onFillLabelBgChanged: (v) {
                                          currentFillBg = v;
                                          modalRef
                                              .read(categoryListProvider.notifier)
                                              .updateCategoryColor(
                                                categoryKey: item.key,
                                                id: item.id,
                                                name: item.name,
                                                emoji: item.emoji,
                                                colorHex: itemHex,
                                                fillCalendarLabelBg: v,
                                              );
                                        },
                                      );
                                      if (pickedHex != null) {
                                        modalRef
                                            .read(categoryListProvider.notifier)
                                            .updateCategoryColor(
                                              categoryKey: item.key,
                                              id: item.id,
                                              name: item.name,
                                              emoji: item.emoji,
                                              colorHex: pickedHex,
                                              fillCalendarLabelBg: currentFillBg,
                                            );
                                      }
                                    },
                                    borderRadius: BorderRadius.circular(24),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                      child: Container(
                                        width: 22,
                                        height: 22,
                                        padding: const EdgeInsets.all(2),
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: item.color.withValues(alpha: 0.45),
                                            width: 1.4,
                                          ),
                                        ),
                                        child: Container(
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: item.color,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                        ),
                        const Divider(height: 1, color: _kDivider),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                          child: SizedBox(
                            width: double.infinity,
                            height: 44,
                            child: OutlinedButton.icon(
                              icon: const Icon(Icons.add_rounded, size: 19, color: _kBlue),
                              label: const Text(
                                '+ 새 카테고리 추가',
                                style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold, color: _kBlue),
                              ),
                              style: OutlinedButton.styleFrom(
                                side: const BorderSide(color: _kBlue, width: 1.2),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              onPressed: () {
                                Navigator.pop(ctx);
                                _showAddNewCategoryDialog();
                              },
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _showAddNewCategoryDialog() async {
    final result = await showUnifiedCategoryCreateSheet(
      context,
      creationContext: CategoryCreationContext.calendar,
      initialCategoryId: _selectedCategoryInstanceId,
      startOnCreateTab: true,
    );
    if (result == null || !mounted) return;
    setState(() {
      _selectedCategoryKey = result.category.categoryKey;
      _selectedCategoryInstanceId = result.category.id;
      if (widget.existingItem == null) {
        _applyCategorySmartDefaults(result.category.categoryKey);
      }
    });
  }

  Widget _buildReminderSection() {
    return _buildGroupCard(
      child: Column(
        children: [
          ListTile(
            leading: const Icon(Icons.notifications_active_outlined, size: 20, color: _kBlue),
            title: const Text('미리알림 (사전 알림)', style: TextStyle(fontSize: 15, color: _kLabel, fontWeight: FontWeight.w600)),
            trailing: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: _reminder != EventReminder.none ? _kChipSelected : const Color(0xFFF2F2F7),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                _reminder.labelKo,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: _reminder != EventReminder.none ? Colors.white : _kLabel,
                ),
              ),
            ),
            onTap: () async {
              final selected = await showAppModalBottomSheet<EventReminder>(
                context: context,
                isScrollControlled: true,
                backgroundColor: Colors.white,
                shape: const RoundedRectangleBorder(
                  borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
                ),
                builder: (ctx) => SafeArea(
                  child: Container(
                    constraints: BoxConstraints(
                      maxHeight: MediaQuery.sizeOf(ctx).height * 0.75,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                '🔔 미리알림 시간 선택',
                                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: _kLabel),
                              ),
                              IconButton(
                                icon: const Icon(Icons.close, size: 20),
                                onPressed: () => dismissBottomSheetSafely(ctx),
                              ),
                            ],
                          ),
                        ),
                        const Divider(height: 1),
                        Expanded(
                          child: ListView.separated(
                            shrinkWrap: true,
                            itemCount: EventReminder.values.length,
                            separatorBuilder: (_, __) => const Divider(height: 1, indent: 16, endIndent: 16),
                            itemBuilder: (context, index) {
                              final opt = EventReminder.values[index];
                              final isCurrent = _reminder == opt;
                              return ListTile(
                                title: Text(
                                  opt.labelKo,
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: isCurrent ? FontWeight.bold : FontWeight.normal,
                                    color: isCurrent ? _kBlue : _kLabel,
                                  ),
                                ),
                                trailing: isCurrent
                                    ? const Icon(Icons.check, color: _kBlue, size: 20)
                                    : null,
                                onTap: () {
                                  Navigator.pop(ctx, opt);
                                },
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );

              if (selected != null) {
                setState(() => _reminder = selected);
                if (!mounted) return;
                if (selected != EventReminder.none) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('🔔 [${selected.labelKo}]에 사전 리마인더가 발송됩니다.'),
                      duration: const Duration(seconds: 2),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                }
              }
            },
          ),
        ],
      ),
    );
  }

  Widget _buildCalendarSyncSection() {
    final googleList = ExternalCalendarPushService.instance.googleCalendars;
    final naverList = ExternalCalendarPushService.instance.naverCalendars;
    final googleColorId = ExternalCalendarPushService.instance.mapCategoryToGoogleColorId(_selectedCategoryKey);

    return _buildGroupCard(
      child: Column(
        children: [
          SwitchListTile.adaptive(
            title: const Row(
              children: [
                Icon(Icons.calendar_today, size: 18, color: Color(0xFF4285F4)),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '구글 캘린더 연동',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: _kLabel,
                    ),
                  ),
                ),
              ],
            ),
            subtitle: const Padding(
              padding: EdgeInsets.only(left: 26, top: 2),
              child: Text(
                '등록 시 구글 캘린더에도 함께 추가',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11.5, color: _kSubLabel),
              ),
            ),
            value: _syncGoogle,
            activeTrackColor: _kBlue,
            onChanged: (v) => setState(() => _syncGoogle = v),
          ),
          if (_syncGoogle) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF2F2F7),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        isExpanded: true,
                        value: _selectedGoogleCalendarId,
                        items: googleList.map((target) {
                          return DropdownMenuItem<String>(
                            value: target.id,
                            child: Text(
                              '📅 ${target.name}',
                              style: const TextStyle(fontSize: 14, color: _kLabel),
                            ),
                          );
                        }).toList(),
                        onChanged: (val) {
                          if (val != null) setState(() => _selectedGoogleCalendarId = val);
                        },
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      const Icon(Icons.palette_outlined, size: 13, color: Color(0xFF4285F4)),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          '카테고리 테마 색상 연동 (Google Color ID: $googleColorId)',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11, color: Color(0xFF4285F4), fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
          const Divider(height: 1, color: _kDivider),
          SwitchListTile.adaptive(
            title: const Row(
              children: [
                Icon(Icons.calendar_month, size: 18, color: Color(0xFF03C75A)),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '네이버 캘린더 연동',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: _kLabel,
                    ),
                  ),
                ),
              ],
            ),
            subtitle: const Padding(
              padding: EdgeInsets.only(left: 26, top: 2),
              child: Text(
                '등록 시 네이버 캘린더에도 함께 추가',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11.5, color: _kSubLabel),
              ),
            ),
            value: _syncNaver,
            activeTrackColor: _kBlue,
            onChanged: (v) => setState(() => _syncNaver = v),
          ),
          if (_syncNaver) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFF2F2F7),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    isExpanded: true,
                    value: _selectedNaverCalendarId,
                    items: naverList.map((target) {
                      return DropdownMenuItem<String>(
                        value: target.id,
                        child: Text(
                          '📅 ${target.name}',
                          style: const TextStyle(fontSize: 14, color: _kLabel),
                        ),
                      );
                    }).toList(),
                    onChanged: (val) {
                      if (val != null) setState(() => _selectedNaverCalendarId = val);
                    },
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildRoomSection() {
    final rooms = ref.watch(scheduleRoomsProvider);
    final myProfile = ref.watch(currentUserProfileProvider);
    final isGroupRoomMode =
        widget.initialRoomId != null && widget.initialRoomId!.isNotEmpty;
    final currentRoom = isGroupRoomMode
        ? rooms.where((r) => r.id == widget.initialRoomId).firstOrNull
        : null;
    if (isGroupRoomMode && !_participantsInitialized) {
      _participantsInitialized = true;
      _selectedParticipantUids.add(myProfile.uid);
    }
    // 모임 내부 일정 등록 시: 현재 모임은 기본 고정, 하단 선택 칩에는 '다른 모임방'만 노출
    final selectableRooms = isGroupRoomMode
        ? rooms.where((r) => r.id != widget.initialRoomId).toList()
        : rooms;

    return _buildGroupCard(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 모임 내부 일정 등록 시: 함께하는 멤버 선택 (2인 이상 체크 시 공통 모임 일정 자동 승격)
            if (currentRoom != null && currentRoom.members.length > 1) ...[
              Container(
                key: const Key('add_event_participants_section'),
                margin: const EdgeInsets.only(bottom: 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.people_outline_rounded,
                          size: 18,
                          color: _kLabel,
                        ),
                        const SizedBox(width: 6),
                        const Expanded(
                          child: Text(
                            '함께하는 멤버 선택',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.bold,
                              color: _kLabel,
                            ),
                          ),
                        ),
                        if (_selectedParticipantUids.length >= 2) ...[
                          const SizedBox(width: 8),
                          Container(
                            key: const Key('add_event_common_group_badge'),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFE699),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '공통 모임 (${_selectedParticipantUids.length}명)',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF3A2E1A),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 7,
                      runSpacing: 7,
                      children: [
                        for (final member in currentRoom.members)
                          () {
                            final isSelf = member.uid == myProfile.uid ||
                                member.name == myProfile.name;
                            final isChecked = isSelf ||
                                _selectedParticipantUids.contains(member.uid);
                            return InkWell(
                              key: Key('add_event_participant_${member.uid}'),
                              onTap: isSelf
                                  ? null
                                  : () {
                                      setState(() {
                                        if (_selectedParticipantUids
                                            .contains(member.uid)) {
                                          _selectedParticipantUids
                                              .remove(member.uid);
                                        } else {
                                          _selectedParticipantUids
                                              .add(member.uid);
                                        }
                                      });
                                    },
                              borderRadius: BorderRadius.circular(14),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: isChecked
                                      ? const Color(0xFFFFE699)
                                      : _kChipBg,
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      isChecked
                                          ? Icons.check_circle_rounded
                                          : Icons.radio_button_unchecked_rounded,
                                      size: 14,
                                      color: isChecked
                                          ? const Color(0xFF3A2E1A)
                                          : _kSubLabel,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      isSelf ? '${member.name} (나)' : member.name,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                        color: isChecked
                                            ? const Color(0xFF3A2E1A)
                                            : _kLabel,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }(),
                      ],
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, color: _kDivider),
              const SizedBox(height: 12),
            ],
            Row(
              children: [
                const Icon(Icons.group_outlined, size: 18, color: _kLabel),
                const SizedBox(width: 6),
                Flexible(
                  flex: 3,
                  fit: FlexFit.tight,
                  child: Text(
                    isGroupRoomMode ? '다른 모임방 동시 연동' : '모임 방 연동',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: _kLabel,
                    ),
                  ),
                ),
                if (currentRoom != null) ...[
                  const SizedBox(width: 8),
                  Flexible(
                    flex: 2,
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: Container(
                        key: const Key('add_event_current_room_fixed_badge'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFF4CC),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '${currentRoom.name} (현재 모임 고정)',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF3A2E1A),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 12),
            if (selectableRooms.isEmpty)
              Text(
                isGroupRoomMode
                    ? '동시 연동할 다른 모임방이 없습니다.'
                    : '생성된 모임 방이 없습니다.',
                style: const TextStyle(fontSize: 13, color: _kSubLabel),
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final room in selectableRooms)
                    () {
                      final isSelected = _selectedRoomIds.contains(room.id);
                      return InkWell(
                        key: Key('add_event_room_chip_${room.id}'),
                        onTap: () {
                          setState(() {
                            if (isSelected) {
                              _selectedRoomIds.remove(room.id);
                            } else {
                              _selectedRoomIds.add(room.id);
                            }
                          });
                        },
                        borderRadius: BorderRadius.circular(16),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? const Color(0xFFFFE699)
                                : _kChipBg,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                isSelected
                                    ? Icons.check_box_rounded
                                    : Icons.check_box_outline_blank_rounded,
                                size: 15,
                                color: isSelected
                                    ? const Color(0xFF3A2E1A)
                                    : _kSubLabel,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                room.name,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                  color: isSelected
                                      ? const Color(0xFF3A2E1A)
                                      : _kLabel,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }(),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildGroupCard({required Widget child}) {
    return Material(
      color: _kGroupBg,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: child,
      ),
    );
  }
}
