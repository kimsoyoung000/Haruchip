import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/home_widget_sync_service.dart';
import '../../../design_system/app_spacing.dart';
import '../../../design_system/app_typography.dart';
import '../../../design_system/colors.dart';
import '../../categories/logic/repeat_rule.dart';
import '../../categories/models/category.dart';
import '../../categories/providers/category_provider.dart';
import '../../hobby/providers/hobby_provider.dart';
import '../../plan/models/plan_item.dart';
import '../../plan/providers/plan_provider.dart';
import '../../shared/widgets/add_event_bottom_sheet.dart';
import '../../trash/logic/trash_service.dart';
import '../../trash/models/trash_item.dart';
import '../../trash/providers/trash_provider.dart';
import '../../travel/providers/travel_provider.dart';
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
    await HomeWidgetSyncService().syncAll(payload, force: true);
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
  String lookupId,
) {
  final categories = ref.read(categoryListProvider);
  for (final cat in categories) {
    if (cat.isDeleted) continue;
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
        if (entry.key == 'exams' && lookupId.startsWith('exam-plan-')) {
          final targetSubId = lookupId.substring('exam-plan-'.length);
          final stages = map['stages'] as List?;
          final subjects = map['subjects'] as List?;
          final hitStage = stages?.any((s) => s is Map && s['id']?.toString() == targetSubId) ?? false;
          final hitSubject = subjects?.any((s) => s is Map && s['id']?.toString() == targetSubId) ?? false;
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
          ? '연결된 카테고리/캘린더에서도 함께 삭제됩니다.\n삭제된 일정은 설정 > 휴지통에서 30일 이내에 복원할 수 있어요.'
          : "'$title' 일정을 삭제할까요?\n설정 > 휴지통에서 30일 이내에 복원할 수 있어요.");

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
  final linkedMeta = _findLinkedCategoryEntry(ref, lookupId);
  final hasRoomLinks = matchedPlan != null && matchedPlan.roomLinks.isNotEmpty;
  final hasExternalSync = matchedPlan != null &&
      (matchedPlan.calendarSync.google || matchedPlan.calendarSync.naver);
  final hasLinkedTargets = isTravelLinked ||
      isHobbyLinked ||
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
  } else if (isTravelLinked || isHobbyLinked || linkedMeta != null) {
    badgeLabel = '카테고리 연결';
  }

  final canDirectMutate = matchedPlan != null || isTravelLinked || isHobbyLinked;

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
      final confirmed = await _confirmDeleteDialog(
        context,
        title: matchedPlan?.title ?? ev.title,
        hasLinkedSources: hasLinkedTargets,
      );
      if (!confirmed || !context.mounted) return;
      await deletePersonalCalendarEvent(
        ref,
        event: ev,
        matchedPlan: matchedPlan,
      );
      if (!context.mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(
          content: Text('일정이 휴지통으로 이동되었습니다. (30일 이내 복원 가능)'),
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

  // 모임방에 'room-plan-${item.id}'로 미러링된 공유 일정도 함께 이동
  if (item.roomLinks.isNotEmpty) {
    final rooms = ref.read(scheduleRoomsProvider);
    final roomNotifier = ref.read(scheduleRoomsProvider.notifier);
    final mirrorId = 'room-plan-${item.id}';
    for (final roomId in item.roomLinks) {
      final room = rooms.where((r) => r.id == roomId).firstOrNull;
      final roomEv = room?.events.where((e) => e.id == mirrorId).firstOrNull;
      if (roomEv != null) {
        roomNotifier.moveRoomEvent(
          roomId: roomId,
          original: roomEv,
          targetDate: newStart,
        );
      }
    }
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

  final baseTs = DateTime.now().microsecondsSinceEpoch;
  final created = <PlanItem>[];
  var seq = 0;

  for (final target in uniqueDates) {
    if (_hasDuplicatePlanOnDate(existing, template, target)) continue;
    final copied = PlanItem(
      id: 'plan-copy-${baseTs}_${seq++}',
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
      for (final roomId in template.roomLinks) {
        final roomCopies = [
          for (final item in created)
            RoomSharedEvent(
              id: 'room-plan-${item.id}',
              roomId: roomId,
              title: item.title,
              authorUid: myProfile.uid,
              date: item.date,
              endDate: item.endDate,
              isAllDay: item.isAllDay || item.deadlineTime == null,
              time: item.deadlineTime == null
                  ? null
                  : '${item.deadlineTime!.hour.toString().padLeft(2, '0')}:${item.deadlineTime!.minute.toString().padLeft(2, '0')}',
              participantUids: [myProfile.uid],
            ),
        ];
        roomNotifier.addRoomEvents(roomId, roomCopies);
      }
    }
    unawaited(_syncHomeWidgets(ref));
  }
  return created;
}

/// 개인 일정 같은 날짜 즉시 복제 (1개 생성 + 홈 위젯 갱신)
Future<PlanItem> duplicatePersonalPlanItem(
  WidgetRef ref, {
  required PlanItem template,
}) async {
  final duplicated = PlanItem(
    id: 'plan-dup-${DateTime.now().microsecondsSinceEpoch}',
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
  unawaited(_syncHomeWidgets(ref));
  return duplicated;
}

/// 개인 일정 삭제 — 휴지통 보관(30일) + 연결 카테고리/모임/홈 위젯 일괄 정리
Future<void> deletePersonalCalendarEvent(
  WidgetRef ref, {
  required CalendarEvent event,
  PlanItem? matchedPlan,
}) async {
  final lookupId = matchedPlan?.id ?? event.planItemId ?? event.id;
  final metaMatch = _findLinkedCategoryEntry(ref, lookupId);

  if (event.id.startsWith('cal-trip-')) {
    final tripId = event.id.substring('cal-trip-'.length);
    final trip = ref
        .read(travelTripListProvider)
        .where((t) => t.id == tripId)
        .firstOrNull;
    if (trip != null) {
      ref.read(trashBinProvider.notifier).moveToTrash(
            TrashItem(
              id: 'trash-trip-$tripId-${DateTime.now().microsecondsSinceEpoch}',
              entityType: TrashEntityType.event,
              originalTitle: trip.destination,
              deletedAt: DateTime.now(),
              categoryKey: 'travel',
              originalData: trip.toJson(),
            ),
          );
      ref.read(travelTripListProvider.notifier).deleteTrip(tripId);
    }
  } else if (event.id.startsWith('cal-hobby-')) {
    final schedId = event.id.substring('cal-hobby-'.length);
    final sched = ref
        .read(hobbyScheduleListProvider)
        .where((s) => s.id == schedId)
        .firstOrNull;
    if (sched != null) {
      ref.read(trashBinProvider.notifier).moveToTrash(
            TrashItem(
              id: 'trash-hobby-$schedId-${DateTime.now().microsecondsSinceEpoch}',
              entityType: TrashEntityType.event,
              originalTitle: sched.title,
              deletedAt: DateTime.now(),
              categoryKey: 'hobby',
              originalData: sched.toJson(),
            ),
          );
      ref.read(hobbyScheduleListProvider.notifier).deleteSchedule(schedId);
    }
  } else if (metaMatch != null) {
    // 카테고리 metadata 항목 삭제 + 미러 PlanItem 동시 정리 (30일 휴지통 복구 지원)
    final meta = Map<String, dynamic>.from(metaMatch.category.metadata ?? {});
    final list = List<dynamic>.from(meta[metaMatch.metaKey] as List? ?? const []);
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
        for (final s in (metaMatch.entryJson['subjects'] as List? ?? const []))
          if (s is Map && s['id'] != null) 'exam-plan-${s['id']}',
      ],
    };

    ref.read(trashServiceProvider).trashCategoryEntry(
          type: metaMatch.trashType,
          category: metaMatch.category,
          metaKey: metaMatch.metaKey,
          entry: metaMatch.entryJson,
          title: matchedPlan?.title ?? event.title,
          mirrorPlanIds: mirrorIds,
        );
  } else if (matchedPlan != null) {
    ref.read(trashBinProvider.notifier).moveToTrash(
          TrashItem(
            id: 'trash-plan-${matchedPlan.id}-${DateTime.now().microsecondsSinceEpoch}',
            entityType: TrashEntityType.plan,
            originalTitle: matchedPlan.title,
            deletedAt: DateTime.now(),
            categoryKey: matchedPlan.categoryKey,
            originalData: matchedPlan.toJson(),
          ),
        );
    ref.read(planListProvider.notifier).removeItem(matchedPlan.id);

    // 모임방에 연동 미러('room-plan-${matchedPlan.id}')가 있으면 함께 정리
    if (matchedPlan.roomLinks.isNotEmpty) {
      final mirrorId = 'room-plan-${matchedPlan.id}';
      final roomNotifier = ref.read(scheduleRoomsProvider.notifier);
      final rooms = ref.read(scheduleRoomsProvider);
      for (final roomId in matchedPlan.roomLinks) {
        final hasMirror = rooms
            .where((r) => r.id == roomId)
            .expand((r) => r.events)
            .any((e) => e.id == mirrorId);
        if (hasMirror) {
          roomNotifier.removeRoomEvent(roomId, mirrorId);
        }
      }
    }
  }

  // 홈 위젯에 고정돼 있던 항목이라면 고정 해제 후 네이티브 위젯까지 즉시 동기화
  final widgetSettings = ref.read(homeWidgetSettingsProvider);
  final pinnedId = widgetSettings.planId ?? widgetSettings.themeConfig.pinnedItemId;
  if (pinnedId == lookupId || pinnedId == event.id) {
    await ref.read(homeWidgetSettingsProvider.notifier).selectPlan(null);
  }
  await _syncHomeWidgets(ref);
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
      final linkedPlanId = event.id.startsWith('room-plan-')
          ? event.id.substring('room-plan-'.length)
          : null;
      final hasLinkedPlan = linkedPlanId != null &&
          ref.read(planListProvider).any((p) => p.id == linkedPlanId);
      final confirmed = await _confirmDeleteDialog(
        context,
        title: event.title,
        hasLinkedSources: hasLinkedPlan,
        customWarning: hasLinkedPlan
            ? '연결된 카테고리/캘린더 연동 정보도 함께 정리됩니다.\n삭제된 일정은 설정 > 휴지통에서 30일 이내에 복원할 수 있어요.'
            : null,
      );
      if (!confirmed || !context.mounted) return;
      deleteRoomEventWithTrash(
        ref,
        roomId: room.id,
        event: event,
      );
      if (!context.mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(
          content: Text('모임 일정이 휴지통으로 이동되었습니다. (30일 보존)'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      break;
  }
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

/// 모임 일정 삭제 + 30일 휴지통 보관
void deleteRoomEventWithTrash(
  WidgetRef ref, {
  required String roomId,
  required RoomSharedEvent event,
}) {
  ref.read(trashBinProvider.notifier).moveToTrash(
        TrashItem(
          id: 'trash-ev-${event.id}-${DateTime.now().microsecondsSinceEpoch}',
          entityType: TrashEntityType.event,
          originalTitle: event.title,
          deletedAt: DateTime.now(),
          originalData: event.toJson(),
          roomId: roomId,
        ),
      );
  ref.read(scheduleRoomsProvider.notifier).removeRoomEvent(roomId, event.id);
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
