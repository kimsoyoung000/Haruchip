/// 일정 편집 시 '소요 시간 자동 유지(스마트 시간 시프트)' 순수 계산 유틸리티.
///
/// - 일반 시간 지정 일정(`isAllDay == false`)에서 `previousEnd > previousStart`일 때
///   시작 시각이 변경되면 기존 소요 시간(duration)을 그대로 유지해 종료 시각을 자동 이동한다.
/// - `isAllDay == true`이거나 기존 소요 시간이 0 이하인 경우에는 시간 시프트를 적용하지 않는다.
/// - 자정(24:00)을 넘기는 경우:
///   - `allowNextDay == true`(기본): 다음 날로 자연스럽게 넘어가도록 계산
///   - `allowNextDay == false`(당일 고정 모드): 같은 날 `23:59`로 클램핑
class SmartTimeShiftResult {
  const SmartTimeShiftResult({
    required this.start,
    required this.end,
    required this.shifted,
    this.crossedMidnight = false,
    this.clampedToEndOfDay = false,
  });

  final DateTime start;
  final DateTime end;
  final bool shifted;
  final bool crossedMidnight;
  final bool clampedToEndOfDay;
}

/// 시작 일시([previousStart] -> [newStart]) 변경 시 종료 일시([previousEnd])를
/// 기존 소요 시간만큼 자동 시프트한다.
SmartTimeShiftResult shiftEndKeepingDuration({
  required DateTime previousStart,
  required DateTime newStart,
  required DateTime previousEnd,
  required bool isAllDay,
  bool allowNextDay = true,
}) {
  if (isAllDay) {
    final startOnly = DateTime(newStart.year, newStart.month, newStart.day);
    final endOnly =
        DateTime(previousEnd.year, previousEnd.month, previousEnd.day);
    final safeEnd = endOnly.isBefore(startOnly) ? startOnly : endOnly;
    return SmartTimeShiftResult(
      start: startOnly,
      end: safeEnd,
      shifted: false,
    );
  }

  final duration = previousEnd.difference(previousStart);
  if (duration <= Duration.zero) {
    final safeEnd = previousEnd.isBefore(newStart) ? newStart : previousEnd;
    return SmartTimeShiftResult(
      start: newStart,
      end: safeEnd,
      shifted: false,
    );
  }

  final candidateEnd = newStart.add(duration);
  final crossedMidnight = candidateEnd.year != newStart.year ||
      candidateEnd.month != newStart.month ||
      candidateEnd.day != newStart.day;

  if (!allowNextDay && crossedMidnight) {
    final endOfDay =
        DateTime(newStart.year, newStart.month, newStart.day, 23, 59);
    final clamped = endOfDay.isBefore(newStart) ? newStart : endOfDay;
    return SmartTimeShiftResult(
      start: newStart,
      end: clamped,
      shifted: true,
      crossedMidnight: true,
      clampedToEndOfDay: true,
    );
  }

  return SmartTimeShiftResult(
    start: newStart,
    end: candidateEnd,
    shifted: true,
    crossedMidnight: crossedMidnight,
  );
}

/// 종료 일시가 시작 일시보다 앞서지 않는 정상 범위인지 검증한다.
bool isValidScheduleTimeRange({
  required DateTime start,
  required DateTime? end,
  required bool isAllDay,
}) {
  if (end == null) return true;
  if (isAllDay) {
    final s = DateTime(start.year, start.month, start.day);
    final e = DateTime(end.year, end.month, end.day);
    return !e.isBefore(s);
  }
  return !end.isBefore(start);
}
