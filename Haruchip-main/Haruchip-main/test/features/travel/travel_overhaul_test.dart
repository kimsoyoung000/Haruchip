import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:haruchip/features/calendar/providers/calendar_provider.dart';
import 'package:haruchip/features/travel/models/trip_item.dart';
import 'package:haruchip/features/travel/providers/travel_provider.dart';
import 'package:haruchip/features/travel/widgets/add_trip_modal.dart';
import 'package:haruchip/features/travel/widgets/travel_category_view.dart';

void main() {
  group('Travel Category Clean Haruchip Overhaul', () {
    test('main calendar syncs only 1 overall span per trip (no Day details or inter-trip clutter)', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final trips = container.read(travelTripListProvider);
      final unified = container.read(allUnifiedSchedulesProvider);
      final travelEvents =
          unified.where((e) => e.categoryKey == 'travel').toList();

      expect(travelEvents.length, trips.length);
      for (final trip in trips) {
        final matched =
            travelEvents.where((e) => e.id == 'cal-trip-${trip.id}').toList();
        expect(matched.length, 1);
        expect(matched.first.title, trip.destination);
      }
    });

    test('reorderDaySchedules and inline insertAtDayIndex preserve exact user order', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(travelTripListProvider.notifier);
      final jejuBefore = container
          .read(travelTripListProvider)
          .firstWhere((t) => t.id == 'trip-jeju');
      final day1Before =
          jejuBefore.daySchedules.where((s) => s.dayNumber == 1).toList();
      expect(day1Before.length, 2);

      // Insert a schedule in the middle (index 1)
      notifier.addDaySchedule(
        'trip-jeju',
        const DayScheduleItem(
          id: 'ds-middle',
          dayNumber: 1,
          title: '공항 근처 국수집',
        ),
        insertAtDayIndex: 1,
      );

      var day1 = container
          .read(travelTripListProvider)
          .firstWhere((t) => t.id == 'trip-jeju')
          .daySchedules
          .where((s) => s.dayNumber == 1)
          .toList();
      expect(day1.map((e) => e.id).toList(), [
        day1Before[0].id,
        'ds-middle',
        day1Before[1].id,
      ]);

      // Reorder: move index 2 to index 0
      notifier.reorderDaySchedules('trip-jeju', 1, 2, 0);
      day1 = container
          .read(travelTripListProvider)
          .firstWhere((t) => t.id == 'trip-jeju')
          .daySchedules
          .where((s) => s.dayNumber == 1)
          .toList();
      expect(day1.first.id, day1Before[1].id);
    });

    test('detachDeletedFriendSafely preserves companionNames text permanently', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(travelTripListProvider.notifier);
      notifier.detachDeletedFriendSafely('user_soyoung');

      final jeju = container
          .read(travelTripListProvider)
          .firstWhere((t) => t.id == 'trip-jeju');
      expect(jeju.companionUserIds.contains('user_soyoung'), isFalse);
      expect(jeju.companionNames, contains('소영'));
    });

    testWidgets(
      'renders Day-first accordion, compact packing, budget 1/N split, and archive without duplicate add button',
      (tester) async {
        await tester.pumpWidget(
          const ProviderScope(
            child: MaterialApp(
              home: Scaffold(
                body: SingleChildScrollView(
                  padding: EdgeInsets.all(14),
                  child: TravelCategoryView(),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // No duplicate bottom add trip button
        expect(find.text('+ 새 여행 추가'), findsNothing);
        expect(find.text('새 여행 추가'), findsNothing);

        // Day 1 accordion expanded by default with route items & no auto-tags
        expect(find.text('Day 1'), findsOneWidget);
        expect(find.text('김포공항 출발'), findsWidgets);
        expect(find.text('관광명소'), findsNothing);

        // Toggle Day 1 collapse -> schedule card hidden
        await tester.tap(find.byKey(const Key('day_accordion_header_1')));
        await tester.pumpAndSettle();
        expect(find.text('김포공항 출발'), findsNothing);

        // Compact packing: 1-line header + copy button, no category grouping
        expect(find.text('이전 여행 짐 복사'), findsOneWidget);
        expect(find.text('의류 & 잡화'), findsNothing);
        expect(find.text('위생 & 상비약'), findsNothing);

        // Expand packing and add direct item
        await tester.tap(find.byKey(const Key('travel_packing_toggle_header')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('travel_packing_direct_input')),
          '접이식 우산',
        );
        await tester.tap(find.byKey(const Key('travel_packing_add_button')));
        await tester.pumpAndSettle();
        expect(find.text('접이식 우산'), findsOneWidget);

        // Switch to 여행 가계부 tab and verify 1/N split updates
        await tester.tap(find.byKey(const Key('travel_tab_budget')));
        await tester.pumpAndSettle();
        expect(find.text('240,000원'), findsOneWidget); // 148,000 + 92,000
        expect(find.text('120,000원'), findsOneWidget); // 2 participants

        await tester.enterText(
          find.byKey(const Key('travel_expense_desc_input')),
          '카페 디저트',
        );
        await tester.enterText(
          find.byKey(const Key('travel_expense_amount_input')),
          '20000',
        );
        await tester.tap(find.byKey(const Key('travel_expense_add_button')));
        await tester.pumpAndSettle();
        expect(find.text('260,000원'), findsOneWidget);
        expect(find.text('130,000원'), findsOneWidget);

        // Past trip automatically in 지난 여행 보관함
        expect(find.text('지난 여행 보관함 (1)'), findsOneWidget);
        await tester.ensureVisible(
          find.byKey(const Key('travel_archive_toggle_header')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('travel_archive_toggle_header')));
        await tester.pumpAndSettle();
        expect(find.text('경주 여행'), findsOneWidget);
      },
    );

    testWidgets('AddTripModal removes emoji, theme, and memo inputs', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: AddTripModal(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('여행 명칭'), findsOneWidget);
      expect(find.text('여행 기간'), findsOneWidget);
      expect(find.text('동행 친구 선택 (선택)'), findsOneWidget);

      expect(find.text('대표 이모지'), findsNothing);
      expect(find.text('테마'), findsNothing);
      expect(find.text('한 줄 메모'), findsNothing);
    });
  });
}
