import 'package:flutter/foundation.dart';

import '../../plan/models/plan_item.dart';
import '../models/fandom_profile.dart';
import 'repeat_rule.dart';

/// 덕질 일정 항목 유형 (`[생일]`, `[기념일]`, `[일정]`)
enum FandomScheduleType {
  birthday,
  anniversary,
  schedule;

  String get badgeLabel => switch (this) {
        FandomScheduleType.birthday => '생일',
        FandomScheduleType.anniversary => '기념일',
        FandomScheduleType.schedule => '일정',
      };

  int get tieBreakPriority => switch (this) {
        FandomScheduleType.anniversary => 0,
        FandomScheduleType.birthday => 1,
        FandomScheduleType.schedule => 2,
      };
}

/// 덕질 일정 리스트에 표시되는 정규화 항목 모델
@immutable
class FandomScheduleEntry {
  const FandomScheduleEntry({
    required this.id,
    required this.title,
    required this.date,
    required this.daysLeft,
    required this.type,
    this.member,
    this.planItem,
  });

  final String id;
  final String title;
  final DateTime date;
  final int daysLeft;
  final FandomScheduleType type;
  final FandomMember? member;
  final PlanItem? planItem;

  String get badgeLabel => type.badgeLabel;

  String get dDayLabel => daysLeft == 0 ? 'D-Day' : 'D-$daysLeft';
}

/// 윤년(2/29) 안전 처리 포함 연간 반복 날짜 계산
DateTime _safeDateForYear(int year, int month, int day) {
  final lastDayOfMonth = DateTime(year, month + 1, 0).day;
  final safeDay = day > lastDayOfMonth ? lastDayOfMonth : day;
  return DateTime(year, month, safeDay);
}

/// [today] 이후(당일 포함) 가장 가까운 연간 기념일/생일 날짜 반환
DateTime nextAnnualOccurrence(DateTime today, DateTime originalDate) {
  final normalizedToday = DateTime(today.year, today.month, today.day);
  var candidate = _safeDateForYear(
    normalizedToday.year,
    originalDate.month,
    originalDate.day,
  );
  if (candidate.isBefore(normalizedToday)) {
    candidate = _safeDateForYear(
      normalizedToday.year + 1,
      originalDate.month,
      originalDate.day,
    );
  }
  return candidate;
}

/// 등록된 모든 멤버 생일 + 그룹 데뷔 N주년 + 사용자 추가 일정을
/// 가까운 D-Day 오름차순으로 통합 생성한다.
///
/// - 멤버 추가/수정/삭제 시 [members] 변경만으로 생일 일정이 즉시 반영된다.
/// - 온보딩 시 자동 미러링된 레거시 `plan-fandom-*` 항목은 중복 방지를 위해 제외한다.
List<FandomScheduleEntry> buildFandomUpcomingSchedules({
  String? categoryId,
  required List<FandomMember> members,
  required DateTime? debutDate,
  required List<PlanItem> rawItems,
  DateTime? now,
}) {
  final base = now ?? DateTime.now();
  final today = DateTime(base.year, base.month, base.day);
  final entries = <FandomScheduleEntry>[];
  final memberBirthdayTitles = <String>{};
  final idPrefix =
      (categoryId != null && categoryId.isNotEmpty) ? 'fandom-$categoryId' : 'fandom';

  // 1. 등록된 모든 멤버 생일 D-Day 자동 연동 (60일 제한 없이 전원 표시)
  for (final member in members) {
    final nextBday = nextAnnualOccurrence(today, member.birthDate);
    final diff = nextBday.difference(today).inDays;
    final title = '${member.name} 생일';
    memberBirthdayTitles.add(title);
    entries.add(
      FandomScheduleEntry(
        id: '$idPrefix-bday-${member.id}',
        title: title,
        date: nextBday,
        daysLeft: diff,
        type: FandomScheduleType.birthday,
        member: member,
      ),
    );
  }

  // 2. 그룹 데뷔일 기반 '데뷔 N주년' 자동 생성·연동
  if (debutDate != null) {
    final debutDay = DateTime(debutDate.year, debutDate.month, debutDate.day);
    final DateTime targetDate;
    final String title;
    if (debutDay.isAfter(today)) {
      targetDate = debutDay;
      title = '데뷔일';
    } else {
      final nextAnniv = nextAnnualOccurrence(today, debutDay);
      final years = nextAnniv.year - debutDay.year;
      targetDate = nextAnniv;
      title = years > 0 ? '데뷔 $years주년' : '데뷔일';
    }
    entries.add(
      FandomScheduleEntry(
        id: '$idPrefix-debut',
        title: title,
        date: targetDate,
        daysLeft: targetDate.difference(today).inDays,
        type: FandomScheduleType.anniversary,
      ),
    );
  }

  // 3. 사용자가 직접 추가한 덕질 일정 (`rawItems`)
  for (final item in rawItems) {
    // categoryId가 지정된 경우 타 카테고리 인스턴스의 항목은 원천 차단
    if (categoryId != null &&
        categoryId.isNotEmpty &&
        item.categoryInstanceId != null &&
        item.categoryInstanceId!.isNotEmpty &&
        item.categoryInstanceId != categoryId) {
      continue;
    }

    // 온보딩에서 자동 미러링된 입덕일/데뷔일/멤버생일은 자동 연동 항목과 중복되므로 제외
    if (item.id.startsWith('plan-fandom-bday-') ||
        item.id.startsWith('plan-fandom-debut-') ||
        item.id.startsWith('plan-fandom-start-') ||
        item.id.startsWith('fandom-')) {
      continue;
    }
    final isYearlyRepeat =
        item.repeat || item.repeatConfig.type == RepeatType.yearly;
    if (isYearlyRepeat && memberBirthdayTitles.contains(item.title)) {
      continue;
    }
    if (debutDate != null &&
        isYearlyRepeat &&
        (item.title.endsWith('데뷔 기념일') || item.title.contains('데뷔 '))) {
      continue;
    }

    final itemDate = DateTime(item.date.year, item.date.month, item.date.day);
    final DateTime effectiveDate;
    if (isYearlyRepeat && itemDate.isBefore(today)) {
      effectiveDate = nextAnnualOccurrence(today, itemDate);
    } else {
      effectiveDate = itemDate;
    }
    final diff = effectiveDate.difference(today).inDays;
    if (diff >= 0) {
      entries.add(
        FandomScheduleEntry(
          id: item.id,
          title: item.title,
          date: effectiveDate,
          daysLeft: diff,
          type: FandomScheduleType.schedule,
          planItem: item,
        ),
      );
    }
  }

  entries.sort((a, b) {
    final dayComp = a.daysLeft.compareTo(b.daysLeft);
    if (dayComp != 0) return dayComp;
    final typeComp =
        a.type.tieBreakPriority.compareTo(b.type.tieBreakPriority);
    if (typeComp != 0) return typeComp;
    return a.title.compareTo(b.title);
  });

  return entries;
}
