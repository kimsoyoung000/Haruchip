import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haruchip/features/calendar/logic/calendar_to_category_router.dart';
import 'package:haruchip/features/calendar/providers/calendar_provider.dart';
import 'package:haruchip/features/categories/models/category.dart';
import 'package:haruchip/features/categories/providers/category_provider.dart';
import 'package:haruchip/features/categories/screens/couple_category_detail_screen.dart';
import 'package:haruchip/features/friends/models/battle_tag_user.dart';
import 'package:haruchip/features/friends/providers/friend_system_provider.dart';
import 'package:haruchip/features/plan/providers/plan_provider.dart';
import 'package:haruchip/features/shared/widgets/add_event_bottom_sheet.dart';
import 'package:haruchip/features/travel/models/trip_item.dart';
import 'package:haruchip/features/travel/providers/travel_provider.dart';
import 'package:haruchip/features/wedding/models/wedding_item.dart';
import 'package:haruchip/features/wedding/providers/wedding_extras_provider.dart';
import 'package:haruchip/features/wedding/providers/wedding_provider.dart';
import 'package:haruchip/services/storage/local_store.dart';

void main() {
  ProviderContainer createContainer() {
    final store = InMemoryLocalStore();
    return ProviderContainer(
      overrides: [localStoreProvider.overrideWithValue(store)],
    );
  }

  group('2단계: 결혼 준비 · 커플 · 여행 내부 연동 + 파트너/동행인 자동 공유', () {
    testWidgets(
      '1. 결혼 준비(wedding): [항목 찾기 또는 추가] UI + 청첩장 모임/기존 항목 반영 + 연결 파트너 자동 공유 큐 동기화',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final now = DateTime.now();
        final targetDate =
            DateTime(now.year, now.month, now.day).add(const Duration(days: 25));

        final wedCatA = CategoryModel(
          id: 'cat-wed-A',
          categoryKey: 'wedding',
          name: '우리 결혼 준비',
          icon: '💍',
          colorHex: '#FDA4AF',
          createdAt: now,
          metadata: const {
            'isolatedInstance': true,
            'partnerUid': 'uid-fiance-1',
            'partnerRoomId': 'wedding_room_A',
          },
        );
        final wedCatB = CategoryModel(
          id: 'cat-wed-B',
          categoryKey: 'wedding',
          name: '보조 웨딩 노트',
          icon: '💐',
          colorHex: '#A78BFA',
          createdAt: now,
          metadata: const {'isolatedInstance': true},
        );

        final container = createContainer();
        addTearDown(container.dispose);
        container.read(categoryListProvider.notifier).state = [wedCatA, wedCatB];
        container.read(planListProvider.notifier).replaceAll(const []);

        // 파트너 링크 및 준비 항목 1건 세팅
        final friendNotifier = container.read(friendSystemProvider.notifier);
        const fianceUser = AppUser(
          id: 'uid-fiance-1',
          nickname: '예비신랑민수',
          tag: '1234',
        );
        friendNotifier.state = friendNotifier.state.copyWith(
          relationships: const [
            FriendRelationship(
              id: 'rel-fiance-1',
              targetUser: fianceUser,
              status: FriendStatus.accepted,
            ),
          ],
          partnerLinks: {
            'cat-wed-A': CategoryPartnerLink(
              categoryKey: 'wedding',
              partner: fianceUser,
              connectedAt: now,
              roomId: 'wedding_room_A',
            ),
          },
        );
        container.read(weddingListByCategoryProvider('cat-wed-A').notifier).addItem(
              WeddingItem(
                id: 'wed-dress-1',
                orderIndex: 0,
                title: '드레스 투어 예약',
                standardOffsetDays: 90,
                stage: WeddingStage.studimeAndRing,
              ),
            );

        // 1-A) AddEventBottomSheet에서 결혼 준비 선택 시 [항목 찾기 또는 추가] UI + 파트너 공유 배지 노출
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(
              home: Scaffold(
                body: AddEventBottomSheet(
                  key: ValueKey('wedding-sheet'),
                  categoryKey: 'wedding',
                  categoryInstanceId: 'cat-wed-A',
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('add_event_wedding_sub_selector')), findsOneWidget);
        expect(find.text('항목 찾기 또는 추가'), findsOneWidget);
        expect(find.byKey(const Key('wedding_sub_search_input')), findsOneWidget);
        expect(find.byKey(const Key('wedding_sub_chip_invitation_meeting')), findsOneWidget);
        expect(find.byKey(const Key('wedding_sub_chip_new_item')), findsOneWidget);
        expect(find.byKey(const Key('wedding_sub_chip_wed-dress-1')), findsOneWidget);
        expect(find.byKey(const Key('wedding_partner_auto_share_badge')), findsOneWidget);
        expect(find.textContaining('예비신랑민수'), findsOneWidget);

        // 1-B) '청첩장 모임' 저장 -> weddingExtrasByCategoryProvider + 캘린더 + 파트너 공유 큐 반영
        final reader = CalendarRouterReader.fromContainer(container);
        CalendarToCategoryRouter.instance.save(
          reader,
          CalendarEventDraft(
            title: '대학 동기 청첩장 모임',
            category: wedCatA,
            startDate: targetDate,
            weddingTargetMode: WeddingCalendarTargetMode.invitationMeeting,
          ),
        );

        final extrasA = container.read(weddingExtrasByCategoryProvider('cat-wed-A'));
        expect(
          extrasA.meetings.any((m) => m.title == '대학 동기 청첩장 모임'),
          isTrue,
        );
        expect(
          container.read(allUnifiedSchedulesProvider).any(
                (e) =>
                    e.categoryId == 'cat-wed-A' &&
                    e.title.contains('대학 동기 청첩장 모임'),
              ),
          isTrue,
        );

        // 1-C) 기존 항목('드레스 투어 예약') 선택 저장 -> 날짜 반영 + 파트너 공유 큐 기록
        CalendarToCategoryRouter.instance.save(
          reader,
          CalendarEventDraft(
            title: '드레스 투어 예약',
            category: wedCatA,
            startDate: targetDate.add(const Duration(days: 5)),
            weddingTargetMode: WeddingCalendarTargetMode.existingItem,
            selectedWeddingItemId: 'wed-dress-1',
          ),
        );

        final updatedDress = container
            .read(weddingListByCategoryProvider('cat-wed-A'))
            .firstWhere((i) => i.id == 'wed-dress-1');
        expect(updatedDress.targetDate, targetDate.add(const Duration(days: 5)));

        // 오프라인 로컬 공유 동기화 큐에 청첩장 모임 + 드레스 투어 2건 모두 기록 확인
        final sharedQueue =
            container.read(friendSystemProvider.notifier).readSharedSyncQueue();
        expect(
          sharedQueue.any(
            (e) =>
                e['sourceType'] == 'wedding_meeting' &&
                e['roomId'] == 'wedding_room_A' &&
                (e['targetUids'] as List).contains('uid-fiance-1'),
          ),
          isTrue,
        );
        expect(
          sharedQueue.any(
            (e) =>
                e['sourceType'] == 'wedding_item' &&
                e['roomId'] == 'wedding_room_A' &&
                (e['targetUids'] as List).contains('uid-fiance-1'),
          ),
          isTrue,
        );

        // 2번째 결혼 카테고리(cat-wed-B)에는 영향 없음
        expect(
          container.read(weddingExtrasByCategoryProvider('cat-wed-B')).meetings,
          isEmpty,
        );
      },
    );

    testWidgets(
      '2. 커플(couple): 캘린더 일정 추가 → 커플 상세 세부 D-Day 리스트 즉시 반영 + 연결 연인 자동 공유',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final now = DateTime.now();
        final annivDate =
            DateTime(now.year, now.month, now.day).add(const Duration(days: 12));

        final coupleA = CategoryModel(
          id: 'cat-couple-A',
          categoryKey: 'couple',
          name: '우리 커플',
          icon: '❤️',
          colorHex: '#FF8DA1',
          createdAt: now,
          metadata: const {
            'isolatedInstance': true,
            'isInitialized': true,
            'partnerUid': 'uid-lover-1',
            'partnerRoomId': 'couple_room_A',
          },
        );
        final coupleB = CategoryModel(
          id: 'cat-couple-B',
          categoryKey: 'couple',
          name: '서브 커플',
          icon: '💕',
          colorHex: '#F472B6',
          createdAt: now,
          metadata: const {'isolatedInstance': true, 'isInitialized': true},
        );

        final container = createContainer();
        addTearDown(container.dispose);
        container.read(categoryListProvider.notifier).state = [coupleA, coupleB];
        container.read(planListProvider.notifier).replaceAll(const []);

        final friendNotifier = container.read(friendSystemProvider.notifier);
        friendNotifier.state = friendNotifier.state.copyWith(
          partnerLinks: {
            'cat-couple-A': CategoryPartnerLink(
              categoryKey: 'couple',
              partner: const AppUser(
                id: 'uid-lover-1',
                nickname: '지민',
                tag: '2026',
              ),
              connectedAt: now,
              roomId: 'couple_room_A',
            ),
          },
        );

        // AddEventBottomSheet에서 연인 자동 공유 배너 노출 확인
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(
              home: Scaffold(
                body: AddEventBottomSheet(
                  key: ValueKey('couple-sheet'),
                  categoryKey: 'couple',
                  categoryInstanceId: 'cat-couple-A',
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('couple_partner_auto_share_banner')), findsOneWidget);
        expect(find.textContaining('지민'), findsOneWidget);

        // 라우터로 커플 일정 저장
        final reader = CalendarRouterReader.fromContainer(container);
        CalendarToCategoryRouter.instance.save(
          reader,
          CalendarEventDraft(
            title: '1주년 제주 데이트',
            category: coupleA,
            startDate: annivDate,
          ),
        );

        // 1) 커플 상세 화면('세부 D-Day 리스트')에 즉시 반영
        final liveCoupleA = container
            .read(categoryListProvider)
            .firstWhere((c) => c.id == 'cat-couple-A');
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              home: CoupleCategoryDetailScreen(category: liveCoupleA),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('1주년 제주 데이트'), findsOneWidget);

        // 2) 오프라인 공유 동기화 큐 + 카테고리 sharedCalendarEvents에 자동 기록
        final sharedQueue =
            container.read(friendSystemProvider.notifier).readSharedSyncQueue();
        expect(
          sharedQueue.any(
            (e) =>
                e['sourceType'] == 'couple_event' &&
                e['title'] == '1주년 제주 데이트' &&
                e['roomId'] == 'couple_room_A' &&
                (e['targetUids'] as List).contains('uid-lover-1'),
          ),
          isTrue,
        );
        final metaShared =
            liveCoupleA.metadata?['sharedCalendarEvents'] as List<dynamic>?;
        expect(metaShared, isNotNull);
        expect(metaShared!.any((e) => (e as Map)['title'] == '1주년 제주 데이트'), isTrue);

        // 3) 파트너 미연결 coupleB 일정은 공유 큐에 오발송되지 않음
        CalendarToCategoryRouter.instance.save(
          reader,
          CalendarEventDraft(
            title: '혼자 메모',
            category: coupleB,
            startDate: annivDate,
          ),
        );
        final queueAfterB =
            container.read(friendSystemProvider.notifier).readSharedSyncQueue();
        expect(queueAfterB.any((e) => e['title'] == '혼자 메모'), isFalse);
      },
    );

    testWidgets(
      '3. 여행(travel): 어디 여행인가요? 2차 선택 + 동행인 있는 여행/일자별 일정 자동 공유 큐 연동',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final now = DateTime.now();
        final start =
            DateTime(now.year, now.month, now.day).add(const Duration(days: 10));

        final travelCat = CategoryModel(
          id: 'cat-travel-share',
          categoryKey: 'travel',
          name: '해외 여행',
          icon: '✈️',
          colorHex: '#38BDF8',
          createdAt: now,
          metadata: const {'isolatedInstance': true},
        );

        final container = createContainer();
        addTearDown(container.dispose);
        container.read(categoryListProvider.notifier).state = [travelCat];

        container.read(travelTripListProvider.notifier).addTrip(
              TripItem(
                id: 'trip-tokyo-shared',
                categoryId: 'cat-travel-share',
                destination: '도쿄 우정여행',
                startDate: start,
                endDate: start.add(const Duration(days: 3)),
                companionUserIds: const ['uid-f1', 'uid-f2'],
                companionNames: const ['수진', '태호'],
              ),
            );

        // 3-A) AddEventBottomSheet에서 '어디 여행인가요?' + 동행인 공유 배지 + '+ 새 여행 추가' 확인
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              home: Scaffold(
                body: AddEventBottomSheet(
                  key: const ValueKey('travel-sheet'),
                  categoryKey: 'travel',
                  categoryInstanceId: 'cat-travel-share',
                  initialDate: start.add(const Duration(days: 1)),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('add_event_travel_sub_selector')), findsOneWidget);
        expect(find.text('어디 여행인가요?'), findsOneWidget);
        expect(find.byKey(const Key('travel_sub_chip_trip-tokyo-shared')), findsOneWidget);
        expect(find.byKey(const Key('travel_sub_chip_new')), findsOneWidget);
        expect(find.byKey(const Key('travel_companion_auto_share_badge')), findsOneWidget);
        expect(find.textContaining('수진, 태호'), findsOneWidget);

        // 3-B) 기존 동행 여행에 일자별 일정 추가 -> Day 2 배치 + 동행인 전원 자동 공유 큐 등록
        final reader = CalendarRouterReader.fromContainer(container);
        CalendarToCategoryRouter.instance.save(
          reader,
          CalendarEventDraft(
            title: '디즈니씨 입장',
            category: travelCat,
            startDate: start.add(const Duration(days: 1)),
            startTime: const TimeOfDay(hour: 8, minute: 30),
            selectedTripId: 'trip-tokyo-shared',
          ),
        );

        final tokyo = container
            .read(travelTripsForCategoryProvider('cat-travel-share'))
            .firstWhere((t) => t.id == 'trip-tokyo-shared');
        expect(tokyo.daySchedules, hasLength(1));
        expect(tokyo.daySchedules.first.dayNumber, 2);
        expect(tokyo.daySchedules.first.title, '디즈니씨 입장');

        // 3-C) 동행인을 포함한 새 여행 생성 -> 여행 자체도 공유 큐 자동 등록
        CalendarToCategoryRouter.instance.save(
          reader,
          CalendarEventDraft(
            title: '부산 먹방여행',
            category: travelCat,
            startDate: start.add(const Duration(days: 30)),
            endDate: start.add(const Duration(days: 32)),
            createNewTrip: true,
            travelCompanionUids: const ['uid-f3'],
            travelCompanionNames: const ['하늘'],
          ),
        );

        final sharedQueue =
            container.read(friendSystemProvider.notifier).readSharedSyncQueue();
        expect(
          sharedQueue.any(
            (e) =>
                e['sourceType'] == 'travel_day_schedule' &&
                (e['title'] as String).contains('디즈니씨 입장') &&
                (e['targetUids'] as List).contains('uid-f1') &&
                (e['targetUids'] as List).contains('uid-f2'),
          ),
          isTrue,
        );
        expect(
          sharedQueue.any(
            (e) =>
                e['sourceType'] == 'travel_trip' &&
                e['title'] == '부산 먹방여행' &&
                (e['targetUids'] as List).contains('uid-f3'),
          ),
          isTrue,
        );
      },
    );
  });
}
