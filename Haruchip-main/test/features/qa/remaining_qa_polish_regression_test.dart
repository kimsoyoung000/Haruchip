import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haruchip/features/calendar/providers/calendar_provider.dart';
import 'package:haruchip/features/categories/models/category.dart';
import 'package:haruchip/features/categories/providers/category_provider.dart';
import 'package:haruchip/features/hobby/models/hobby_item.dart';
import 'package:haruchip/features/hobby/providers/hobby_provider.dart';
import 'package:haruchip/features/hobby/widgets/hobby_category_view.dart';
import 'package:haruchip/features/home/screens/trash_bin_screen.dart';
import 'package:haruchip/features/military/models/military_service.dart';
import 'package:haruchip/features/military/providers/military_provider.dart';
import 'package:haruchip/features/plan/providers/plan_provider.dart';
import 'package:haruchip/features/trash/models/trash_item.dart';
import 'package:haruchip/features/trash/providers/trash_provider.dart';
import 'package:haruchip/features/travel/models/trip_item.dart';
import 'package:haruchip/features/travel/providers/travel_provider.dart';
import 'package:haruchip/features/wedding/models/wedding_extras_models.dart';
import 'package:haruchip/features/wedding/models/wedding_item.dart';
import 'package:haruchip/features/wedding/providers/wedding_extras_provider.dart';
import 'package:haruchip/features/wedding/providers/wedding_provider.dart';
import 'package:haruchip/features/wedding/widgets/wedding_couple_share_modal.dart';
import 'package:haruchip/features/wedding/widgets/wedding_item_edit_modal.dart';
import 'package:haruchip/features/widgets/providers/home_widget_provider.dart';
import 'package:haruchip/services/storage/local_store.dart';
import 'package:haruchip/services/storage/user_session.dart';

Category _cat(String id, String key, String name, {String colorHex = '#6366F1'}) =>
    Category(
      id: id,
      name: name,
      icon: '✨',
      colorHex: colorHex,
      categoryKey: key,
      createdAt: DateTime(2026, 1, 1),
    );

ProviderContainer _makeContainer({
  required List<Category> categories,
}) {
  final store = InMemoryLocalStore();
  final container = ProviderContainer(
    overrides: [
      localStoreProvider.overrideWithValue(store),
      baseLocalStoreProvider.overrideWithValue(store),
    ],
  );
  container.read(categoryListProvider.notifier).state = categories;
  container.read(planListProvider.notifier).state = const [];
  container.read(travelTripListProvider.notifier).state = const [];
  container.read(hobbyListProvider.notifier).state = const [];
  container.read(hobbyScheduleListProvider.notifier).state = const [];
  container.read(trashBinProvider.notifier).emptyTrash();
  return container;
}

void main() {
  group('QA 잔여 중/하 보강 검증', () {
    test(
      '1. 홈 위젯 category_id 정확도(여행 2번째 인스턴스 보존) + 군대 휴가·결혼 청첩장 모임 D-Day 집계',
      () {
        final now = DateTime.now();
        final today = DateTime(now.year, now.month, now.day);
        final container = _makeContainer(
          categories: [
            _cat('cat-travel-1', 'travel', '여행 A'),
            _cat('cat-travel-2', 'travel', '여행 B', colorHex: '#22C55E'),
            _cat('cat-mil-1', 'military', '군대'),
            _cat('cat-wed-1', 'wedding', '결혼 준비 A'),
            _cat('cat-wed-2', 'wedding', '결혼 준비 B', colorHex: '#EC4899'),
          ],
        );
        addTearDown(container.dispose);

        // 여행 2번째 카테고리 소속 여행 추가 (현재 달 범위)
        container.read(travelTripListProvider.notifier).addTrip(
              TripItem(
                id: 'trip-second-cat',
                categoryId: 'cat-travel-2',
                destination: '부산 당일치기',
                startDate: today.add(const Duration(days: 2)),
                endDate: today.add(const Duration(days: 3)),
              ),
            );

        // 군대 휴가 추가
        container
            .read(militaryServiceByCategoryProvider('cat-mil-1').notifier)
            .addLeave(
              MilitaryLeaveRecord(
                id: 'leave-regular-1',
                type: MilitaryLeaveType.regular,
                title: '1차 정기휴가',
                startDate: today.add(const Duration(days: 10)),
                endDate: today.add(const Duration(days: 14)),
              ),
            );

        // 결혼 준비 2번째 카테고리에 청첩장 모임 추가
        container
            .read(weddingExtrasByCategoryProvider('cat-wed-2').notifier)
            .addMeeting(
              WeddingInvitationMeeting(
                id: 'meet-widget-1',
                title: '대학 동기 청모',
                meetingDate: today.add(const Duration(days: 12)),
                location: '강남역',
              ),
            );

        // 1-A) widgetCalendarEventsProvider에서 2번째 여행 카테고리 ID가 1번째로 합산되지 않음
        final widgetEvents = container.read(widgetCalendarEventsProvider);
        final busanEv = widgetEvents
            .firstWhere((e) => e.id == 'cal-trip-trip-second-cat');
        expect(busanEv.categoryId, 'cat-travel-2');

        // 1-B) allActiveWidgetDdaysProvider에 군대 휴가 & 결혼 청첩장 모임 D-Day 포함
        final ddays = container.read(allActiveWidgetDdaysProvider);
        expect(
          ddays.any(
            (d) =>
                d.categoryId == 'cat-mil-1' &&
                d.title.contains('1차 정기휴가'),
          ),
          isTrue,
        );
        expect(
          ddays.any(
            (d) =>
                d.categoryId == 'cat-wed-2' &&
                d.title.contains('대학 동기 청모'),
          ),
          isTrue,
        );
      },
    );

    testWidgets(
      '2. 결혼 준비 항목 상세 삭제가 스마트 삭제 시트 + 휴지통을 경유하고 WeddingCoupleShareModal이 categoryId 테마를 수용한다',
      (tester) async {
        final container = _makeContainer(
          categories: [
            _cat('cat-wed-1', 'wedding', '결혼 준비 A'),
            _cat('cat-wed-2', 'wedding', '결혼 준비 B', colorHex: '#EC4899'),
          ],
        );
        addTearDown(container.dispose);

        final item = WeddingItem(
          id: 'wed-del-1',
          orderIndex: 1,
          title: '웨딩링 픽업',
          targetDate: DateTime(2026, 11, 1),
          standardOffsetDays: 30,
          stage: WeddingStage.studimeAndRing,
        );
        container
            .read(weddingListByCategoryProvider('cat-wed-2').notifier)
            .addItem(item);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              home: Scaffold(
                body: Builder(
                  builder: (ctx) => Column(
                    children: [
                      ElevatedButton(
                        onPressed: () =>
                            WeddingItemEditModal.show(ctx, item, 'cat-wed-2'),
                        child: const Text('open_wed_edit'),
                      ),
                      ElevatedButton(
                        onPressed: () => WeddingCoupleShareModal.show(
                          ctx,
                          categoryId: 'cat-wed-2',
                        ),
                        child: const Text('open_wed_share'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('open_wed_edit'));
        await tester.pumpAndSettle();

        await tester.tap(find.byIcon(Icons.delete_outline_rounded));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('smart_delete_confirmation_sheet')),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const Key('smart_delete_confirm_button')));
        await tester.pumpAndSettle();

        expect(
          container
              .read(weddingListByCategoryProvider('cat-wed-2'))
              .any((i) => i.id == 'wed-del-1'),
          isFalse,
        );
        expect(
          container
              .read(trashBinProvider)
              .any((t) => t.originalTitle == '웨딩링 픽업'),
          isTrue,
        );

        // 공유 모달도 2번째 결혼 준비 categoryId로 정상 렌더링
        await tester.tap(find.text('open_wed_share'));
        await tester.pumpAndSettle();
        expect(find.byType(WeddingCoupleShareModal), findsOneWidget);
      },
    );

    testWidgets(
      '3. 휴지통 화면에 trashScope·공유 격리됨 배지가 표시되고 취미 상세 삭제도 휴지통에 연동된다',
      (tester) async {
        final container = _makeContainer(
          categories: [_cat('cat-hobby-1', 'hobby', '취미')],
        );
        addTearDown(container.dispose);

        final hobby = HobbyItem(
          id: 'h-1',
          categoryId: 'cat-hobby-1',
          name: '클라이밍',
          icon: '🧗',
          startDate: DateTime(2026, 1, 1),
          createdAt: DateTime(2026, 1, 1),
        );
        final sched = HobbyScheduleItem(
          id: 'hs-1',
          hobbyId: 'h-1',
          title: '볼더링 세션',
          // 날짜를 고정하면 시간이 지나 '지난 일정'이 되어 목록에서 빠진다 -> 오늘 기준 미래로 둔다
          date: DateTime.now().add(const Duration(days: 30)),
          createdAt: DateTime(2026, 1, 1),
        );
        container.read(hobbyListProvider.notifier).addHobby(hobby);
        container.read(hobbyScheduleListProvider.notifier).addSchedule(sched);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(
              home: Scaffold(
                body: SingleChildScrollView(
                  child: HobbyCategoryView(categoryId: 'cat-hobby-1'),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final delBtn = find.byKey(const Key('hobby_schedule_delete_btn_hs-1'));
        expect(delBtn, findsOneWidget);
        await tester.tap(delBtn);
        await tester.pumpAndSettle();

        expect(container.read(hobbyScheduleListProvider), isEmpty);
        final trashItems = container.read(trashBinProvider);
        expect(trashItems, hasLength(1));
        expect(trashItems.first.trashScope, 'hobby_schedule');

        // 공유 격리된 여행 휴지통 레코드 추가 후 TrashBinScreen 배지 확인
        container.read(trashBinProvider.notifier).moveToTrash(
              TrashItem(
                id: 'trash-isolated-trip-1',
                entityType: TrashEntityType.event,
                originalTitle: '오사카 우정 여행',
                deletedAt: DateTime.now(),
                categoryKey: 'travel',
                trashScope: 'travel_trip',
                detachedFromShared: true,
                originalData: const {'kind': 'travel_trip'},
              ),
            );

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(home: TrashBinScreen()),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('trash_scope_badge_trash-isolated-trip-1')),
          findsOneWidget,
        );
        expect(find.text('여행'), findsOneWidget);
        expect(
          find.byKey(const Key('trash_detached_badge_trash-isolated-trip-1')),
          findsOneWidget,
        );
        expect(find.text('공유 격리됨'), findsOneWidget);
        expect(find.text('취미'), findsOneWidget);
      },
    );

    test(
      '4. 사용자 일정이 모두 비어 있을 때 allUnifiedSchedulesProvider에 초기 목업 일정이 남지 않는다',
      () {
        final container = _makeContainer(
          categories: [_cat('cat-plan-1', 'plan', '일정 / 약속')],
        );
        addTearDown(container.dispose);

        final all = container.read(allUnifiedSchedulesProvider);
        expect(all, isEmpty);
      },
    );
  });
}
