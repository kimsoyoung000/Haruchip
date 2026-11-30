import 'package:flutter/foundation.dart';

import '../../features/calendar/models/calendar_event.dart';
import '../../features/calendar/models/schedule_room.dart';
import '../../features/categories/models/dday_model.dart';
import '../../features/plan/models/plan_item.dart';

/// 하루칩 단일 표준 캘린더·D-Day 일정 모델 (`UnifiedScheduleItem`)
///
/// 기존 `PlanItem`(저장 원본), `CalendarEvent`(뷰 렌더링), `DDayModel`(카테고리 D-Day)
/// 3중 구조를 단일 원본 모델로 통합하고, 캘린더 화면 및 D-Day 위젯은 이 모델에서
/// 필요한 표현(Projection)을 직접 파생하여 렌더링한다.
@immutable
class UnifiedScheduleItem {
  const UnifiedScheduleItem({
    required this.id,
    this.categoryId,
    required this.title,
    required this.startDate,
    required this.endDate,
    this.isAllDay = false,
    this.labelColorHex = '#FFE699',
    this.ddayType = 'none',
    this.groupId,
    this.isCommonGroupEvent = false,
    this.categoryKey = 'plan',
    this.source = 'personal',
    this.fillLabelBackground = false,
    this.isPublic = false,
    this.planItemId,
  });

  /// 일정 고유 ID
  final String id;

  /// 소속 카테고리 UUID (없으면 공통 일정)
  final String? categoryId;

  /// 일정 제목
  final String title;

  /// 시작 일시
  final DateTime startDate;

  /// 종료 일시
  final DateTime endDate;

  /// 하루 종일 여부
  final bool isAllDay;

  /// 캘린더 라벨/칩 대표 컬러 Hex (예: '#FFE699')
  final String labelColorHex;

  /// D-Day 계산 방식 ('countdown', 'countup', 'anniversary', 'none')
  final String ddayType;

  /// 모임 일정인 경우 소속 모임 방 ID
  final String? groupId;

  /// 모임 공통 일정(2인 이상 참여) 여부
  final bool isCommonGroupEvent;

  /// 기존 캘린더 필터·소스·렌더링 호환용 메타 필드
  final String categoryKey;
  final String source;
  final bool fillLabelBackground;
  final bool isPublic;
  final String? planItemId;

  DateTime get startDateOnly =>
      DateTime(startDate.year, startDate.month, startDate.day);

  DateTime get endDateOnly {
    final endOnly = DateTime(endDate.year, endDate.month, endDate.day);
    return endOnly.isBefore(startDateOnly) ? startDateOnly : endOnly;
  }

  bool get isMultiDay => endDateOnly.isAfter(startDateOnly);

  /// 시간 텍스트 ('HH:mm'). 종일 일정이면 null.
  String? get formattedStartTime {
    if (isAllDay) return null;
    if (startDate.hour == 0 && startDate.minute == 0 && endDate == startDate) {
      return null;
    }
    return '${startDate.hour.toString().padLeft(2, '0')}:${startDate.minute.toString().padLeft(2, '0')}';
  }

  /// 기준일([now]) 대비 D-Day 일수 계산
  /// - `countdown` / `anniversary`: 목표일까지 남은 일수 (미래 양수, 오늘 0, 과거 음수)
  /// - `countup`: 시작일부터 경과 일수 (당일 1일째)
  int calculateDday([DateTime? now]) {
    final current = now ?? DateTime.now();
    final today = DateTime(current.year, current.month, current.day);
    final target = startDateOnly;
    if (ddayType == 'countup') {
      final diff = today.difference(target).inDays;
      return diff >= 0 ? diff + 1 : diff;
    }
    return target.difference(today).inDays;
  }

  /// D-Day 표시용 라벨 문자열
  String formattedDdayLabel([DateTime? now]) {
    if (ddayType == 'none') return '';
    final value = calculateDday(now);
    if (ddayType == 'countup') {
      return value >= 1 ? '$value일째' : 'D${value.abs()}';
    }
    if (value == 0) return 'D-Day';
    if (value > 0) return 'D-$value';
    return 'D+${value.abs()}';
  }

  /// 기존 캘린더 뷰 렌더링용 `CalendarEvent` 파생(Projection)
  CalendarEvent toCalendarEvent({String? explicitTime}) {
    final resolvedTime = explicitTime ?? (isAllDay ? null : formattedStartTime);
    return CalendarEvent(
      id: id,
      date: startDate,
      endDate: isMultiDay ? endDate : null,
      title: title,
      time: resolvedTime,
      source: source,
      colorHex: labelColorHex,
      categoryKey: categoryKey,
      isPublic: isPublic,
      fillLabelBackground: fillLabelBackground,
      planItemId: planItemId,
    );
  }

  /// `PlanItem` -> `UnifiedScheduleItem` 변환
  factory UnifiedScheduleItem.fromPlanItem(
    PlanItem item, {
    required String labelColorHex,
    bool fillLabelBackground = false,
  }) {
    final start = item.deadlineTime != null && !item.isAllDay
        ? DateTime(
            item.date.year,
            item.date.month,
            item.date.day,
            item.deadlineTime!.hour,
            item.deadlineTime!.minute,
          )
        : DateTime(item.date.year, item.date.month, item.date.day);

    final rawEnd = item.endDate ?? item.date;
    final end = item.endDeadlineTime != null && !item.isAllDay
        ? DateTime(
            rawEnd.year,
            rawEnd.month,
            rawEnd.day,
            item.endDeadlineTime!.hour,
            item.endDeadlineTime!.minute,
          )
        : DateTime(rawEnd.year, rawEnd.month, rawEnd.day);

    final ddayType = switch (item.displayMode) {
      DdayDisplayMode.dday => 'countdown',
      DdayDisplayMode.daysCount => 'countup',
      DdayDisplayMode.monthsCount => 'anniversary',
    };

    return UnifiedScheduleItem(
      id: item.id,
      categoryId: item.categoryInstanceId,
      title: item.title,
      startDate: start,
      endDate: end.isBefore(start) ? start : end,
      isAllDay: item.isAllDay || item.deadlineTime == null,
      labelColorHex: labelColorHex,
      ddayType: ddayType,
      groupId: item.roomLinks.isNotEmpty ? item.roomLinks.first : null,
      isCommonGroupEvent: item.roomLinks.isNotEmpty,
      categoryKey: item.categoryKey,
      source: item.calendarSync.google
          ? 'google'
          : (item.calendarSync.naver ? 'naver' : 'personal'),
      fillLabelBackground: fillLabelBackground,
      isPublic: false,
      planItemId: item.id,
    );
  }

  /// `DDayModel` -> `UnifiedScheduleItem` 변환
  factory UnifiedScheduleItem.fromDDayModel(
    DDayModel model, {
    String labelColorHex = '#FFE699',
  }) {
    final ddayType = switch (model.displayType) {
      DDayDisplayType.dday => 'countdown',
      DDayDisplayType.daysCount => 'countup',
      DDayDisplayType.monthsCount => 'anniversary',
    };
    return UnifiedScheduleItem(
      id: model.id,
      categoryId: model.categoryId.isEmpty ? null : model.categoryId,
      title: model.title,
      startDate: model.targetDate,
      endDate: model.targetDate,
      isAllDay: true,
      labelColorHex: labelColorHex,
      ddayType: ddayType,
      groupId: model.linkedGroupId,
      isCommonGroupEvent: model.linkedGroupId != null,
      categoryKey: model.categoryKey.isNotEmpty ? model.categoryKey : 'plan',
    );
  }

  /// `RoomSharedEvent` -> `UnifiedScheduleItem` 변환
  factory UnifiedScheduleItem.fromRoomSharedEvent(
    RoomSharedEvent event, {
    required String labelColorHex,
  }) {
    DateTime start = event.date;
    if (!event.isAllDay && event.time != null && event.time!.contains(':')) {
      final parts = event.time!.split(':');
      final h = int.tryParse(parts[0]) ?? 0;
      final m = int.tryParse(parts[1]) ?? 0;
      start = DateTime(event.date.year, event.date.month, event.date.day, h, m);
    }
    final end = event.endDate ?? start;
    return UnifiedScheduleItem(
      id: event.id,
      categoryId: null,
      title: event.title,
      startDate: start,
      endDate: end.isBefore(start) ? start : end,
      isAllDay: event.isAllDay || event.time == null,
      labelColorHex: labelColorHex,
      ddayType: 'none',
      groupId: event.roomId,
      isCommonGroupEvent: event.isEffectiveSharedGroupEvent,
      categoryKey: 'group',
      source: 'personal',
      fillLabelBackground: true,
    );
  }

  /// `CalendarEvent` -> `UnifiedScheduleItem` 변환 (레거시/목업 호환)
  factory UnifiedScheduleItem.fromCalendarEvent(CalendarEvent ev) {
    DateTime start = ev.date;
    final hasTime = ev.time != null && ev.time!.contains(':');
    if (hasTime) {
      final parts = ev.time!.split(':');
      final h = int.tryParse(parts[0]) ?? 0;
      final m = int.tryParse(parts[1]) ?? 0;
      start = DateTime(ev.date.year, ev.date.month, ev.date.day, h, m);
    }
    final end = ev.endDate ?? start;
    return UnifiedScheduleItem(
      id: ev.id,
      categoryId: null,
      title: ev.title,
      startDate: start,
      endDate: end.isBefore(start) ? start : end,
      isAllDay: !hasTime,
      labelColorHex: ev.colorHex,
      ddayType: 'none',
      groupId: null,
      isCommonGroupEvent: false,
      categoryKey: ev.categoryKey,
      source: ev.source,
      fillLabelBackground: ev.fillLabelBackground,
      isPublic: ev.isPublic,
      planItemId: ev.planItemId,
    );
  }

  UnifiedScheduleItem copyWith({
    String? id,
    String? categoryId,
    bool clearCategoryId = false,
    String? title,
    DateTime? startDate,
    DateTime? endDate,
    bool? isAllDay,
    String? labelColorHex,
    String? ddayType,
    String? groupId,
    bool clearGroupId = false,
    bool? isCommonGroupEvent,
    String? categoryKey,
    String? source,
    bool? fillLabelBackground,
    bool? isPublic,
    String? planItemId,
  }) {
    return UnifiedScheduleItem(
      id: id ?? this.id,
      categoryId: clearCategoryId ? null : (categoryId ?? this.categoryId),
      title: title ?? this.title,
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
      isAllDay: isAllDay ?? this.isAllDay,
      labelColorHex: labelColorHex ?? this.labelColorHex,
      ddayType: ddayType ?? this.ddayType,
      groupId: clearGroupId ? null : (groupId ?? this.groupId),
      isCommonGroupEvent: isCommonGroupEvent ?? this.isCommonGroupEvent,
      categoryKey: categoryKey ?? this.categoryKey,
      source: source ?? this.source,
      fillLabelBackground: fillLabelBackground ?? this.fillLabelBackground,
      isPublic: isPublic ?? this.isPublic,
      planItemId: planItemId ?? this.planItemId,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'categoryId': categoryId,
        'title': title,
        'startDate': startDate.toIso8601String(),
        'endDate': endDate.toIso8601String(),
        'isAllDay': isAllDay,
        'labelColorHex': labelColorHex,
        'ddayType': ddayType,
        'groupId': groupId,
        'isCommonGroupEvent': isCommonGroupEvent,
        'categoryKey': categoryKey,
        'source': source,
        'fillLabelBackground': fillLabelBackground,
        'isPublic': isPublic,
        if (planItemId != null) 'planItemId': planItemId,
      };

  factory UnifiedScheduleItem.fromJson(Map<String, dynamic> json) {
    final parsedStart = json['startDate'] != null
        ? (DateTime.tryParse(json['startDate'].toString()) ?? DateTime.now())
        : DateTime.now();
    final parsedEnd = json['endDate'] != null
        ? (DateTime.tryParse(json['endDate'].toString()) ?? parsedStart)
        : parsedStart;
    return UnifiedScheduleItem(
      id: json['id'] as String? ?? '',
      categoryId: json['categoryId'] as String?,
      title: json['title'] as String? ?? '',
      startDate: parsedStart,
      endDate: parsedEnd.isBefore(parsedStart) ? parsedStart : parsedEnd,
      isAllDay: json['isAllDay'] as bool? ?? false,
      labelColorHex: json['labelColorHex'] as String? ?? '#FFE699',
      ddayType: json['ddayType'] as String? ?? 'none',
      groupId: json['groupId'] as String?,
      isCommonGroupEvent: json['isCommonGroupEvent'] as bool? ?? false,
      categoryKey: json['categoryKey'] as String? ?? 'plan',
      source: json['source'] as String? ?? 'personal',
      fillLabelBackground: json['fillLabelBackground'] as bool? ?? false,
      isPublic: json['isPublic'] as bool? ?? false,
      planItemId: json['planItemId'] as String?,
    );
  }
}
