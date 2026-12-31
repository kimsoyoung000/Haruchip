import 'dart:math' as math;

/// 음력 날짜 정보 (KST UTC+9 한국천문연구원 역법 기준)
class KoreanLunarDate {
  const KoreanLunarDate({
    required this.year,
    required this.month,
    required this.day,
    required this.isLeapMonth,
    required this.monthLength,
  });

  final int year;
  final int month;
  final int day;
  final bool isLeapMonth;
  final int monthLength;

  /// 달력 셀용 짧은 표기 (예: `4.8`, 윤달 `윤4.8`)
  String get shortLabel => isLeapMonth ? '윤$month.$day' : '$month.$day';

  @override
  String toString() =>
      '$year-${isLeapMonth ? '윤' : ''}${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';
}

/// 캘린더 날짜별 공휴일/기념일 표시 정보
class KoreanCalendarDayInfo {
  const KoreanCalendarDayInfo({
    required this.label,
    required this.isHoliday,
    required this.isSubstituteHoliday,
    required this.allLabels,
  });

  /// 셀에 우선 표시할 대표 명칭 (공휴일/대체공휴일 우선, 없으면 기념일)
  final String label;

  /// 법정 공휴일 또는 대체공휴일 여부 (true면 날짜 숫자를 빨간색으로 표시)
  final bool isHoliday;

  /// 대체공휴일 여부
  final bool isSubstituteHoliday;

  /// 해당 날짜에 겹친 모든 공휴일/기념일 명칭
  final List<String> allLabels;
}

class _LunarMonthSpan {
  const _LunarMonthSpan({
    required this.startJdn,
    required this.endJdnExclusive,
    required this.lunarYear,
    required this.lunarMonth,
    required this.isLeapMonth,
  });

  final int startJdn;
  final int endJdnExclusive;
  final int lunarYear;
  final int lunarMonth;
  final bool isLeapMonth;

  int get length => endJdnExclusive - startJdn;
}

/// 대한민국 전 연도(1900~2100년 및 그 외 연도 포함) 음력 변환·법정 공휴일·대체공휴일·기념일 계산기
///
/// - 음력 계산은 Jean Meeus (*Astronomical Algorithms*)의 합삭(Ch. 49)과
///   태양 시황경(Ch. 25)을 대한민국 표준시(KST, UTC+9) 및 ΔT 보정에 맞춰 계산한다.
/// - 동지(황경 270°)가 속한 음력 달을 11월로 두고, 동지 사이 13개 삭망월 중
///   중기(황경 30° 배수)가 없는 첫 달을 윤달로 배정하는 한국 역법 규칙을 따른다.
/// - 대체공휴일은 「관공서의 공휴일에 관한 규정」 기준을 전 연도에 일관 적용한다.
class KoreanCalendarHolidays {
  KoreanCalendarHolidays._();

  static const double _deg2Rad = math.pi / 180.0;
  static const double _kstOffsetDays = 9.0 / 24.0;

  static final Map<int, List<_LunarMonthSpan>> _lunarYearCache = {};
  static final Map<int, Map<int, KoreanCalendarDayInfo>> _yearDayInfoCache = {};

  static int _dateKey(int year, int month, int day) =>
      year * 10000 + month * 100 + day;

  /// 해당 날짜의 공휴일·대체공휴일·기념일 정보를 반환한다.
  ///
  /// 공휴일도 기념일도 아니면 `null`을 반환한다.
  static KoreanCalendarDayInfo? infoForDate(DateTime date) {
    final map = holidaysForYear(date.year);
    return map[_dateKey(date.year, date.month, date.day)];
  }

  /// 해당 연도의 전체 공휴일·대체공휴일·기념일 맵을 반환한다 (`YYYYMMDD` 키).
  static Map<int, KoreanCalendarDayInfo> holidaysForYear(int year) {
    return _yearDayInfoCache.putIfAbsent(year, () => _computeYearDayInfo(year));
  }

  /// 해당 연도의 법정 공휴일(대체공휴일 포함) 목록을 날짜순으로 반환한다.
  static List<({DateTime date, KoreanCalendarDayInfo info})>
      listHolidaysForYear(int year) {
    final map = holidaysForYear(year);
    final entries = map.entries
        .where((e) => e.value.isHoliday)
        .toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    return entries.map((e) {
      final y = e.key ~/ 10000;
      final m = (e.key % 10000) ~/ 100;
      final d = e.key % 100;
      return (date: DateTime(y, m, d), info: e.value);
    }).toList();
  }

  /// 양력 날짜를 KST 기준 한국 음력 날짜로 변환한다.
  static KoreanLunarDate solarToLunar(DateTime date) {
    final jdn = _gregorianToJdn(date.year, date.month, date.day);
    // 양력 연도의 음력 날짜는 대체로 같은 해 또는 전년도 음력 스팬에 속한다.
    for (final candidateYear in [date.year, date.year - 1, date.year + 1]) {
      final spans = _lunarSpansAroundSolarYear(candidateYear);
      for (final s in spans) {
        if (jdn >= s.startJdn && jdn < s.endJdnExclusive) {
          return KoreanLunarDate(
            year: s.lunarYear,
            month: s.lunarMonth,
            day: jdn - s.startJdn + 1,
            isLeapMonth: s.isLeapMonth,
            monthLength: s.length,
          );
        }
      }
    }
    // 이론상 도달하지 않지만 안전 폴백
    return KoreanLunarDate(
      year: date.year,
      month: date.month,
      day: date.day,
      isLeapMonth: false,
      monthLength: 30,
    );
  }

  /// 음력 (평달 기준) 날짜를 양력 `DateTime`으로 변환한다.
  static DateTime? lunarToSolar(
    int lunarYear,
    int lunarMonth,
    int lunarDay, {
    bool isLeapMonth = false,
  }) {
    for (final candidateSolarYear in [lunarYear, lunarYear + 1, lunarYear - 1]) {
      final spans = _lunarSpansAroundSolarYear(candidateSolarYear);
      for (final s in spans) {
        if (s.lunarYear == lunarYear &&
            s.lunarMonth == lunarMonth &&
            s.isLeapMonth == isLeapMonth) {
          if (lunarDay >= 1 && lunarDay <= s.length) {
            return _jdnToGregorian(s.startJdn + lunarDay - 1);
          }
        }
      }
    }
    return null;
  }

  // ---------------------------------------------------------------------------
  // 연도별 법정 공휴일 · 대체공휴일 · 기념일 계산
  // ---------------------------------------------------------------------------

  /// 연도별 선거일 공휴일 (임기만료 선거: 지방선거 2026·2030, 국회의원선거 2028)
  static final Map<int, (DateTime, String)> _electionDays = {
    2026: (DateTime(2026, 6, 3), '지방선거일'),
    2028: (DateTime(2028, 4, 12), '국회의원선거일'),
    2030: (DateTime(2030, 6, 5), '지방선거일'),
  };

  static Map<int, KoreanCalendarDayInfo> _computeYearDayInfo(int year) {
    final holidayLabelsByDate = <int, List<String>>{};
    final anniversaryLabelsByDate = <int, List<String>>{};
    final substituteDates = <int>{};

    void addHoliday(DateTime d, String label) {
      if (d.year != year) return;
      final key = _dateKey(d.year, d.month, d.day);
      final list = holidayLabelsByDate.putIfAbsent(key, () => <String>[]);
      if (!list.contains(label)) {
        list.add(label);
      }
    }

    void addAnniversary(DateTime d, String label) {
      if (d.year != year) return;
      final key = _dateKey(d.year, d.month, d.day);
      final list = anniversaryLabelsByDate.putIfAbsent(key, () => <String>[]);
      if (!list.contains(label)) {
        list.add(label);
      }
    }

    // 1. 양력 법정 공휴일
    final newYear = DateTime(year, 1, 1);
    final samiljeol = DateTime(year, 3, 1);
    final childrensDay = DateTime(year, 5, 5);
    final memorialDay = DateTime(year, 6, 6);
    final liberationDay = DateTime(year, 8, 15);
    final foundationDay = DateTime(year, 10, 3);
    final hangulDay = DateTime(year, 10, 9);
    final christmas = DateTime(year, 12, 25);

    addHoliday(newYear, '신정');
    addHoliday(samiljeol, '삼일절');
    addHoliday(childrensDay, '어린이날');
    addHoliday(memorialDay, '현충일');
    addHoliday(liberationDay, '광복절');
    addHoliday(foundationDay, '개천절');
    addHoliday(hangulDay, '한글날');
    addHoliday(christmas, '크리스마스');

    // 2. 음력 법정 공휴일 (설날 연휴, 부처님오신날, 추석 연휴)
    final seollal = lunarToSolar(year, 1, 1);
    final List<DateTime> seollalGroup = [];
    if (seollal != null) {
      final eve = seollal.subtract(const Duration(days: 1));
      final next = seollal.add(const Duration(days: 1));
      addHoliday(eve, '설날 연휴');
      addHoliday(seollal, '설날');
      addHoliday(next, '설날 연휴');
      seollalGroup.addAll([eve, seollal, next]);
    }

    final buddhaDay = lunarToSolar(year, 4, 8);
    if (buddhaDay != null) {
      addHoliday(buddhaDay, '부처님오신날');
    }

    final chuseok = lunarToSolar(year, 8, 15);
    final List<DateTime> chuseokGroup = [];
    if (chuseok != null) {
      final eve = chuseok.subtract(const Duration(days: 1));
      final next = chuseok.add(const Duration(days: 1));
      addHoliday(eve, '추석 연휴');
      addHoliday(chuseok, '추석');
      addHoliday(next, '추석 연휴');
      chuseokGroup.addAll([eve, chuseok, next]);
    }

    // 3. 대체공휴일 자동 계산 (「관공서의 공휴일에 관한 규정」 제3조)
    //    - 기본 공휴일 스냅샷으로 겹침 여부를 판정한다.
    final baseHolidayCountByDate = <int, int>{
      for (final entry in holidayLabelsByDate.entries)
        entry.key: entry.value.length,
    };

    DateTime findNextNonHoliday(DateTime startAfter) {
      var cursor = startAfter.add(const Duration(days: 1));
      while (true) {
        final isWeekend = cursor.weekday == DateTime.saturday ||
            cursor.weekday == DateTime.sunday;
        final key = _dateKey(cursor.year, cursor.month, cursor.day);
        final isOccupied =
            holidayLabelsByDate.containsKey(key) || substituteDates.contains(key);
        if (!isWeekend && !isOccupied) {
          return cursor;
        }
        cursor = cursor.add(const Duration(days: 1));
      }
    }

    // 같은 날짜에 두 공휴일이 겹쳐 대체공휴일을 이미 부여한 날짜(중복 2일 부여 방지)
    final handledOverlapDates = <int>{};

    // 3-1) 설날 연휴: 연휴 3일 중 일요일 또는 다른 공휴일과 겹치면 대체공휴일
    if (seollalGroup.isNotEmpty) {
      bool triggered = false;
      for (final d in seollalGroup) {
        final key = _dateKey(d.year, d.month, d.day);
        final hasOverlap = (baseHolidayCountByDate[key] ?? 0) > 1;
        if (d.weekday == DateTime.sunday || hasOverlap) {
          triggered = true;
          if (hasOverlap) handledOverlapDates.add(key);
        }
      }
      if (triggered) {
        final sub = findNextNonHoliday(seollalGroup.last);
        if (sub.year == year) {
          substituteDates.add(_dateKey(sub.year, sub.month, sub.day));
          addHoliday(sub, '대체공휴일');
        }
      }
    }

    // 3-2) 추석 연휴: 연휴 3일 중 일요일 또는 다른 공휴일과 겹치면 대체공휴일
    if (chuseokGroup.isNotEmpty) {
      bool triggered = false;
      for (final d in chuseokGroup) {
        final key = _dateKey(d.year, d.month, d.day);
        final hasOverlap = (baseHolidayCountByDate[key] ?? 0) > 1;
        if (d.weekday == DateTime.sunday || hasOverlap) {
          triggered = true;
          if (hasOverlap) handledOverlapDates.add(key);
        }
      }
      if (triggered) {
        final sub = findNextNonHoliday(chuseokGroup.last);
        if (sub.year == year) {
          substituteDates.add(_dateKey(sub.year, sub.month, sub.day));
          addHoliday(sub, '대체공휴일');
        }
      }
    }

    // 3-3) 단일 대체공휴일 대상 (삼일절·어린이날·부처님오신날·광복절·개천절·한글날·크리스마스)
    //      토요일·일요일 또는 다른 법정 공휴일과 겹치면 다음 비공휴일을 대체공휴일로 지정
    //      (단, 같은 날짜에 두 공휴일이 겹쳐 이미 처리된 경우 1일만 부여)
    final singleSubCandidates = <DateTime>[
      samiljeol,
      childrensDay,
      if (buddhaDay != null) buddhaDay,
      liberationDay,
      foundationDay,
      hangulDay,
      christmas,
    ]..sort((a, b) => a.compareTo(b));

    for (final d in singleSubCandidates) {
      if (d.year != year) continue;
      final key = _dateKey(d.year, d.month, d.day);
      if (handledOverlapDates.contains(key)) continue;

      final isWeekend =
          d.weekday == DateTime.saturday || d.weekday == DateTime.sunday;
      final hasOverlap = (baseHolidayCountByDate[key] ?? 0) > 1;
      if (isWeekend || hasOverlap) {
        if (hasOverlap) {
          handledOverlapDates.add(key);
        }
        final sub = findNextNonHoliday(d);
        if (sub.year == year) {
          substituteDates.add(_dateKey(sub.year, sub.month, sub.day));
          addHoliday(sub, '대체공휴일');
        }
      }
    }

    // 3-4) 2026년부터 법정 공휴일: 노동절(5/1)·제헌절(7/17) (공휴일에 관한 법률 개정)
    //      대체공휴일 대상은 아니므로 단순 추가만 한다.
    if (year >= 2026) {
      addHoliday(DateTime(year, 5, 1), '노동절');
      addHoliday(DateTime(year, 7, 17), '제헌절');
    }

    // 3-5) 공직선거법상 선거일 (임기만료 선거일은 공휴일, 확정된 선거일만 기재)
    final election = _electionDays[year];
    if (election != null) {
      addHoliday(election.$1, election.$2);
    }

    // 4. 주요 기념일 (빨간날 아님)
    addAnniversary(DateTime(year, 4, 5), '식목일');
    if (year < 2026) addAnniversary(DateTime(year, 5, 1), '근로자의날');
    addAnniversary(DateTime(year, 5, 8), '어버이날');
    addAnniversary(DateTime(year, 5, 15), '스승의날');
    if (year < 2026) addAnniversary(DateTime(year, 7, 17), '제헌절');
    addAnniversary(DateTime(year, 10, 1), '국군의날');

    // 5. 날짜별 최종 병합 (법정 공휴일/대체공휴일 우선, 기념일은 공휴일이 없을 때 대표 라벨)
    final allKeys = <int>{
      ...holidayLabelsByDate.keys,
      ...anniversaryLabelsByDate.keys,
    };

    final result = <int, KoreanCalendarDayInfo>{};
    for (final key in allKeys) {
      final holidays = holidayLabelsByDate[key] ?? const <String>[];
      final anniversaries = anniversaryLabelsByDate[key] ?? const <String>[];
      final isHoliday = holidays.isNotEmpty;
      final isSub = substituteDates.contains(key);
      final combined = <String>[...holidays, ...anniversaries];
      final primaryLabel = _pickPrimaryLabel(holidays, anniversaries);
      result[key] = KoreanCalendarDayInfo(
        label: primaryLabel,
        isHoliday: isHoliday,
        isSubstituteHoliday: isSub,
        allLabels: combined,
      );
    }
    return result;
  }

  /// 같은 날 공휴일이 겹칠 때(예: 추석+개천절, 어린이날+부처님오신날)
  /// 달력 셀에 표시할 대표 명칭을 간결하게 선택한다.
  static String _pickPrimaryLabel(
    List<String> holidays,
    List<String> anniversaries,
  ) {
    if (holidays.isNotEmpty) {
      if (holidays.length == 1) return holidays.first;
      // 본명(설날/추석)을 연휴보다 우선, 둘 다 주요 공휴일이면 '·'로 연결
      final meaningful =
          holidays.where((h) => h != '설날 연휴' && h != '추석 연휴').toList();
      if (meaningful.isEmpty) return holidays.first;
      if (meaningful.length == 1) return meaningful.first;
      return meaningful.join('·');
    }
    return anniversaries.first;
  }

  // ---------------------------------------------------------------------------
  // 천문 계산 기반 KST(UTC+9) 한국 음력 스팬 생성 (1900~2100년+ 전 연도)
  // ---------------------------------------------------------------------------

  /// 지정된 연도의 동지(전년 12월)부터 다음 해 동지(당해 12월)까지의 음력 월 스팬을 반환한다.
  ///
  /// 한 해(양력 `year`)를 완전히 덮기 위해 `year - 1` 동지 ~ `year` 동지,
  /// 그리고 `year` 동지 ~ `year + 1` 동지 구간의 월 배정을 캐시한다.
  static List<_LunarMonthSpan> _lunarSpansAroundSolarYear(int solarYear) {
    return _lunarYearCache.putIfAbsent(
      solarYear,
      () => _buildSuiSpans(solarYear),
    );
  }

  /// 양력 `(solarYear - 1)`년 12월 동지 월(음력 11월)부터
  /// `solarYear`년 12월 동지 직전 달까지의 음력 월 스팬(12개월 또는 윤년 13개월)을 계산한다.
  static List<_LunarMonthSpan> _buildSuiSpans(int solarYear) {
    final prevDongjiJde = _findSolarTermJde(solarYear - 1, 270.0);
    final nextDongjiJde = _findSolarTermJde(solarYear, 270.0);
    final prevDongjiJdn = _jdeToKstJdn(prevDongjiJde);
    final nextDongjiJdn = _jdeToKstJdn(nextDongjiJde);

    // 이전 동지 직전/당일의 합삭 k 찾기
    int k = _approxNewMoonK(prevDongjiJde);
    while (_jdeToKstJdn(_trueNewMoonJde(k + 1)) <= prevDongjiJdn) {
      k++;
    }
    while (_jdeToKstJdn(_trueNewMoonJde(k)) > prevDongjiJdn) {
      k--;
    }

    // 다음 동지가 속한 합삭까지 모든 합삭의 KST JDN 수집
    final monthStartJdns = <int>[];
    final monthStartJdes = <double>[];
    int cursorK = k;
    while (true) {
      final jde = _trueNewMoonJde(cursorK);
      final jdn = _jdeToKstJdn(jde);
      monthStartJdes.add(jde);
      monthStartJdns.add(jdn);
      if (jdn > nextDongjiJdn) {
        break;
      }
      cursorK++;
    }

    // 마지막 원소는 nextDongji 다음 합삭이므로, 동지가 속한 달 직전까지의 개수가 12 또는 13
    // monthStartJdns[0] <= prevDongjiJdn < monthStartJdns[1]
    // monthStartJdns[m] <= nextDongjiJdn < monthStartJdns[m+1]
    final int nextDongjiMonthIndex = monthStartJdns.length - 2;
    final int numMonthsBetweenDongjis = nextDongjiMonthIndex; // 12(평년) 또는 13(윤년)

    // 윤년(13개월)일 경우, 중기(태양 황경 30° 배수)가 하나도 포함되지 않은 첫 번째 달이 윤달
    int leapIndex = -1;
    if (numMonthsBetweenDongjis == 13) {
      // 전년 동지(270°) 이후 당해 동지(270°) 전까지의 11개 중기(300° 대한 ~ 240° 소설)는 모두 solarYear에 위치한다.
      final majorTermJdns = <int>{};
      for (int step = 1; step <= 11; step++) {
        final targetDeg = (270 + step * 30) % 360;
        final termJde = _findSolarTermJde(solarYear, targetDeg.toDouble());
        majorTermJdns.add(_jdeToKstJdn(termJde));
      }

      for (int i = 1; i < numMonthsBetweenDongjis; i++) {
        final start = monthStartJdns[i];
        final end = monthStartJdns[i + 1];
        bool hasMajorTerm = false;
        for (final tJdn in majorTermJdns) {
          if (tJdn >= start && tJdn < end) {
            hasMajorTerm = true;
            break;
          }
        }
        if (!hasMajorTerm) {
          leapIndex = i;
          break;
        }
      }
    }

    // 음력 연/월 배정: index 0은 항상 (solarYear - 1)년 음력 11월(동지달)
    final spans = <_LunarMonthSpan>[];
    int currentLunarYear = solarYear - 1;
    int currentLunarMonth = 11;

    for (int i = 0; i < numMonthsBetweenDongjis; i++) {
      final isLeap = (i == leapIndex);
      if (i > 0 && !isLeap) {
        currentLunarMonth++;
        if (currentLunarMonth > 12) {
          currentLunarMonth = 1;
          currentLunarYear++;
        }
      }
      spans.add(_LunarMonthSpan(
        startJdn: monthStartJdns[i],
        endJdnExclusive: monthStartJdns[i + 1],
        lunarYear: currentLunarYear,
        lunarMonth: currentLunarMonth,
        isLeapMonth: isLeap,
      ));
    }

    return spans;
  }

  // ---------------------------------------------------------------------------
  // 천문 역법 수학 헬퍼 (Meeus Astronomical Algorithms Ch. 7, 10, 25, 49)
  // ---------------------------------------------------------------------------

  /// 그레고리력 날짜 → 율리우스 일수(JDN, 정수)
  static int _gregorianToJdn(int year, int month, int day) {
    final a = (14 - month) ~/ 12;
    final y = year + 4800 - a;
    final m = month + 12 * a - 3;
    return day +
        ((153 * m + 2) ~/ 5) +
        365 * y +
        (y ~/ 4) -
        (y ~/ 100) +
        (y ~/ 400) -
        32045;
  }

  /// 율리우스 일수(JDN, 정수) → 그레고리력 DateTime
  static DateTime _jdnToGregorian(int jdn) {
    final a = jdn + 32044;
    final b = (4 * a + 3) ~/ 146097;
    final c = a - ((146097 * b) ~/ 4);
    final d = (4 * c + 3) ~/ 1461;
    final e = c - ((1461 * d) ~/ 4);
    final m = (5 * e + 2) ~/ 153;
    final day = e - ((153 * m + 2) ~/ 5) + 1;
    final month = m + 3 - 12 * (m ~/ 10);
    final year = 100 * b + d - 4800 + (m ~/ 10);
    return DateTime(year, month, day);
  }

  /// 역표시 JDE(TD) → KST(UTC+9) 기준 율리우스 일수(JDN)
  static int _jdeToKstJdn(double jde) {
    final approxYear = 2000.0 + (jde - 2451545.0) / 365.25;
    final deltaTSeconds = _deltaTSeconds(approxYear);
    final jdUt = jde - deltaTSeconds / 86400.0;
    return (jdUt + 0.5 + _kstOffsetDays).floor();
  }

  /// Espenak & Meeus 다항식 기반 ΔT = TD - UT (초)
  static double _deltaTSeconds(double y) {
    if (y < 1900) {
      final t = (y - 1820.0) / 100.0;
      return -20.0 + 32.0 * t * t;
    } else if (y < 1920) {
      final t = y - 1900.0;
      return -2.79 +
          1.494119 * t -
          0.0598939 * t * t +
          0.0061966 * t * t * t -
          0.000197 * t * t * t * t;
    } else if (y < 1941) {
      final t = y - 1920.0;
      return 21.20 + 0.84493 * t - 0.076100 * t * t + 0.0020936 * t * t * t;
    } else if (y < 1961) {
      final t = y - 1950.0;
      return 29.07 + 0.407 * t - (t * t) / 233.0 + (t * t * t) / 2547.0;
    } else if (y < 1986) {
      final t = y - 1975.0;
      return 45.45 + 1.067 * t - (t * t) / 260.0 - (t * t * t) / 718.0;
    } else if (y < 2005) {
      final t = y - 2000.0;
      return 63.86 +
          0.3345 * t -
          0.060374 * t * t +
          0.0017275 * t * t * t +
          0.000651814 * t * t * t * t +
          0.00002373599 * t * t * t * t * t;
    } else if (y < 2050) {
      final t = y - 2000.0;
      return 62.92 + 0.32217 * t + 0.005589 * t * t;
    } else if (y < 2150) {
      final u = (y - 1820.0) / 100.0;
      return -20.0 + 32.0 * u * u - 0.5628 * (2150.0 - y);
    } else {
      final u = (y - 1820.0) / 100.0;
      return -20.0 + 32.0 * u * u;
    }
  }

  /// 지정 JDE 부근의 합삭 번호 k 근사치
  static int _approxNewMoonK(double jde) {
    return ((jde - 2451550.09766) / 29.530588861).round();
  }

  /// Meeus Ch. 49: k번째 진합삭(True New Moon)의 JDE(TD) 시각 계산
  static double _trueNewMoonJde(int k) {
    final kd = k.toDouble();
    final t = kd / 1236.85;
    final t2 = t * t;
    final t3 = t2 * t;
    final t4 = t3 * t;

    var jde = 2451550.09766 +
        29.530588861 * kd +
        0.00015437 * t2 -
        0.000000150 * t3 +
        0.00000000073 * t4;

    final e = 1.0 - 0.002516 * t - 0.0000074 * t2;
    final e2 = e * e;

    final m = (2.5534 + 29.10535670 * kd - 0.0000014 * t2 - 0.00000011 * t3) *
        _deg2Rad;
    final mp = (201.5643 +
            385.81693528 * kd +
            0.0107582 * t2 +
            0.00001238 * t3 -
            0.000000058 * t4) *
        _deg2Rad;
    final f = (160.7108 +
            390.67050284 * kd -
            0.0016118 * t2 -
            0.00000227 * t3 +
            0.000000011 * t4) *
        _deg2Rad;
    final omega = (124.7746 - 1.56375588 * kd + 0.0020672 * t2 + 0.00000215 * t3) *
        _deg2Rad;

    // 합삭 주요 주기 보정항 (Meeus Table 49.A)
    jde += -0.40720 * math.sin(mp) +
        0.17241 * e * math.sin(m) +
        0.01608 * math.sin(2.0 * mp) +
        0.01039 * math.sin(2.0 * f) +
        0.00739 * e * math.sin(mp - m) -
        0.00514 * e * math.sin(mp + m) +
        0.00208 * e2 * math.sin(2.0 * m) -
        0.00111 * math.sin(mp - 2.0 * f) -
        0.00057 * math.sin(mp + 2.0 * f) +
        0.00056 * e * math.sin(2.0 * mp + m) -
        0.00042 * math.sin(3.0 * mp) +
        0.00042 * e * math.sin(m + 2.0 * f) +
        0.00038 * e * math.sin(m - 2.0 * f) -
        0.00024 * e * math.sin(2.0 * mp - m) -
        0.00017 * math.sin(omega) -
        0.00007 * math.sin(mp + 2.0 * m) +
        0.00004 * math.sin(2.0 * mp - 2.0 * f) +
        0.00004 * math.sin(3.0 * m) +
        0.00003 * math.sin(mp + m - 2.0 * f) +
        0.00003 * math.sin(2.0 * mp + 2.0 * f) -
        0.00003 * math.sin(mp + m + 2.0 * f) +
        0.00003 * math.sin(mp - m + 2.0 * f) -
        0.00002 * math.sin(mp - m - 2.0 * f) -
        0.00002 * math.sin(3.0 * mp + m) +
        0.00002 * math.sin(4.0 * mp);

    // 행성 섭동 보정항 A1..A14 (Meeus p. 351)
    final a1 = (299.77 + 0.107408 * kd - 0.009173 * t2) * _deg2Rad;
    final a2 = (251.88 + 0.016321 * kd) * _deg2Rad;
    final a3 = (251.83 + 26.651886 * kd) * _deg2Rad;
    final a4 = (349.42 + 36.412478 * kd) * _deg2Rad;
    final a5 = (84.66 + 18.206239 * kd) * _deg2Rad;
    final a6 = (141.74 + 53.303771 * kd) * _deg2Rad;
    final a7 = (207.14 + 2.453732 * kd) * _deg2Rad;
    final a8 = (154.84 + 7.306860 * kd) * _deg2Rad;
    final a9 = (34.52 + 27.261239 * kd) * _deg2Rad;
    final a10 = (207.19 + 0.121824 * kd) * _deg2Rad;
    final a11 = (291.34 + 1.844379 * kd) * _deg2Rad;
    final a12 = (161.72 + 24.198154 * kd) * _deg2Rad;
    final a13 = (239.56 + 25.513099 * kd) * _deg2Rad;
    final a14 = (331.55 + 3.592518 * kd) * _deg2Rad;

    jde += 0.000325 * math.sin(a1) +
        0.000165 * math.sin(a2) +
        0.000164 * math.sin(a3) +
        0.000126 * math.sin(a4) +
        0.000110 * math.sin(a5) +
        0.000062 * math.sin(a6) +
        0.000060 * math.sin(a7) +
        0.000056 * math.sin(a8) +
        0.000047 * math.sin(a9) +
        0.000042 * math.sin(a10) +
        0.000040 * math.sin(a11) +
        0.000037 * math.sin(a12) +
        0.000035 * math.sin(a13) +
        0.000023 * math.sin(a14);

    return jde;
  }

  /// Meeus Ch. 25: 지정 JDE에서의 태양 시황경 (0° <= λ < 360°)
  static double _apparentSolarLongitudeDeg(double jde) {
    final t = (jde - 2451545.0) / 36525.0;
    final t2 = t * t;
    final l0 = (280.46646 + 36000.76983 * t + 0.0003032 * t2) % 360.0;
    final mDeg = 357.52911 + 35999.05029 * t - 0.0001537 * t2;
    final m = mDeg * _deg2Rad;
    final c = (1.914602 - 0.004817 * t - 0.000014 * t2) * math.sin(m) +
        (0.019993 - 0.000101 * t) * math.sin(2.0 * m) +
        0.000289 * math.sin(3.0 * m);
    final trueLong = l0 + c;
    final omega = (125.04 - 1934.136 * t) * _deg2Rad;
    final apparent = trueLong - 0.00569 - 0.00478 * math.sin(omega);
    final normalized = apparent % 360.0;
    return normalized < 0 ? normalized + 360.0 : normalized;
  }

  /// 지정 양력 연도에 태양이 특정 황경(`targetLongitudeDeg`)에 도달하는 JDE를 뉴턴법으로 계산한다.
  static double _findSolarTermJde(int year, double targetLongitudeDeg) {
    // 춘분(0°)은 대략 3월 20.5일 → 황경 1°당 약 1.0145일
    final approxMonth = ((targetLongitudeDeg / 30.0).floor() + 3 - 1) % 12 + 1;
    // targetLongitudeDeg가 270°(12월 동지), 300°(1월 대한), 330°(2월 우수), 0°(3월 춘분)...
    double jde = _gregorianToJdn(year, approxMonth, 20).toDouble() - 0.5;
    for (int iter = 0; iter < 6; iter++) {
      final current = _apparentSolarLongitudeDeg(jde);
      var diff = targetLongitudeDeg - current;
      if (diff > 180.0) diff -= 360.0;
      if (diff < -180.0) diff += 360.0;
      if (diff.abs() < 1e-6) break;
      jde += diff * 365.2422 / 360.0;
    }
    return jde;
  }
}
