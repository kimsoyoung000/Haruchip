import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haruchip/features/calendar/logic/korean_calendar_holidays.dart';
import 'package:haruchip/features/calendar/widgets/month_grid.dart';

void main() {
  group('KoreanCalendarHolidays 전 연도 계산 검증 (1900~2100)', () {
    test('1900~2100년 전 연도 음력 설날·부처님오신날·추석 왕복 변환 일치', () {
      for (int y = 1900; y <= 2100; y++) {
        final seol = KoreanCalendarHolidays.lunarToSolar(y, 1, 1);
        final buddha = KoreanCalendarHolidays.lunarToSolar(y, 4, 8);
        final chuseok = KoreanCalendarHolidays.lunarToSolar(y, 8, 15);
        expect(seol, isNotNull, reason: '$y년 설날 누락');
        expect(buddha, isNotNull, reason: '$y년 부처님오신날 누락');
        expect(chuseok, isNotNull, reason: '$y년 추석 누락');

        final ls = KoreanCalendarHolidays.solarToLunar(seol!);
        final lb = KoreanCalendarHolidays.solarToLunar(buddha!);
        final lc = KoreanCalendarHolidays.solarToLunar(chuseok!);
        expect((ls.year, ls.month, ls.day, ls.isLeapMonth), (y, 1, 1, false));
        expect((lb.year, lb.month, lb.day, lb.isLeapMonth), (y, 4, 8, false));
        expect((lc.year, lc.month, lc.day, lc.isLeapMonth), (y, 8, 15, false));
      }
    });

    test('2026년 설날·추석·부처님오신날·대체공휴일·기념일 정확도', () {
      // 설날: 2/16(월)~2/18(수), 일요일 미겹침 → 대체공휴일 없음
      expect(KoreanCalendarHolidays.infoForDate(DateTime(2026, 2, 16))?.label, '설날 연휴');
      expect(KoreanCalendarHolidays.infoForDate(DateTime(2026, 2, 17))?.label, '설날');
      expect(KoreanCalendarHolidays.infoForDate(DateTime(2026, 2, 18))?.label, '설날 연휴');
      expect(KoreanCalendarHolidays.infoForDate(DateTime(2026, 2, 19)), isNull);

      // 삼일절(3/1 일) → 3/2 대체공휴일
      expect(KoreanCalendarHolidays.infoForDate(DateTime(2026, 3, 2))?.isSubstituteHoliday, isTrue);
      // 부처님오신날(5/24 일) → 5/25 대체공휴일
      expect(KoreanCalendarHolidays.infoForDate(DateTime(2026, 5, 24))?.label, '부처님오신날');
      expect(KoreanCalendarHolidays.infoForDate(DateTime(2026, 5, 25))?.isSubstituteHoliday, isTrue);
      // 광복절(8/15 토) → 8/17 대체공휴일
      expect(KoreanCalendarHolidays.infoForDate(DateTime(2026, 8, 17))?.isSubstituteHoliday, isTrue);
      // 추석: 9/24(목)~9/26(토) → 일요일 미겹침 → 대체공휴일 없음
      expect(KoreanCalendarHolidays.infoForDate(DateTime(2026, 9, 25))?.label, '추석');
      expect(KoreanCalendarHolidays.infoForDate(DateTime(2026, 9, 28)), isNull);
      // 개천절(10/3 토) → 10/5 대체공휴일
      expect(KoreanCalendarHolidays.infoForDate(DateTime(2026, 10, 5))?.isSubstituteHoliday, isTrue);

      // 어버이날/스승의날: 기념일(isHoliday == false)
      final parents = KoreanCalendarHolidays.infoForDate(DateTime(2026, 5, 8));
      expect(parents?.label, '어버이날');
      expect(parents?.isHoliday, isFalse);
      final teachers = KoreanCalendarHolidays.infoForDate(DateTime(2026, 5, 15));
      expect(teachers?.label, '스승의날');
      expect(teachers?.isHoliday, isFalse);
    });

    test('2026년부터 노동절·제헌절 공휴일, 선거일 공휴일 표시', () {
      for (final (d, label) in [
        (DateTime(2026, 5, 1), '노동절'),
        (DateTime(2026, 7, 17), '제헌절'),
        (DateTime(2026, 6, 3), '지방선거일'),
        (DateTime(2027, 5, 1), '노동절'),
        (DateTime(2028, 4, 12), '국회의원선거일'),
      ]) {
        final info = KoreanCalendarHolidays.infoForDate(d);
        expect(info?.label, label, reason: '$d');
        expect(info?.isHoliday, isTrue, reason: '$d');
      }
      // 2025년 이전엔 기념일(빨간날 아님)
      expect(KoreanCalendarHolidays.infoForDate(DateTime(2025, 7, 17))?.isHoliday, isFalse);
      // 현충일(토)은 대체공휴일 없음
      expect(KoreanCalendarHolidays.infoForDate(DateTime(2026, 6, 8)), isNull);
    });

    test('2027년 KST 설날(2/7 일) 대체공휴일(2/9 화) 및 추석/연말 대체공휴일 정확도', () {
      expect(KoreanCalendarHolidays.infoForDate(DateTime(2027, 2, 6))?.label, '설날 연휴');
      expect(KoreanCalendarHolidays.infoForDate(DateTime(2027, 2, 7))?.label, '설날');
      expect(KoreanCalendarHolidays.infoForDate(DateTime(2027, 2, 8))?.label, '설날 연휴');
      expect(KoreanCalendarHolidays.infoForDate(DateTime(2027, 2, 9))?.label, '대체공휴일');
      expect(KoreanCalendarHolidays.infoForDate(DateTime(2027, 2, 9))?.isHoliday, isTrue);

      // 추석: 9/14(화)~9/16(목) → 대체공휴일 없음
      expect(KoreanCalendarHolidays.infoForDate(DateTime(2027, 9, 15))?.label, '추석');
      expect(KoreanCalendarHolidays.infoForDate(DateTime(2027, 9, 17)), isNull);

      // 광복절(8/15 일)→8/16, 개천절(10/3 일)→10/4, 한글날(10/9 토)→10/11, 크리스마스(12/25 토)→12/27
      expect(KoreanCalendarHolidays.infoForDate(DateTime(2027, 8, 16))?.isSubstituteHoliday, isTrue);
      expect(KoreanCalendarHolidays.infoForDate(DateTime(2027, 10, 4))?.isSubstituteHoliday, isTrue);
      expect(KoreanCalendarHolidays.infoForDate(DateTime(2027, 10, 11))?.isSubstituteHoliday, isTrue);
      expect(KoreanCalendarHolidays.infoForDate(DateTime(2027, 12, 27))?.isSubstituteHoliday, isTrue);
    });

    test('2028년 추석+개천절(10/3 화) 겹침 대체공휴일(10/5 목) 정확도', () {
      expect(KoreanCalendarHolidays.infoForDate(DateTime(2028, 1, 27))?.label, '설날');
      expect(KoreanCalendarHolidays.infoForDate(DateTime(2028, 1, 29)), isNull);

      final oct3 = KoreanCalendarHolidays.infoForDate(DateTime(2028, 10, 3));
      expect(oct3?.isHoliday, isTrue);
      expect(oct3?.allLabels, containsAll(['개천절', '추석']));
      expect(KoreanCalendarHolidays.infoForDate(DateTime(2028, 10, 5))?.label, '대체공휴일');
      expect(KoreanCalendarHolidays.infoForDate(DateTime(2028, 10, 6)), isNull);
    });

    testWidgets('MonthGrid에서 공휴일은 빨간색, 어버이날(평일)은 검정색 숫자와 라벨이 오버플로우 없이 표시된다',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 320, // 좁은 기기 폭 검증
              height: 360,
              child: MonthGrid(
                focusedMonth: DateTime(2026, 5, 1),
                selectedDate: DateTime(2026, 5, 12),
                hasEventOnDate: (_) => false,
                onDateSelected: (_) {},
                onPreviousMonth: () {},
                onNextMonth: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('어린이날'), findsOneWidget);
      expect(find.text('어버이날'), findsOneWidget);
      expect(find.text('스승의날'), findsOneWidget);
      expect(find.text('대체공휴일'), findsOneWidget);

      // 5월 5일 어린이날(화) = 빨간색
      final day5 = tester.widget<Text>(find.text('5').first) /* 앞뒤 달 날짜 칸에 같은 숫자가 있어 이번 달(먼저 나오는 칸)을 본다 */;
      expect(day5.style?.color, MonthGrid.kHolidayRed);

      // 5월 8일 어버이날(금) = 기본 평일 검정색 유지
      final day8 = tester.widget<Text>(find.text('8').first) /* 앞뒤 달 날짜 칸에 같은 숫자가 있어 이번 달(먼저 나오는 칸)을 본다 */;
      expect(day8.style?.color, const Color(0xFF111827));

      // 5월 25일 대체공휴일(월) = 빨간색
      final day25 = tester.widget<Text>(find.text('25').first) /* 앞뒤 달 날짜 칸에 같은 숫자가 있어 이번 달(먼저 나오는 칸)을 본다 */;
      expect(day25.style?.color, MonthGrid.kHolidayRed);
    });
  });
}
