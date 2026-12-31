import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/home_widget_sync_service.dart';
import '../../../core/utils/compact_id.dart';
import '../../../design_system/app_spacing.dart';
import '../../../design_system/app_typography.dart';
import '../../../design_system/colors.dart';
import '../../categories/logic/repeat_rule.dart';
import '../../categories/models/category.dart';
import '../../categories/providers/category_provider.dart';
import '../../categories/screens/category_detail_screen.dart';
import '../../friends/providers/friend_system_provider.dart';
import '../../group/models/group_category_item.dart';
import '../../group/providers/group_category_provider.dart';
import '../../hobby/providers/hobby_provider.dart';
import '../../plan/models/plan_item.dart';
import '../../plan/providers/plan_provider.dart';
import '../../shared/widgets/add_event_bottom_sheet.dart';
import '../../shared/widgets/smart_delete_confirmation_sheet.dart';
import '../../trash/logic/trash_service.dart';
import '../../trash/models/trash_item.dart';
import '../../travel/providers/travel_provider.dart';
import '../../travel/widgets/trip_detail_sheet.dart';
import '../../wedding/models/wedding_extras_models.dart';
import '../../wedding/models/wedding_item.dart';
import '../../wedding/providers/wedding_extras_provider.dart';
import '../../wedding/providers/wedding_provider.dart';
import '../../wedding/widgets/wedding_item_edit_modal.dart';
import '../../widgets/providers/home_widget_provider.dart';
import '../models/calendar_event.dart';
import '../models/schedule_room.dart';
import '../providers/schedule_room_provider.dart';
import '../widgets/event_quick_action_sheet.dart';
import '../widgets/multi_date_copy_sheet.dart';

const List<String> _kWeekdaysKo = ['월', '화', '수', '목', '금', '토', '일'];

DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

String _weekdayKo(DateTime d) => _kWeekdaysKo[(d.weekday - 1).clamp(0, 6)];

Color _parseHexColor(String hex) {
  try {
    final clean = hex.replaceAll('#', '');
    return Color(int.parse('0xFF$clean'));
  } catch (_) {
    return AppColors.practicalAccent;
  }
}

/// 일정 날짜/기간 요약 문자열 (예: '2026년 12월 16일 (수)' 또는 '12.16(수) ~ 12.18(금)')
String formatEventDateLabel(DateTime start, DateTime? end) {
  final s = _dateOnly(start);
  final e = end == null ? s : _dateOnly(end);
  if (e.isAfter(s)) {
    return '${s.year}.${s.month}.${s.day}(${_weekdayKo(s)}) ~ ${e.month}.${e.day}(${_weekdayKo(e)})';
  }
  return '${s.year}년 ${s.month}월 ${s.day}일 (${_weekdayKo(s)})';
}

/// 일정 시간 요약 문자열 (예: '오전 9:00 - 오후 1:00', '14:00', '하루 종일')
String formatEventTimeLabel({
  required bool isAllDay,
  TimeOfDay? startTime,
  TimeOfDay? endTime,
  String? fallbackTimeStr,
}) {
  if (isAllDay) return '하루 종일';
  String fmt(TimeOfDay t) {
    final isPm = t.hour >= 12;
    final h12 = t.hour == 0 ? 12 : (t.hour > 12 ? t.hour - 12 : t.hour);
    final m = t.minute.toString().padLeft(2, '0');
    return '${isPm ? '오후' : '오전'} $h12:$m';
  }

  if (startTime != null && endTime != null) {
    return '${fmt(startTime)} - ${fmt(endTime)}';
  }
  if (startTime != null) return fmt(startTime);
  if (fallbackTimeStr != null && fallbackTimeStr.trim().isNotEmpty) {
    return fallbackTimeStr.trim();
  }
  return '하루 종일';
}

/// 모임방 일정의 수정(이동)·삭제 권한 판별 — 백엔드 `RoomService.removeEvent` 정책과 동일.
/// 작성자 본인 또는 방장(`isHost`)·부방장(`isCoHost`)만 허용한다.
bool canModifyRoomEvent(RoomSharedEvent event, RoomMember me) {
  if (me.isHost || me.isCoHost) return true;
  return event.authorUid.isNotEmpty && event.authorUid == me.uid;
}

/// 홈 위젯 동기화 실행 (테스트/비지원 플랫폼에서도 예외 없이 안전 실행)
Future<void> _syncHomeWidgets(WidgetRef ref) async {
  try {
    final payload = ref.read(homeWidgetSyncPayloadProvider);
    await HomeWidgetSyncService.shared.syncAll(payload);
  } catch (_) {
    // 플랫폼 플러그인 미등록 환경(테스트 등)은 무시
  }
}

/// 개인 일정([PlanItem])과 동일한 내용·시간·날짜의 항목이 이미 존재하는지 검사 (다중 복사 중복 생성 방지)
bool _hasDuplicatePlanOnDate(
  List<PlanItem> existing,
  PlanItem template,
  DateTime targetDate,
) {
  final target = _dateOnly(targetDate);
  return existing.any((p) {
    if (_dateOnly(p.date) != target) return false;
    if (p.title != template.title) return false;
    if (p.categoryKey != template.categoryKey) return false;
    if (p.isAllDay != template.isAllDay) return false;
    if (p.deadlineTime != template.deadlineTime) return false;
    if (p.endDeadlineTime != template.endDeadlineTime) return false;
    return true;
  });
}

/// 모임 일정([RoomSharedEvent])과 동일한 내용·시간·날짜의 항목이 이미 존재하는지 검사
bool _hasDuplicateRoomEventOnDate(
  List<RoomSharedEvent> existing,
  RoomSharedEvent template,
  DateTime targetDate,
) {
  final target = _dateOnly(targetDate);
  return existing.any((e) {
    if (_dateOnly(e.date) != target) return false;
    if (e.title != template.title) return false;
    if (e.isAllDay != template.isAllDay) return false;
    if ((e.time ?? '') != (template.time ?? '')) return false;
    return true;
  });
}

/// 카테고리 metadata(목표·약속·루틴·시험·생일친구)에 연결된 원본 항목 탐색 결과
class _LinkedCategoryMetaEntry {
  const _LinkedCategoryMetaEntry({
    required this.category,
    required this.metaKey,
    required this.trashType,
    required this.entryJson,
    required this.entryId,
  });

  final Category category;
  final String metaKey;
  final TrashEntityType trashType;
  final Map<String, dynamic> entryJson;
  final String entryId;
}

const Map<String, TrashEntityType> _kMetaKeyToTrashType = {
  'goals': TrashEntityType.goal,
  'appointments': TrashEntityType.appointment,
  'routines': TrashEntityType.routine,
  'exams': TrashEntityType.exam,
  'friends': TrashEntityType.birthday,
};

_LinkedCategoryMetaEntry? _findLinkedCategoryEntry(
  WidgetRef ref,
  String lookupId, {
  String? categoryInstanceId,
}) {
  final categories = ref.read(categoryListProvider);
  final scopedCatId =
      (categoryInstanceId != null && categoryInstanceId.isNotEmpty)
          ? categoryInstanceId
          : null;
  for (final cat in categories) {
    if (cat.isDeleted) continue;
    if (scopedCatId != null && cat.id != scopedCatId) continue;
    final meta = cat.metadata;
    if (meta == null) continue;
    for (final entry in _kMetaKeyToTrashType.entries) {
      final rawList = meta[entry.key];
      if (rawList is! List) continue;
      for (final raw in rawList) {
        if (raw is! Map) continue;
        final map = Map<String, dynamic>.from(raw);
        final id = map['id']?.toString();
        if (id == null || id.isEmpty) continue;
        if (id == lookupId) {
          return _LinkedCategoryMetaEntry(
            category: cat,
            metaKey: entry.key,
            trashType: entry.value,
            entryJson: map,
            entryId: id,
          );
        }
        // 시험 미러 ID 규칙: 'exam-plan-${stage.id}' / 'exam-plan-${subject.id}'
        // 활성 시험 유형(중간/기말은 subjects, 그 외는 stages)만 대조해 구버전 더미 ID 충돌을 방지한다.
        if (entry.key == 'exams' && lookupId.startsWith('exam-plan-')) {
          final targetSubId = lookupId.substring('exam-plan-'.length);
          final examType = map['type']?.toString();
          final isSchoolExam =
              examType == 'midterm' || examType == 'finalExam';
          final stages = map['stages'] as List?;
          final subjects = map['subjects'] as List?;
          final hitStage = !isSchoolExam &&
              (stages?.any(
                    (s) => s is Map && s['id']?.toString() == targetSubId,
                  ) ??
                  false);
          final hitSubject = isSchoolExam &&
              (subjects?.any(
                    (s) => s is Map && s['id']?.toString() == targetSubId,
                  ) ??
                  false);
          if (hitStage || hitSubject) {
            return _LinkedCategoryMetaEntry(
              category: cat,
              metaKey: entry.key,
              trashType: entry.value,
              entryJson: map,
              entryId: id,
            );
          }
        }
      }
    }
  }
  return null;
}

/// 개인 일정 삭제 확인 다이얼로그 (연결 항목이 있으면 명시 안내)
Future<bool> _confirmDeleteDialog(
  BuildContext context, {
  required String title,
  required bool hasLinkedSources,
  String? customWarning,
}) async {
  final message = customWarning ??
      (hasLinkedSources
          ? '연결된 카테고리/캘린더에서도 함께 삭제됩니다.\n삭제된 일정은 설정 > 휴지통에서 15일 이내에 복원할 수 있어요.'
          : "'$title' 일정을 삭제할까요?\n설정 > 휴지통에서 15일 이내에 복원할 수 있어요.");

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: AppColors.cleanWhiteBg,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: Text(
        '일정을 삭제할까요?',
        style: AppTypography.sectionTitle.copyWith(color: AppColors.protoHeading),
      ),
      content: Text(
        message,
        style: AppTypography.body.copyWith(color: AppColors.protoSubtitle),
      ),
      actionsOverflowButtonSpacing: AppSpacing.sm,
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          style: TextButton.styleFrom(
            minimumSize: const Size(64, AppSpacing.minTouchTarget),
          ),
          child: Text(
            '취소',
            style: AppTypography.body.copyWith(
              color: AppColors.protoSubtitle,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        ElevatedButton(
          key: const Key('confirm_quick_delete_event_btn'),
          onPressed: () => Navigator.of(ctx).pop(true),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.danger,
            foregroundColor: Colors.white,
            elevation: 0,
            minimumSize: const Size(76, AppSpacing.minTouchTarget),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          child: Text(
            '삭제',
            style: AppTypography.body.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    ),
  );
  return confirmed == true;
}

/// 캘린더에 투영된 비-`PlanItem` 일정(`cal-wedding-*`, `cal-wedding-meet-*`,
/// `cal-routine-*`, `cal-trip-*`, `cal-hobby-*`, `cal-group-*`)을 탭했을 때
/// 중복 신규 등록 시트 대신 실제 원본 항목 수정 시트 또는 소속 카테고리 상세 화면을 연다.
Future<bool> openProjectedCalendarEventEditor(
  BuildContext context,
  WidgetRef ref,
  CalendarEvent ev,
) async {
  if (ev.id.startsWith('cal-trip-')) {
    final tripId = ev.id.substring('cal-trip-'.length);
    final trip = ref
        .read(travelTripListProvider)
        .where((t) => t.id == tripId)
        .firstOrNull;
    if (trip != null) {
      await TripDetailSheet.show(context, trip.id);
      return true;
    }
  }

  if (ev.id.startsWith('cal-wedding-meet-')) {
    final matched = _findProjectedWeddingMeeting(ref, ev.id);
    if (matched != null) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => CategoryDetailScreen(category: matched.category),
        ),
      );
      return true;
    }
  } else if (ev.id.startsWith('cal-wedding-')) {
    final matched = _findProjectedWeddingItem(ref, ev.id);
    if (matched != null) {
      await WeddingItemEditModal.show(
        context,
        matched.item,
        matched.category.id,
      );
      return true;
    }
  }

  if (ev.id.startsWith('cal-routine-')) {
    final matched = _findProjectedRoutine(ref, ev.id);
    if (matched != null) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => CategoryDetailScreen(category: matched.category),
        ),
      );
      return true;
    }
  }

  if (ev.id.startsWith('cal-hobby-')) {
    final schedId = ev.id.substring('cal-hobby-'.length);
    final sched = ref
        .read(hobbyScheduleListProvider)
        .where((s) => s.id == schedId)
        .firstOrNull;
    if (sched != null) {
      final hobby = ref
          .read(hobbyListProvider)
          .where((h) => h.id == sched.hobbyId)
          .firstOrNull;
      final cats = ref.read(categoryListProvider).where((c) => !c.isDeleted);
      final targetCat = cats
              .where((c) => c.id == hobby?.categoryId)
              .firstOrNull ??
          cats.where((c) => c.categoryKey == 'hobby').firstOrNull;
      if (targetCat != null) {
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => CategoryDetailScreen(category: targetCat),
          ),
        );
        return true;
      }
    }
  }

  if (ev.id.startsWith('cal-group-')) {
    final matched = _findProjectedGroupSchedule(ref, ev.id);
    if (matched != null && matched.category != null) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => CategoryDetailScreen(category: matched.category!),
        ),
      );
      return true;
    }
  }

  return false;
}

({Category category, WeddingInvitationMeeting meeting})?
    _findProjectedWeddingMeeting(WidgetRef ref, String eventId) {
  if (!eventId.startsWith('cal-wedding-meet-')) return null;
  final activeWeddings = ref
      .read(categoryListProvider)
      .where((c) => !c.isDeleted && c.categoryKey == 'wedding');
  for (final cat in activeWeddings) {
    final prefix = 'cal-wedding-meet-${cat.id}-';
    if (!eventId.startsWith(prefix)) continue;
    final meetingId = eventId.substring(prefix.length);
    final extras = ref.read(weddingExtrasByCategoryProvider(cat.id));
    final meeting = extras.meetings.where((m) => m.id == meetingId).firstOrNull;
    if (meeting != null) {
      return (category: cat, meeting: meeting);
    }
  }
  return null;
}

({Category category, WeddingItem item})? _findProjectedWeddingItem(
  WidgetRef ref,
  String eventId,
) {
  if (!eventId.startsWith('cal-wedding-') ||
      eventId.startsWith('cal-wedding-meet-')) {
    return null;
  }
  final activeWeddings = ref
      .read(categoryListProvider)
      .where((c) => !c.isDeleted && c.categoryKey == 'wedding');
  for (final cat in activeWeddings) {
    final prefix = 'cal-wedding-${cat.id}-';
    if (!eventId.startsWith(prefix)) continue;
    final itemId = eventId.substring(prefix.length);
    final items = ref.read(weddingListByCategoryProvider(cat.id));
    final item = items.where((i) => i.id == itemId).firstOrNull;
    if (item != null) {
      return (category: cat, item: item);
    }
  }
  return null;
}

({Category category, Map<String, dynamic> routineJson, String routineId})?
    _findProjectedRoutine(WidgetRef ref, String eventId) {
  if (!eventId.startsWith('cal-routine-')) return null;
  final activeRoutines = ref
      .read(categoryListProvider)
      .where((c) => !c.isDeleted && c.categoryKey == 'routine');
  for (final cat in activeRoutines) {
    final prefix = 'cal-routine-${cat.id}-';
    if (!eventId.startsWith(prefix)) continue;
    final tail = eventId.substring(prefix.length);
    final rawList = cat.metadata?['routines'];
    if (rawList is! List) continue;
    for (final raw in rawList) {
      if (raw is! Map) continue;
      final map = Map<String, dynamic>.from(raw);
      final rId = map['id']?.toString() ?? '';
      if (rId.isNotEmpty && tail.startsWith('$rId-')) {
        return (category: cat, routineJson: map, routineId: rId);
      }
    }
  }
  return null;
}

({GroupMeetingScheduleItem schedule, Category? category})?
    _findProjectedGroupSchedule(WidgetRef ref, String eventId) {
  if (!eventId.startsWith('cal-group-')) return null;
  final schedId = eventId.substring('cal-group-'.length);
  final sched = ref
      .read(groupScheduleListProvider)
      .where((s) => s.id == schedId)
      .firstOrNull;
  if (sched == null) return null;
  final group = ref
      .read(groupListProvider)
      .where((g) => g.id == sched.groupId)
      .firstOrNull;
  final cats = ref.read(categoryListProvider).where((c) => !c.isDeleted);
  final cat = cats.where((c) => c.id == group?.categoryId).firstOrNull ??
      cats.where((c) => c.categoryKey == 'group').firstOrNull;
  return (schedule: sched, category: cat);
}

/// 개인 캘린더([CalendarEvent]) 꾹 누르기(Long Press) 퀵 액션 전체 흐름
Future<void> handlePersonalCalendarEventLongPress(
  BuildContext context,
  WidgetRef ref,
  CalendarEvent ev,
) async {
  final planItems = ref.read(planListProvider);
  final lookupId = ev.planItemId ?? ev.id;
  PlanItem? matchedPlan;
  for (final item in planItems) {
    if (item.id == lookupId) {
      matchedPlan = item;
      break;
    }
  }

  final isTravelLinked = ev.id.startsWith('cal-trip-');
  final isHobbyLinked = ev.id.startsWith('cal-hobby-');
  final isWeddingProjected = ev.id.startsWith('cal-wedding-');
  final isRoutineProjected = ev.id.startsWith('cal-routine-');
  final isGroupProjected = ev.id.startsWith('cal-group-');
  final linkedMeta = _findLinkedCategoryEntry(
    ref,
    lookupId,
    categoryInstanceId: matchedPlan?.categoryInstanceId,
  );
  final hasRoomLinks = matchedPlan != null && matchedPlan.roomLinks.isNotEmpty;
  final hasExternalSync = matchedPlan != null &&
      (matchedPlan.calendarSync.google || matchedPlan.calendarSync.naver);
  final hasLinkedTargets = isTravelLinked ||
      isHobbyLinked ||
      isWeddingProjected ||
      isRoutineProjected ||
      isGroupProjected ||
      linkedMeta != null ||
      hasRoomLinks ||
      hasExternalSync ||
      (matchedPlan?.categoryInstanceId != null);

  final effectiveStart = matchedPlan?.date ?? ev.date;
  final effectiveEnd = matchedPlan?.endDate ?? ev.endDate;
  final isAllDay = matchedPlan != null
      ? (matchedPlan.isAllDay || matchedPlan.deadlineTime == null)
      : ev.time == null;

  String? badgeLabel;
  if (hasRoomLinks) {
    badgeLabel = '모임 연동';
  } else if (isTravelLinked ||
      isHobbyLinked ||
      isWeddingProjected ||
      isRoutineProjected ||
      isGroupProjected ||
      linkedMeta != null) {
    badgeLabel = '카테고리 연결';
  }

  final canDirectMutate = matchedPlan != null ||
      isTravelLinked ||
      isHobbyLinked ||
      isWeddingProjected ||
      isRoutineProjected ||
      isGroupProjected;

  final action = await showEventQuickActionSheet(
    context,
    summary: EventQuickActionSummary(
      title: matchedPlan?.title ?? ev.title,
      dateLabel: formatEventDateLabel(effectiveStart, effectiveEnd),
      timeLabel: formatEventTimeLabel(
        isAllDay: isAllDay,
        startTime: matchedPlan?.deadlineTime,
        endTime: matchedPlan?.endDeadlineTime,
        fallbackTimeStr: ev.time,
      ),
      accentColor: _parseHexColor(ev.colorHex),
      badgeLabel: badgeLabel,
      canMove: matchedPlan != null,
      canCopy: true,
      canDuplicate: true,
      canDelete: canDirectMutate,
      moveDisabledReason:
          matchedPlan == null ? '해당 카테고리 상세 화면에서 날짜를 변경해 주세요.' : null,
      deleteDisabledReason:
          !canDirectMutate ? '기본 예시 일정은 삭제할 수 없어요.' : null,
    ),
  );

  if (action == null || !context.mounted) return;

  switch (action) {
    case EventQuickAction.move:
      if (matchedPlan == null) return;
      final picked = await showMultiDateCalendarPickerSheet(
        context,
        initialMonth: matchedPlan.date,
        sourceDate: matchedPlan.date,
        eventTitle: matchedPlan.title,
        isMultiSelect: false,
      );
      if (picked == null || picked.isEmpty || !context.mounted) return;
      await movePersonalPlanItem(
        ref,
        item: matchedPlan,
        targetDate: picked.first,
      );
      if (!context.mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text(
            "'${matchedPlan.title}' 일정을 ${picked.first.month}월 ${picked.first.day}일로 이동했어요.",
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
      break;

    case EventQuickAction.copy:
      final template = matchedPlan ??
          PlanItem(
            id: 'tmp-${ev.id}',
            title: ev.title,
            date: _dateOnly(ev.date),
            endDate: ev.endDate,
            categoryKey: ev.categoryKey,
            isAllDay: ev.time == null,
            deadlineTime: _parseTimeOfDay(ev.time),
          );
      final existingDates = ref
          .read(planListProvider)
          .where((p) =>
              p.title == template.title && p.categoryKey == template.categoryKey)
          .map((p) => _dateOnly(p.date))
          .toSet();
      final pickedDates = await showMultiDateCalendarPickerSheet(
        context,
        initialMonth: template.date,
        sourceDate: template.date,
        eventTitle: template.title,
        existingDates: existingDates,
        isMultiSelect: true,
      );
      if (pickedDates == null || pickedDates.isEmpty || !context.mounted) return;
      final created = await copyPersonalPlanItemToDates(
        ref,
        template: template,
        targetDates: pickedDates,
      );
      if (!context.mounted) return;
      final skipped = pickedDates.length - created.length;
      final msg = created.isEmpty
          ? '선택한 날짜에 이미 동일한 일정이 있어 복사하지 않았어요.'
          : (skipped > 0
              ? '${created.length}개 날짜에 일정을 복사했어요. (중복 $skipped건 제외)'
              : '${created.length}개 날짜에 일정을 복사했어요.');
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
      );
      break;

    case EventQuickAction.duplicate:
      final template = matchedPlan ??
          PlanItem(
            id: 'tmp-${ev.id}',
            title: ev.title,
            date: _dateOnly(ev.date),
            endDate: ev.endDate,
            categoryKey: ev.categoryKey,
            isAllDay: ev.time == null,
            deadlineTime: _parseTimeOfDay(ev.time),
          );
      final duplicated = await duplicatePersonalPlanItem(ref, template: template);
      if (!context.mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text("'${duplicated.title}' 일정을 같은 날짜에 복제했어요."),
          behavior: SnackBarBehavior.floating,
          action: SnackBarAction(
            label: '편집',
            onPressed: () {
              if (!context.mounted) return;
              showAddEventBottomSheet(
                context,
                categoryKey: duplicated.categoryKey,
                categoryInstanceId: duplicated.categoryInstanceId,
                initialDate: duplicated.date,
                existingItem: duplicated,
              );
            },
          ),
        ),
      );
      break;

    case EventQuickAction.delete:
      final targets = _buildPersonalDeleteTargets(
        ref,
        event: ev,
        matchedPlan: matchedPlan,
        hasLinkedCategory: hasLinkedTargets,
      );
      SmartDeleteSelection? selection;
      if (targets.length > 1) {
        selection = await showSmartDeleteConfirmationSheet(
          context,
          itemTitle: matchedPlan?.title ?? ev.title,
          targets: targets,
        );
        if (selection == null || !context.mounted) return;
      } else {
        final confirmed = await _confirmDeleteDialog(
          context,
          title: matchedPlan?.title ?? ev.title,
          hasLinkedSources: hasLinkedTargets,
        );
        if (!confirmed || !context.mounted) return;
      }
      await deletePersonalCalendarEvent(
        ref,
        event: ev,
        matchedPlan: matchedPlan,
        selection: selection,
      );
      if (!context.mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(
          content: Text('선택한 항목이 휴지통으로 이동되었습니다. (15일 이내 개별 복원 가능)'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      break;
  }
}

/// 개인 일정 이동 (날짜·종료일 span 유지 + 모임방 미러 동기화 + 홈 위젯 갱신)
Future<PlanItem> movePersonalPlanItem(
  WidgetRef ref, {
  required PlanItem item,
  required DateTime targetDate,
}) async {
  final oldStart = _dateOnly(item.date);
  final newStart = _dateOnly(targetDate);
  final delta = newStart.difference(oldStart);
  final movedEnd = item.endDate != null ? _dateOnly(item.endDate!).add(delta) : null;

  final moved = item.copyWith(
    date: newStart,
    endDate: movedEnd,
  );
  ref.read(planListProvider.notifier).updateItem(moved);

  // 모임방 미러(온라인 `rp_...` 포함) 동기화 이동
  if (item.roomLinks.isNotEmpty) {
    final myProfile = ref.read(currentUserProfileProvider);
    ref.read(scheduleRoomsProvider.notifier).syncPlanMirrorsForEdit(
          item: moved,
          authorUid: myProfile.uid,
          previousRoomIds: item.roomLinks.toSet(),
          previousTitle: item.title,
          previousDate: item.date,
        );
  }

  unawaited(_syncHomeWidgets(ref));
  return moved;
}

/// 개인 일정 다중 날짜 일괄 복사 (중복 생성 방지 + 모임 연동 복사 + 홈 위젯 갱신)
Future<List<PlanItem>> copyPersonalPlanItemToDates(
  WidgetRef ref, {
  required PlanItem template,
  required List<DateTime> targetDates,
}) async {
  final uniqueDates = targetDates.map(_dateOnly).toSet().toList()..sort();
  final existing = ref.read(planListProvider);
  final oldStart = _dateOnly(template.date);
  final span = template.endDate != null
      ? _dateOnly(template.endDate!).difference(oldStart)
      : null;

  final created = <PlanItem>[];

  for (final target in uniqueDates) {
    if (_hasDuplicatePlanOnDate(existing, template, target)) continue;
    final copied = PlanItem(
      id: generateCompactId('plan'),
      title: template.title,
      date: target,
      endDate: span != null ? target.add(span) : null,
      categoryKey: template.categoryKey,
      categoryInstanceId: template.categoryInstanceId,
      displayMode: template.displayMode,
      repeatConfig: RepeatConfig.none,
      calendarSync: template.calendarSync,
      reminder: template.reminder,
      kanbanStatus: template.kanbanStatus,
      priority: template.priority,
      deadlineTime: template.deadlineTime,
      endDeadlineTime: template.endDeadlineTime,
      isAllDay: template.isAllDay,
      photoUrl: template.photoUrl,
      roomLinks: template.roomLinks,
    );
    created.add(copied);
  }

  if (created.isNotEmpty) {
    ref.read(planListProvider.notifier).addItems(created);
    if (template.roomLinks.isNotEmpty) {
      final myProfile = ref.read(currentUserProfileProvider);
      final roomNotifier = ref.read(scheduleRoomsProvider.notifier);
      for (final item in created) {
        roomNotifier.syncPlanMirrorsForEdit(
          item: item,
          authorUid: myProfile.uid,
          previousRoomIds: const {},
        );
      }
    }
    unawaited(_syncHomeWidgets(ref));
  }
  return created;
}

/// 개인 일정 같은 날짜 즉시 복제 (1개 생성 + 모임방 미러 동기화 + 홈 위젯 갱신)
Future<PlanItem> duplicatePersonalPlanItem(
  WidgetRef ref, {
  required PlanItem template,
}) async {
  final duplicated = PlanItem(
    id: generateCompactId('plan'),
    title: template.title,
    date: _dateOnly(template.date),
    endDate: template.endDate != null ? _dateOnly(template.endDate!) : null,
    categoryKey: template.categoryKey,
    categoryInstanceId: template.categoryInstanceId,
    displayMode: template.displayMode,
    repeatConfig: RepeatConfig.none,
    calendarSync: template.calendarSync,
    reminder: template.reminder,
    kanbanStatus: template.kanbanStatus,
    priority: template.priority,
    deadlineTime: template.deadlineTime,
    endDeadlineTime: template.endDeadlineTime,
    isAllDay: template.isAllDay,
    photoUrl: template.photoUrl,
    roomLinks: template.roomLinks,
  );
  ref.read(planListProvider.notifier).addItem(duplicated);
  if (duplicated.roomLinks.isNotEmpty) {
    final myProfile = ref.read(currentUserProfileProvider);
    ref.read(scheduleRoomsProvider.notifier).syncPlanMirrorsForEdit(
          item: duplicated,
          authorUid: myProfile.uid,
          previousRoomIds: const {},
        );
  }
  unawaited(_syncHomeWidgets(ref));
  return duplicated;
}

/// 개인 캘린더 일정 삭제 시 연동 범위를 분석해 스마트 체크박스 타깃 목록을 생성한다.
///
/// - `sharedPartnerOrCompanions`는 항상 `initialSelected: false`(기본 해제 — 내 것만 삭제)
///   안전 원칙을 유지한다.
List<SmartDeleteTarget> _buildPersonalDeleteTargets(
  WidgetRef ref, {
  required CalendarEvent event,
  PlanItem? matchedPlan,
  required bool hasLinkedCategory,
}) {
  final lookupId = matchedPlan?.id ?? event.planItemId ?? event.id;
  final metaMatch = _findLinkedCategoryEntry(
    ref,
    lookupId,
    categoryInstanceId: matchedPlan?.categoryInstanceId,
  );
  final trip = event.id.startsWith('cal-trip-')
      ? ref
          .read(travelTripListProvider)
          .where((t) => t.id == event.id.substring('cal-trip-'.length))
          .firstOrNull
      : null;
  final hobbySched = event.id.startsWith('cal-hobby-')
      ? ref
          .read(hobbyScheduleListProvider)
          .where((s) => s.id == event.id.substring('cal-hobby-'.length))
          .firstOrNull
      : null;
  final wedMeetingMatch = _findProjectedWeddingMeeting(ref, event.id);
  final wedItemMatch = _findProjectedWeddingItem(ref, event.id);
  final routineMatch = _findProjectedRoutine(ref, event.id);
  final groupMatch = _findProjectedGroupSchedule(ref, event.id);

  final catId = metaMatch?.category.id ??
      wedMeetingMatch?.category.id ??
      wedItemMatch?.category.id ??
      routineMatch?.category.id ??
      groupMatch?.category?.id ??
      matchedPlan?.categoryInstanceId ??
      trip?.categoryId;
  final matchedCat = catId == null || catId.isEmpty
      ? null
      : ref.read(categoryListProvider).where((c) => c.id == catId).firstOrNull;

  final targets = <SmartDeleteTarget>[
    const SmartDeleteTarget(
      scope: DeleteTargetScope.personalCalendar,
      title: '내 캘린더',
      subtitle: '캘린더 일정에서 제거하고 내 휴지통으로 이동해요',
      initialSelected: true,
    ),
  ];

  final hasDomainCategory = trip != null ||
      hobbySched != null ||
      wedMeetingMatch != null ||
      wedItemMatch != null ||
      routineMatch != null ||
      groupMatch != null ||
      metaMatch != null ||
      (hasLinkedCategory &&
          matchedCat != null &&
          matchedCat.categoryKey != 'plan');
  if (hasDomainCategory) {
    final catLabel = matchedCat?.name ??
        (trip != null
            ? '여행'
            : hobbySched != null
                ? '취미'
                : wedMeetingMatch != null || wedItemMatch != null
                    ? '결혼 준비'
                    : routineMatch != null
                        ? '루틴'
                        : groupMatch != null
                            ? '모임'
                            : '연결된 카테고리');
    targets.add(
      SmartDeleteTarget(
        scope: DeleteTargetScope.linkedCategory,
        title: '연결된 카테고리 ($catLabel)',
        subtitle: '카테고리 내부 목록에서도 제거하며 휴지통에서 개별 복원 가능해요',
        initialSelected: true,
      ),
    );
  }

  final hasRoomMirror = (matchedPlan != null &&
          matchedPlan.roomLinks.isNotEmpty) ||
      (trip != null &&
          trip.linkedRoomId != null &&
          trip.linkedRoomId!.isNotEmpty);
  if (hasRoomMirror) {
    targets.add(
      const SmartDeleteTarget(
        scope: DeleteTargetScope.roomShared,
        title: '모임 공유 일정',
        subtitle: '연결된 모임 캘린더의 공유 일정도 별도 휴지통으로 이동해요',
        initialSelected: false,
      ),
    );
  }

  final partnerLink = (matchedCat != null)
      ? ref.read(friendSystemProvider.notifier).resolvePartnerLink(
            categoryKey: matchedCat.categoryKey,
            categoryId: matchedCat.id,
            categoryMetadata: matchedCat.metadata,
          )
      : (matchedPlan != null
          ? ref.read(friendSystemProvider.notifier).resolvePartnerLink(
                categoryKey: matchedPlan.categoryKey,
                categoryId: matchedPlan.categoryInstanceId,
              )
          : null);
  final hasSharedOthers =
      (trip != null && trip.companionUserIds.isNotEmpty) || partnerLink != null;
  if (hasSharedOthers) {
    final othersLabel = trip != null && trip.companionNames.isNotEmpty
        ? trip.companionNames.join(', ')
        : (partnerLink?.partner.nickname ?? '상대방/동행인');
    targets.add(
      SmartDeleteTarget(
        scope: DeleteTargetScope.sharedPartnerOrCompanions,
        title: '상대방/동행인($othersLabel)에게서도 함께 삭제',
        subtitle: '해제하면 내 것만 삭제(공유 격리)되고 상대방 데이터는 그대로 유지돼요',
        initialSelected: false,
      ),
    );
  }

  return targets;
}

/// 개인 일정 삭제 — 선택된 범위별 개별 휴지통 보관(15일) + 공유 격리(내 것만 삭제 기본) + 홈 위젯 갱신
Future<void> deletePersonalCalendarEvent(
  WidgetRef ref, {
  required CalendarEvent event,
  PlanItem? matchedPlan,
  SmartDeleteSelection? selection,
}) async {
  final lookupId = matchedPlan?.id ?? event.planItemId ?? event.id;
  final metaMatch = _findLinkedCategoryEntry(
    ref,
    lookupId,
    categoryInstanceId: matchedPlan?.categoryInstanceId,
  );
  final myUid = ref.read(friendSystemProvider).myProfile.id;
  final trashService = ref.read(trashServiceProvider);

  final delCal = selection?.deletePersonalCalendar ?? true;
  final delCat = selection?.deleteLinkedCategory ?? true;
  final delRoom = selection?.deleteRoomShared ?? true;
  final delOthers = selection?.deleteForSharedOthers ?? false;

  if (event.id.startsWith('cal-trip-')) {
    final tripId = event.id.substring('cal-trip-'.length);
    final trip = ref
        .read(travelTripListProvider)
        .where((t) => t.id == tripId)
        .firstOrNull;
    if (trip != null && (delCat || delCal)) {
      trashService.trashTravelTrip(
        trip: trip,
        ownerUserId: myUid,
        deleteForCompanions: delOthers,
        deleteRoomMirrors: delRoom,
      );
    }
  } else if (event.id.startsWith('cal-hobby-')) {
    final schedId = event.id.substring('cal-hobby-'.length);
    final sched = ref
        .read(hobbyScheduleListProvider)
        .where((s) => s.id == schedId)
        .firstOrNull;
    if (sched != null && (delCat || delCal)) {
      trashService.trashHobbySchedule(
        schedule: sched,
        ownerUserId: myUid,
      );
    }
  } else if (event.id.startsWith('cal-wedding-meet-')) {
    final wedMeet = _findProjectedWeddingMeeting(ref, event.id);
    if (wedMeet != null && (delCat || delCal)) {
      trashService.trashWeddingMeeting(
        categoryId: wedMeet.category.id,
        meeting: wedMeet.meeting,
        ownerUserId: myUid,
        detachedFromShared: !delOthers,
      );
      if (delOthers) {
        final partnerLink =
            ref.read(friendSystemProvider.notifier).resolvePartnerLink(
                  categoryKey: 'wedding',
                  categoryId: wedMeet.category.id,
                  categoryMetadata: wedMeet.category.metadata,
                );
        if (partnerLink != null) {
          ref.read(friendSystemProvider.notifier).syncSharedCalendarEvent(
                eventId: 'shared-del-wed-meet-${wedMeet.meeting.id}',
                categoryKey: 'wedding',
                categoryId: wedMeet.category.id,
                title: wedMeet.meeting.title,
                startDate: wedMeet.meeting.meetingDate ?? event.date,
                sourceType: 'shared_event_delete',
                targetUids: [partnerLink.partner.id],
                targetNames: [partnerLink.partner.nickname],
                explicitRoomId: partnerLink.roomId,
              );
        }
      }
    }
  } else if (event.id.startsWith('cal-wedding-')) {
    final wedItem = _findProjectedWeddingItem(ref, event.id);
    if (wedItem != null && (delCat || delCal)) {
      trashService.trashWeddingItem(
        categoryId: wedItem.category.id,
        item: wedItem.item,
        ownerUserId: myUid,
        detachedFromShared: !delOthers,
      );
      if (delOthers) {
        final partnerLink =
            ref.read(friendSystemProvider.notifier).resolvePartnerLink(
                  categoryKey: 'wedding',
                  categoryId: wedItem.category.id,
                  categoryMetadata: wedItem.category.metadata,
                );
        if (partnerLink != null) {
          ref.read(friendSystemProvider.notifier).syncSharedCalendarEvent(
                eventId: 'shared-del-wed-${wedItem.item.id}',
                categoryKey: 'wedding',
                categoryId: wedItem.category.id,
                title: wedItem.item.title,
                startDate: wedItem.item.targetDate ?? event.date,
                sourceType: 'shared_event_delete',
                targetUids: [partnerLink.partner.id],
                targetNames: [partnerLink.partner.nickname],
                explicitRoomId: partnerLink.roomId,
              );
        }
      }
    }
  } else if (event.id.startsWith('cal-routine-')) {
    final routineMatch = _findProjectedRoutine(ref, event.id);
    if (routineMatch != null && (delCat || delCal)) {
      final meta =
          Map<String, dynamic>.from(routineMatch.category.metadata ?? {});
      final list = List<dynamic>.from(meta['routines'] as List? ?? const []);
      list.removeWhere(
        (e) => e is Map && e['id']?.toString() == routineMatch.routineId,
      );
      meta['routines'] = list;
      ref
          .read(categoryListProvider.notifier)
          .updateCategory(routineMatch.category.copyWith(metadata: meta));
      trashService.trashCategoryEntry(
        type: TrashEntityType.routine,
        category: routineMatch.category,
        metaKey: 'routines',
        entry: routineMatch.routineJson,
        title: routineMatch.routineJson['title']?.toString() ?? event.title,
        ownerUserId: myUid,
        detachedFromShared: !delOthers,
      );
      if (delRoom) {
        final rawLinks = routineMatch.routineJson['roomLinks'];
        final roomIds = rawLinks is List
            ? rawLinks.map((e) => e.toString()).where((e) => e.isNotEmpty).toSet()
            : <String>{};
        if (roomIds.isNotEmpty) {
          ref.read(scheduleRoomsProvider.notifier).removePlanMirrorsFromRooms(
                planId: routineMatch.routineId,
                roomIds: roomIds,
                authorUid: myUid,
                title: routineMatch.routineJson['title']?.toString() ?? event.title,
              );
        }
      }
    }
  } else if (event.id.startsWith('cal-group-')) {
    final grpMatch = _findProjectedGroupSchedule(ref, event.id);
    if (grpMatch != null && (delCat || delCal)) {
      trashService.trashGroupSchedule(
        schedule: grpMatch.schedule,
        ownerUserId: myUid,
      );
    }
  } else if (metaMatch != null) {
    if (delCat) {
      // 카테고리 metadata 항목 삭제 + 미러 PlanItem 선택적 정리 (15일 휴지통 개별 복구 지원)
      final meta = Map<String, dynamic>.from(metaMatch.category.metadata ?? {});
      final list =
          List<dynamic>.from(meta[metaMatch.metaKey] as List? ?? const []);
      list.removeWhere(
        (e) => e is Map && e['id']?.toString() == metaMatch.entryId,
      );
      meta[metaMatch.metaKey] = list;
      ref
          .read(categoryListProvider.notifier)
          .updateCategory(metaMatch.category.copyWith(metadata: meta));

      final mirrorIds = <String>{
        lookupId,
        metaMatch.entryId,
        if (metaMatch.metaKey == 'exams') ...[
          for (final s in (metaMatch.entryJson['stages'] as List? ?? const []))
            if (s is Map && s['id'] != null) 'exam-plan-${s['id']}',
          for (final s
              in (metaMatch.entryJson['subjects'] as List? ?? const []))
            if (s is Map && s['id'] != null) 'exam-plan-${s['id']}',
        ],
      };

      trashService.trashCategoryEntry(
        type: metaMatch.trashType,
        category: metaMatch.category,
        metaKey: metaMatch.metaKey,
        entry: metaMatch.entryJson,
        title: matchedPlan?.title ?? event.title,
        mirrorPlanIds: delCal ? mirrorIds : const {},
        ownerUserId: myUid,
        detachedFromShared: !delOthers,
      );
    } else if (delCal && matchedPlan != null) {
      trashService.trashPlanSeparately(
        plan: matchedPlan,
        ownerUserId: myUid,
        detachedFromShared: true,
      );
    }

    if (delRoom && matchedPlan != null && matchedPlan.roomLinks.isNotEmpty) {
      _trashRoomMirrorsForPlan(
        ref,
        plan: matchedPlan,
        ownerUserId: myUid,
        detachedFromShared: !delOthers,
      );
    }
  } else if (matchedPlan != null) {
    if (delCal || delCat) {
      trashService.trashPlanSeparately(
        plan: matchedPlan,
        ownerUserId: myUid,
        detachedFromShared: !delRoom && !delOthers,
      );
    }

    if (delRoom && matchedPlan.roomLinks.isNotEmpty) {
      _trashRoomMirrorsForPlan(
        ref,
        plan: matchedPlan,
        ownerUserId: myUid,
        detachedFromShared: !delOthers,
      );
    }

    if (delOthers) {
      final partnerLink =
          ref.read(friendSystemProvider.notifier).resolvePartnerLink(
                categoryKey: matchedPlan.categoryKey,
                categoryId: matchedPlan.categoryInstanceId,
              );
      if (partnerLink != null) {
        ref.read(friendSystemProvider.notifier).syncSharedCalendarEvent(
              eventId: 'shared-del-${matchedPlan.id}',
              categoryKey: matchedPlan.categoryKey,
              categoryId:
                  matchedPlan.categoryInstanceId ?? matchedPlan.categoryKey,
              title: matchedPlan.title,
              startDate: matchedPlan.date,
              endDate: matchedPlan.endDate,
              sourceType: 'shared_event_delete',
              targetUids: [partnerLink.partner.id],
              targetNames: [partnerLink.partner.nickname],
              explicitRoomId: partnerLink.roomId,
            );
      }
    }
  }

  // 홈 위젯에 고정돼 있던 항목이라면 고정 해제 후 네이티브 위젯까지 비동기 즉시 동기화
  if (delCal || delCat) {
    final widgetSettings = ref.read(homeWidgetSettingsProvider);
    final pinnedId =
        widgetSettings.planId ?? widgetSettings.themeConfig.pinnedItemId;
    if (pinnedId == lookupId || pinnedId == event.id) {
      await ref.read(homeWidgetSettingsProvider.notifier).selectPlan(null);
    }
  }
  unawaited(_syncHomeWidgets(ref));
}

void _trashRoomMirrorsForPlan(
  WidgetRef ref, {
  required PlanItem plan,
  required String ownerUserId,
  required bool detachedFromShared,
}) {
  final legacyMirrorId = 'room-plan-${plan.id}';
  final rooms = ref.read(scheduleRoomsProvider);
  final roomNotifier = ref.read(scheduleRoomsProvider.notifier);
  final trashService = ref.read(trashServiceProvider);
  for (final roomId in plan.roomLinks) {
    final room = rooms.where((r) => r.id == roomId).firstOrNull;
    if (room == null) continue;
    final mappedId = roomNotifier.mirrorEventIdFor(plan.id, roomId);
    final matchedEvents = room.events.where(
      (e) =>
          (mappedId != null && e.id == mappedId) ||
          e.id == legacyMirrorId ||
          e.linkedEntityId == plan.id,
    );
    for (final roomEv in matchedEvents.toList()) {
      trashService.trashRoomEventSeparately(
        roomId: roomId,
        event: roomEv,
        ownerUserId: ownerUserId,
        detachedFromShared: detachedFromShared,
      );
    }
  }
  roomNotifier.removePlanMirrorsFromRooms(
    planId: plan.id,
    roomIds: plan.roomLinks.toSet(),
    authorUid: ownerUserId,
    title: plan.title,
    date: plan.date,
  );
}

/// 모임(공유방) 캘린더 일정 꾹 누르기(Long Press) 퀵 액션 전체 흐름
Future<void> handleRoomCalendarEventLongPress(
  BuildContext context,
  WidgetRef ref, {
  required ScheduleRoom room,
  required RoomSharedEvent event,
  required RoomMember myMember,
  bool fromMyCalendar = false,
}) async {
  // 내 개인 캘린더에서 공유된 'mycal-*' 일정은 원본 PlanItem 기준으로 처리
  if (fromMyCalendar && event.id.startsWith('mycal-')) {
    final planId = event.id.substring('mycal-'.length);
    final matched = ref
        .read(planListProvider)
        .where((p) => p.id == planId)
        .firstOrNull;
    if (matched != null) {
      await handlePersonalCalendarEventLongPress(
        context,
        ref,
        CalendarEvent(
          id: matched.id,
          planItemId: matched.id,
          date: matched.date,
          endDate: matched.endDate,
          title: matched.title,
          time: matched.deadlineTime == null
              ? null
              : '${matched.deadlineTime!.hour.toString().padLeft(2, '0')}:${matched.deadlineTime!.minute.toString().padLeft(2, '0')}',
          source: 'personal',
          colorHex: room.sharedEventColorHex,
          categoryKey: matched.categoryKey,
        ),
      );
      return;
    }
  }

  final canModify = canModifyRoomEvent(event, myMember);
  final author = room.members
      .where((m) => m.uid == event.authorUid)
      .firstOrNull;
  final accentHex = event.isEffectiveSharedGroupEvent
      ? room.sharedEventColorHex
      : (author?.colorHex ?? room.sharedEventColorHex);

  final action = await showEventQuickActionSheet(
    context,
    summary: EventQuickActionSummary(
      title: event.title,
      dateLabel: formatEventDateLabel(event.date, event.endDate),
      timeLabel: formatEventTimeLabel(
        isAllDay: event.isAllDay || event.time == null,
        fallbackTimeStr: event.time,
      ),
      accentColor: _parseHexColor(accentHex),
      badgeLabel: event.isEffectiveSharedGroupEvent ? '공통 모임' : (author?.name ?? '모임 일정'),
      canMove: canModify,
      canCopy: true,
      canDuplicate: true,
      canDelete: canModify,
      moveDisabledReason:
          canModify ? null : '작성자 또는 방장·부방장만 이동할 수 있어요.',
      deleteDisabledReason:
          canModify ? null : '작성자 또는 방장·부방장만 삭제할 수 있어요.',
    ),
  );

  if (action == null || !context.mounted) return;

  final roomNotifier = ref.read(scheduleRoomsProvider.notifier);

  switch (action) {
    case EventQuickAction.move:
      if (!canModify) return;
      final picked = await showMultiDateCalendarPickerSheet(
        context,
        initialMonth: event.date,
        sourceDate: event.date,
        eventTitle: event.title,
        isMultiSelect: false,
      );
      if (picked == null || picked.isEmpty || !context.mounted) return;
      roomNotifier.moveRoomEvent(
        roomId: room.id,
        original: event,
        targetDate: picked.first,
      );
      if (!context.mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text(
            "'${event.title}' 모임 일정을 ${picked.first.month}월 ${picked.first.day}일로 이동했어요.",
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
      break;

    case EventQuickAction.copy:
      final existingDates = room.events
          .where((e) => e.title == event.title)
          .map((e) => _dateOnly(e.date))
          .toSet();
      final pickedDates = await showMultiDateCalendarPickerSheet(
        context,
        initialMonth: event.date,
        sourceDate: event.date,
        eventTitle: event.title,
        existingDates: existingDates,
        isMultiSelect: true,
      );
      if (pickedDates == null || pickedDates.isEmpty || !context.mounted) return;
      final created = copyRoomEventToDates(
        ref,
        room: room,
        template: event,
        actorUid: myMember.uid,
        targetDates: pickedDates,
      );
      if (!context.mounted) return;
      final skipped = pickedDates.length - created.length;
      final msg = created.isEmpty
          ? '선택한 날짜에 이미 동일한 모임 일정이 있어 복사하지 않았어요.'
          : (skipped > 0
              ? '${created.length}개 날짜에 모임 일정을 복사했어요. (중복 $skipped건 제외)'
              : '${created.length}개 날짜에 모임 일정을 복사했어요.');
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
      );
      break;

    case EventQuickAction.duplicate:
      duplicateRoomEvent(
        ref,
        roomId: room.id,
        template: event,
        actorUid: myMember.uid,
      );
      if (!context.mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text("'${event.title}' 모임 일정을 같은 날짜에 복제했어요."),
          behavior: SnackBarBehavior.floating,
        ),
      );
      break;

    case EventQuickAction.delete:
      if (!canModify) return;
      await confirmAndDeleteRoomEvent(
        context,
        ref,
        room: room,
        event: event,
      );
      break;
  }
}

/// 모임 일정 삭제 공용 흐름 (롱프레스 삭제 & 카드 우상단 휴지통 아이콘 공통)
///
/// 연동된 개인 캘린더·카테고리 또는 다른 멤버가 있으면 [showSmartDeleteConfirmationSheet]를
/// 띄우고, 단독 일정일 때도 확인 다이얼로그를 거친 뒤 휴지통으로 이동한다.
Future<bool> confirmAndDeleteRoomEvent(
  BuildContext context,
  WidgetRef ref, {
  required ScheduleRoom room,
  required RoomSharedEvent event,
}) async {
  final linkedPlanId = event.id.startsWith('room-plan-')
      ? event.id.substring('room-plan-'.length)
      : event.linkedEntityId;
  final linkedPlan = linkedPlanId == null
      ? null
      : ref
          .read(planListProvider)
          .where((p) => p.id == linkedPlanId)
          .firstOrNull;
  final linkedCat = event.linkedCategoryId == null ||
          event.linkedCategoryId!.isEmpty
      ? null
      : ref
          .read(categoryListProvider)
          .where((c) => c.id == event.linkedCategoryId)
          .firstOrNull;

  final roomTargets = <SmartDeleteTarget>[
    SmartDeleteTarget(
      scope: DeleteTargetScope.roomShared,
      title: '모임 공유 일정 (${room.name})',
      subtitle: '모임 캘린더에서 제거하고 휴지통으로 이동해요',
      initialSelected: true,
    ),
    if (linkedPlan != null)
      SmartDeleteTarget(
        scope: DeleteTargetScope.personalCalendar,
        title: '내 캘린더 (${linkedPlan.title})',
        subtitle: '연동된 개인 일정도 내 휴지통으로 별도 이동해요',
        initialSelected: false,
      ),
    if (linkedCat != null)
      SmartDeleteTarget(
        scope: DeleteTargetScope.linkedCategory,
        title: '연결된 카테고리 (${linkedCat.name})',
        subtitle: '개인 카테고리 연동 항목도 분리·정리해요',
        initialSelected: false,
      ),
    if (room.members.length > 1)
      const SmartDeleteTarget(
        scope: DeleteTargetScope.sharedPartnerOrCompanions,
        title: '상대방/동행인(모임 멤버)에게서도 함께 삭제',
        subtitle: '해제하면 내 화면/사본만 정리되고 상대방 데이터는 격리 유지돼요',
        initialSelected: false,
      ),
  ];

  SmartDeleteSelection? selection;
  if (roomTargets.length > 1) {
    selection = await showSmartDeleteConfirmationSheet(
      context,
      itemTitle: event.title,
      targets: roomTargets,
    );
    if (selection == null || !context.mounted) return false;
  } else {
    final confirmed = await _confirmDeleteDialog(
      context,
      title: event.title,
      hasLinkedSources: linkedPlan != null,
    );
    if (!confirmed || !context.mounted) return false;
  }

  deleteRoomEventWithTrash(
    ref,
    roomId: room.id,
    event: event,
    selection: selection,
  );
  if (context.mounted) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      const SnackBar(
        content: Text('선택한 항목이 휴지통으로 이동되었습니다. (15일 이내 개별 복원 가능)'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
  return true;
}

/// 모임 일정 다중 날짜 복사 (본인 권한 범위 내 작성자로 생성, 중복 방지)
List<RoomSharedEvent> copyRoomEventToDates(
  WidgetRef ref, {
  required ScheduleRoom room,
  required RoomSharedEvent template,
  required String actorUid,
  required List<DateTime> targetDates,
}) {
  final uniqueDates = targetDates.map(_dateOnly).toSet().toList()..sort();
  final oldStart = _dateOnly(template.date);
  final span = template.endDate != null
      ? _dateOnly(template.endDate!).difference(oldStart)
      : null;

  final baseTs = DateTime.now().microsecondsSinceEpoch;
  final created = <RoomSharedEvent>[];
  var seq = 0;

  for (final target in uniqueDates) {
    if (_hasDuplicateRoomEventOnDate(room.events, template, target)) continue;
    final copied = RoomSharedEvent(
      id: 'room-copy-${baseTs}_${seq++}',
      roomId: room.id,
      title: template.title,
      authorUid: actorUid,
      date: DateTime(
        target.year,
        target.month,
        target.day,
        template.date.hour,
        template.date.minute,
      ),
      endDate: span != null ? target.add(span) : null,
      time: template.isAllDay ? null : template.time,
      isAllDay: template.isAllDay,
      location: template.location,
      memo: template.memo,
      participantUids: template.participantUids.contains(actorUid)
          ? template.participantUids
          : [actorUid, ...template.participantUids],
      isSharedGroupEvent: template.isSharedGroupEvent,
    );
    created.add(copied);
  }

  if (created.isNotEmpty) {
    ref.read(scheduleRoomsProvider.notifier).addRoomEvents(room.id, created);
  }
  return created;
}

/// 모임 일정 같은 날짜 즉시 복제
RoomSharedEvent duplicateRoomEvent(
  WidgetRef ref, {
  required String roomId,
  required RoomSharedEvent template,
  required String actorUid,
}) {
  final duplicated = RoomSharedEvent(
    id: 'room-dup-${DateTime.now().microsecondsSinceEpoch}',
    roomId: roomId,
    title: template.title,
    authorUid: actorUid,
    date: template.date,
    endDate: template.endDate,
    time: template.isAllDay ? null : template.time,
    isAllDay: template.isAllDay,
    location: template.location,
    memo: template.memo,
    participantUids: template.participantUids.contains(actorUid)
        ? template.participantUids
        : [actorUid, ...template.participantUids],
    isSharedGroupEvent: template.isSharedGroupEvent,
  );
  ref.read(scheduleRoomsProvider.notifier).addRoomEvent(roomId, duplicated);
  return duplicated;
}

/// 모임 일정 삭제 + 선택된 범위별 독립 휴지통 보관(15일) + 상대방 격리 기본 보장
void deleteRoomEventWithTrash(
  WidgetRef ref, {
  required String roomId,
  required RoomSharedEvent event,
  SmartDeleteSelection? selection,
}) {
  final myUid = ref.read(friendSystemProvider).myProfile.id;
  final trashService = ref.read(trashServiceProvider);

  final delRoom = selection?.deleteRoomShared ?? true;
  final delCal = selection?.deletePersonalCalendar ?? false;
  final delCat = selection?.deleteLinkedCategory ?? false;
  final delOthers = selection?.deleteForSharedOthers ?? false;

  if (delRoom) {
    trashService.trashRoomEventSeparately(
      roomId: roomId,
      event: event,
      ownerUserId: myUid,
      detachedFromShared: !delOthers,
    );
  }

  if (delCal || delCat) {
    final linkedPlanId = event.id.startsWith('room-plan-')
        ? event.id.substring('room-plan-'.length)
        : event.linkedEntityId;
    if (linkedPlanId != null && linkedPlanId.isNotEmpty) {
      final matchedPlan = ref
          .read(planListProvider)
          .where((p) => p.id == linkedPlanId)
          .firstOrNull;
      if (matchedPlan != null) {
        trashService.trashPlanSeparately(
          plan: matchedPlan,
          ownerUserId: myUid,
          detachedFromShared: true,
        );
      }
    }
  }

  if (delOthers) {
    final room = ref
        .read(scheduleRoomsProvider)
        .where((r) => r.id == roomId)
        .firstOrNull;
    if (room != null) {
      final otherMembers = room.members.where((m) => m.uid != myUid).toList();
      if (otherMembers.isNotEmpty) {
        ref.read(friendSystemProvider.notifier).syncSharedCalendarEvent(
              eventId: 'room-ev-del-${event.id}',
              categoryKey: event.linkedCategoryKey ?? 'group',
              categoryId: event.linkedCategoryId ?? roomId,
              title: event.title,
              startDate: event.date,
              endDate: event.endDate,
              sourceType: 'room_event_delete',
              targetUids: otherMembers.map((m) => m.uid).toList(),
              targetNames: otherMembers.map((m) => m.name).toList(),
              explicitRoomId: roomId,
            );
      }
    }
  }
}

TimeOfDay? _parseTimeOfDay(String? raw) {
  if (raw == null || raw.isEmpty) return null;
  final parts = raw.split(':');
  if (parts.length != 2) return null;
  final h = int.tryParse(parts[0]);
  final m = int.tryParse(parts[1]);
  if (h == null || m == null) return null;
  return TimeOfDay(hour: h.clamp(0, 23), minute: m.clamp(0, 59));
}
