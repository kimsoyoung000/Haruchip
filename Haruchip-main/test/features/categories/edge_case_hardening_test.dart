import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haruchip/features/calendar/models/schedule_room.dart';
import 'package:haruchip/features/calendar/providers/schedule_room_provider.dart';
import 'package:haruchip/features/calendar/screens/settlement_screen.dart';
import 'package:haruchip/features/categories/controllers/birthday_category_controller.dart';
import 'package:haruchip/features/categories/controllers/couple_category_controller.dart';
import 'package:haruchip/features/categories/logic/fandom_schedule_builder.dart';
import 'package:haruchip/features/categories/logic/repeat_rule.dart';
import 'package:haruchip/features/shared/widgets/add_event_bottom_sheet.dart';
import 'package:haruchip/services/storage/local_store.dart';

void main() {
  group('1. 윤년 2월 29일 드리프트 방지', () {
    test('safeDateForYear & nextAnnualOccurrence: 평년 2/28, 윤년 2/29 복원', () {
      expect(safeDateForYear(2024, 2, 29), DateTime(2024, 2, 29));
      expect(safeDateForYear(2025, 2, 29), DateTime(2025, 2, 28));
      expect(safeDateForYear(2026, 2, 29), DateTime(2026, 2, 28));
      expect(safeDateForYear(2028, 2, 29), DateTime(2028, 2, 29));

      final feb29 = DateTime(2000, 2, 29);
      expect(nextAnnualOccurrence(DateTime(2026, 1, 10), feb29), DateTime(2026, 2, 28));
      expect(nextAnnualOccurrence(DateTime(2026, 2, 28), feb29), DateTime(2026, 2, 28));
      expect(nextAnnualOccurrence(DateTime(2026, 3, 1), feb29), DateTime(2027, 2, 28));
      expect(nextAnnualOccurrence(DateTime(2027, 3, 1), feb29), DateTime(2028, 2, 29));
    });

    test('BirthdayCategoryController: 2/29 생일이 평년에 3/1로 밀리지 않는다', () {
      const ctrl = BirthdayCategoryController();
      final leapBirth = DateTime(2004, 2, 29);

      expect(
        ctrl.calculateNextBirthdayDate(leapBirth, DateTime(2026, 2, 1)),
        DateTime(2026, 2, 28),
      );
      expect(
        ctrl.calculateNextBirthdayDate(leapBirth, DateTime(2027, 3, 1)),
        DateTime(2028, 2, 29),
      );
    });

    test('add_event_bottom_sheet RepeatType.yearly: 2/29 매년 반복 시 3/1 영구 드리프트 없음', () {
      final dates = generateRecurringDates(
        startDate: DateTime(2024, 2, 29),
        repeatConfig: const RepeatConfig(type: RepeatType.yearly),
        repeatEndDate: DateTime(2028, 12, 31),
      );

      expect(dates, [
        DateTime(2024, 2, 29),
        DateTime(2025, 2, 28),
        DateTime(2026, 2, 28),
        DateTime(2027, 2, 28),
        DateTime(2028, 2, 29),
      ]);

      final doyDates = generateRecurringDates(
        startDate: DateTime(2025, 1, 1),
        repeatConfig: const RepeatConfig(
          type: RepeatType.yearly,
          daysOfYear: ['02-29'],
        ),
        repeatEndDate: DateTime(2028, 12, 31),
      );
      expect(doyDates, [
        DateTime(2025, 2, 28),
        DateTime(2026, 2, 28),
        DateTime(2027, 2, 28),
        DateTime(2028, 2, 29),
      ]);
    });

    test('repeat_rule nextOccurrence & CoupleCategoryController: 윤년 2/29 안전 처리', () {
      final feb29 = DateTime(2024, 2, 29);
      expect(
        nextOccurrence(
          feb29,
          const RepeatConfig(type: RepeatType.yearly),
          from: DateTime(2026, 1, 15),
        ),
        DateTime(2026, 2, 28),
      );
      expect(
        nextOccurrence(
          feb29,
          const RepeatConfig(type: RepeatType.yearly, daysOfYear: ['02-29']),
          from: DateTime(2027, 3, 2),
        ),
        DateTime(2028, 2, 29),
      );

      const coupleCtrl = CoupleCategoryController();
      final annivs = coupleCtrl.generatePredictiveAnniversaries(
        categoryId: 'cat-couple-leap',
        startDate: DateTime(2024, 2, 29),
        relativeTo: DateTime(2024, 3, 1),
      );
      // 기념일 id 는 'cp-{n}y-{카테고리 토큰}' 형태라서 마일스톤 종류/값으로 찾는다
      final anniversaryOfYear = (int years) => annivs.firstWhere((e) =>
          e.typeSpecificData?['milestoneType'] == 'years' &&
          e.typeSpecificData?['milestoneValue'] == years);
      final year1 = anniversaryOfYear(1);
      final year4 = anniversaryOfYear(4);
      expect(year1.targetDate, DateTime(2025, 2, 28));
      expect(year4.targetDate, DateTime(2028, 2, 29));
    });
  });

  group('2. 정산 음수/0원 입력 차단', () {
    test('parsePositiveSettlementAmount: 음수·0·빈값·문자열 차단 및 콤마 허용', () {
      expect(parsePositiveSettlementAmount('-10000'), isNull);
      expect(parsePositiveSettlementAmount('0'), isNull);
      expect(parsePositiveSettlementAmount(''), isNull);
      expect(parsePositiveSettlementAmount('   '), isNull);
      expect(parsePositiveSettlementAmount('abc'), isNull);
      expect(parsePositiveSettlementAmount('15,000'), 15000);
      expect(parsePositiveSettlementAmount('1'), 1);
    });

    testWidgets('SettlementScreen: 음수/0원 예외 공제 및 차수 총액 차단 + 정상 양수 저장', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final store = InMemoryLocalStore();
      const room = ScheduleRoom(
        id: 'room-edge-1',
        name: '정산 테스트 방',
        inviteCode: 'EDGE01',
        members: [
          RoomMember(uid: 'u1', name: '민지', icon: '🐱'),
          RoomMember(uid: 'u2', name: '준호', icon: '🐶'),
        ],
        dates: {},
      );

      final container = ProviderContainer(
        overrides: [
          localStoreProvider.overrideWithValue(store),
        ],
      );
      addTearDown(container.dispose);
      container.read(scheduleRoomsProvider.notifier).state = [room];

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: SettlementScreen(roomId: 'room-edge-1'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 첫 정산 차수 추가 시트 열기
      await tester.tap(find.text('차수 추가하기'));
      await tester.pumpAndSettle();

      // 예외 항목에 음수 금액 입력
      await tester.ensureVisible(find.text('예외 추가'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, '항목명 (예: 술값)'),
        '술값',
      );
      await tester.enterText(
        find.widgetWithText(TextField, '금액'),
        '-10000',
      );
      await tester.tap(find.text('예외 추가'));
      await tester.pumpAndSettle();

      expect(
        find.text('예외 공제 금액은 1원 이상의 양수로 입력해 주세요.'),
        findsOneWidget,
      );
      expect(find.textContaining('-10000원'), findsNothing);

      // 예외 항목에 0원 입력도 차단
      await tester.enterText(
        find.widgetWithText(TextField, '금액'),
        '0',
      );
      await tester.tap(find.text('예외 추가'));
      await tester.pumpAndSettle();
      expect(
        find.text('예외 공제 금액은 1원 이상의 양수로 입력해 주세요.'),
        findsOneWidget,
      );

      // 차수 총액에 음수 입력 후 저장 시도 -> 차단
      await tester.enterText(
        find.widgetWithText(TextField, '예: 85000'),
        '-50000',
      );
      await tester.tap(find.text('차수 저장하기'));
      await tester.pumpAndSettle();
      expect(
        find.text('총 결제 금액은 1원 이상의 양수로 입력해 주세요.'),
        findsOneWidget,
      );
      expect(container.read(scheduleRoomsProvider).first.rounds, isEmpty);

      // 양수 예외 + 양수 총액은 정상 저장
      await tester.enterText(
        find.widgetWithText(TextField, '금액'),
        '10000',
      );
      await tester.tap(find.text('예외 추가'));
      await tester.pumpAndSettle();
      expect(find.textContaining('술값: 10,000원'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextField, '예: 85000'),
        '60000',
      );
      await tester.tap(find.text('차수 저장하기'));
      await tester.pumpAndSettle();

      final savedRounds = container.read(scheduleRoomsProvider).first.rounds;
      expect(savedRounds.length, 1);
      expect(savedRounds.first.totalAmount, 60000);
      expect(savedRounds.first.exceptions.single.amount, 10000);
    });
  });

  group('3. 레거시 아기 파일 I/O 제거 검증', () {
    test('category_detail_screen.dart에서 haruchip_baby_sections.json 파일 I/O 완전 제거', () {
      final source = File('lib/features/categories/screens/category_detail_screen.dart')
          .readAsStringSync();
      expect(source.contains('haruchip_baby_sections.json'), isFalse);
      expect(source.contains('_loadLegacyBabySectionsAsync'), isFalse);
      expect(source.contains("import 'dart:io';"), isFalse);
      // metadata 기반 저장은 유지
      expect(source.contains("babySectionOrder"), isTrue);
      expect(source.contains("babyHiddenSections"), isTrue);
    });
  });
}
