import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haruchip/features/calendar/logic/calendar_event_actions.dart';
import 'package:haruchip/features/calendar/models/calendar_event.dart';
import 'package:haruchip/features/calendar/models/schedule_room.dart';
import 'package:haruchip/features/calendar/providers/schedule_room_provider.dart';
import 'package:haruchip/features/categories/models/category.dart';
import 'package:haruchip/features/categories/providers/category_provider.dart';
import 'package:haruchip/features/friends/models/battle_tag_user.dart';
import 'package:haruchip/features/friends/providers/friend_system_provider.dart';
import 'package:haruchip/features/plan/models/plan_item.dart';
import 'package:haruchip/features/plan/providers/plan_provider.dart';
import 'package:haruchip/features/shared/widgets/smart_delete_confirmation_sheet.dart';
import 'package:haruchip/features/trash/logic/trash_service.dart';
import 'package:haruchip/features/trash/models/trash_item.dart';
import 'package:haruchip/features/trash/providers/trash_provider.dart';
import 'package:haruchip/features/travel/models/trip_item.dart';
import 'package:haruchip/features/travel/providers/travel_provider.dart';
import 'package:haruchip/services/storage/local_store.dart';

ProviderContainer _makeContainer({
  required List<Category> categories,
  List<TripItem> trips = const [],
  List<PlanItem> plans = const [],
  List<ScheduleRoom> rooms = const [],
  FriendSystemState? friendState,
}) {
  final store = InMemoryLocalStore();
  final container = ProviderContainer(
    overrides: [
      localStoreProvider.overrideWithValue(store),
    ],
  );
  container.read(categoryListProvider.notifier).state = categories;
  container.read(travelTripListProvider.notifier).state = trips;
  container.read(planListProvider.notifier).state = plans;
  container.read(scheduleRoomsProvider.notifier).state = rooms;
  container.read(trashBinProvider.notifier).emptyTrash();
  if (friendState != null) {
    container.read(friendSystemProvider.notifier).state = friendState;
  }
  return container;
}

Category _cat(String id, String key, String name) => Category(
      id: id,
      name: name,
      icon: '✨',
      colorHex: '#6366F1',
      categoryKey: key,
      createdAt: DateTime(2026, 1, 1),
    );

void main() {
  group('Stage 4 — 스마트 삭제 확인 체크박스 & 안전 기본값', () {
    testWidgets(
      '상대방/동행인 함께 삭제는 initialSelected: true를 넘겨도 항상 기본 해제(false)로 시작한다',
      (tester) async {
        SmartDeleteSelection? result;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () async {
                    result = await showSmartDeleteConfirmationSheet(
                      context,
                      itemTitle: '오사카 우정 여행',
                      targets: const [
                        SmartDeleteTarget(
                          scope: DeleteTargetScope.personalCalendar,
                          title: '내 캘린더',
                          initialSelected: true,
                        ),
                        SmartDeleteTarget(
                          scope: DeleteTargetScope.linkedCategory,
                          title: '연결된 카테고리 (여행)',
                          initialSelected: true,
                        ),
                        SmartDeleteTarget(
                          scope: DeleteTargetScope.roomShared,
                          title: '모임 공유 일정',
                          initialSelected: false,
                        ),
                        SmartDeleteTarget(
                          scope: DeleteTargetScope.sharedPartnerOrCompanions,
                          title: '상대방/동행인에게서도 함께 삭제',
                          // 호출자가 실수로 true를 넘겨도 시트가 강제 false로 방어해야 함
                          initialSelected: true,
                        ),
                      ],
                    );
                  },
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('smart_delete_confirmation_sheet')),
          findsOneWidget,
        );
        expect(find.text('함께 삭제할 항목 선택'), findsOneWidget);
        // 기본 해제 상태이므로 공유 격리 안전 안내 배너가 노출되어야 함
        expect(
          find.byKey(const Key('smart_delete_detach_safety_notice')),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const Key('smart_delete_confirm_button')));
        await tester.pumpAndSettle();

        expect(result, isNotNull);
        expect(result!.deletePersonalCalendar, isTrue);
        expect(result!.deleteLinkedCategory, isTrue);
        expect(result!.deleteRoomShared, isFalse);
        expect(result!.deleteForSharedOthers, isFalse);
      },
    );

    testWidgets(
      '사용자가 명시적으로 상대방 함께 삭제 체크박스를 켜면 deleteForSharedOthers가 true로 반환된다',
      (tester) async {
        SmartDeleteSelection? result;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () async {
                    result = await showSmartDeleteConfirmationSheet(
                      context,
                      itemTitle: '스드메 계약',
                      targets: const [
                        SmartDeleteTarget(
                          scope: DeleteTargetScope.personalCalendar,
                          title: '내 캘린더',
                          initialSelected: true,
                        ),
                        SmartDeleteTarget(
                          scope: DeleteTargetScope.sharedPartnerOrCompanions,
                          title: '상대방에게서도 함께 삭제',
                          initialSelected: false,
                        ),
                      ],
                    );
                  },
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(
            const Key('smart_delete_checkbox_sharedPartnerOrCompanions'),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('smart_delete_detach_safety_notice')),
          findsNothing,
        );

        await tester.tap(find.byKey(const Key('smart_delete_confirm_button')));
        await tester.pumpAndSettle();

        expect(result, isNotNull);
        expect(result!.deletePersonalCalendar, isTrue);
        expect(result!.deleteForSharedOthers, isTrue);
      },
    );
  });

  group('Stage 4 — 지난 여행 보관함 공유 격리 삭제 & 휴지통 단독 복구', () {
    test(
      '내 것만 삭제(기본값) 시 동행인 동기화 큐·모임 일정은 그대로 유지되고, 원 방/카테고리 삭제 후에도 안전 복구된다',
      () {
        final archivedTrip = TripItem(
          id: 'trip-osaka-2026',
          categoryId: 'cat-travel-1',
          destination: '오사카 우정 여행',
          startDate: DateTime(2025, 2, 1),
          endDate: DateTime(2025, 2, 4),
          companionUserIds: const ['uid-friend-minji'],
          companionNames: const ['민지'],
          ownerUserId: 'uid-me',
          isSharedOwner: true,
          linkedRoomId: 'room-trip-1',
        );
        // 지난 여행 보관함 상태(종료일이 오늘 이전) 확인
        expect(archivedTrip.isArchived(), isTrue);

        final roomEvent = RoomSharedEvent(
          id: 'room-ev-osaka-1',
          roomId: 'room-trip-1',
          title: '오사카 우정 여행',
          authorUid: 'uid-me',
          date: DateTime(2025, 2, 1),
          endDate: DateTime(2025, 2, 4),
          isAllDay: true,
          linkedCategoryId: 'cat-travel-1',
          linkedCategoryKey: 'travel',
          linkedEntityId: 'trip-osaka-2026',
        );

        final room = ScheduleRoom(
          id: 'room-trip-1',
          name: '오사카 멤버방',
          inviteCode: 'OSAKA123',
          members: const [],
          dates: const {},
          events: [roomEvent],
        );

        final container = _makeContainer(
          categories: [
            _cat('cat-travel-1', 'travel', '여행 A'),
            _cat('cat-travel-2', 'travel', '여행 B'),
          ],
          trips: [archivedTrip],
          rooms: [room],
        );
        addTearDown(container.dispose);

        // 1) 내 것만 삭제 (deleteForCompanions: false, deleteRoomMirrors: false)
        final trashItem = container.read(trashServiceProvider).trashTravelTrip(
              trip: archivedTrip,
              ownerUserId: 'uid-me',
              deleteForCompanions: false,
              deleteRoomMirrors: false,
            );

        // 내 여행 목록에서는 제거됨
        expect(container.read(travelTripListProvider), isEmpty);
        // 동행인에게 삭제 이벤트를 보내지 않았으므로 동행인 보관함은 100% 유지
        final syncQueue =
            container.read(friendSystemProvider.notifier).readSharedSyncQueue();
        expect(
          syncQueue.where((e) => e['sourceType'] == 'travel_trip_delete'),
          isEmpty,
        );
        // 모임방 일정도 건드리지 않음
        expect(container.read(scheduleRoomsProvider).first.events, hasLength(1));

        // 내 휴지통 레코드에 소유자·범위·격리 상태 기록 확인
        expect(trashItem.ownerUserId, 'uid-me');
        expect(trashItem.trashScope, 'travel_trip');
        expect(trashItem.detachedFromShared, isTrue);
        expect(trashItem.roomId, isNull);

        // 2) 원래 여행 카테고리(cat-travel-1)와 모임방(room-trip-1)이 모두 삭제된 극한 상황 시뮬레이션
        container.read(scheduleRoomsProvider.notifier).state = const [];
        container.read(categoryListProvider.notifier).state = [
          _cat('cat-travel-2', 'travel', '여행 B'),
        ];

        // 3) 휴지통에서 단독 복구 → 크래시 없이 활성 여행 카테고리(cat-travel-2)로 안전 폴백 복구
        final restored = container.read(trashServiceProvider).restore(trashItem);
        expect(restored, isTrue);
        expect(container.read(trashBinProvider), isEmpty);

        final trips = container.read(travelTripListProvider);
        expect(trips, hasLength(1));
        expect(trips.first.id, 'trip-osaka-2026');
        expect(trips.first.detachedFromShared, isTrue);
        expect(trips.first.categoryId, 'cat-travel-2');
      },
    );
  });

  group('Stage 4 — 연동 일정 개별 휴지통 이동 & 모임 삭제 후 단독 복구', () {
    testWidgets(
      '캘린더+모임 연동 일정 삭제 시 각 범위가 별도 휴지통 레코드로 분리되고, 모임 삭제 후에도 각각 안전 복구된다',
      (tester) async {
        final plan = PlanItem(
          id: 'plan-linked-1',
          title: '팀 저녁 식사',
          date: DateTime(2026, 5, 10),
          isAllDay: true,
          categoryKey: 'plan',
          categoryInstanceId: 'cat-plan-1',
          roomLinks: const ['room-shared-1'],
        );
        final roomEvent = RoomSharedEvent(
          id: 'room-plan-plan-linked-1',
          roomId: 'room-shared-1',
          title: '팀 저녁 식사',
          authorUid: 'uid-me',
          date: DateTime(2026, 5, 10),
          isAllDay: true,
          linkedCategoryId: 'cat-plan-1',
          linkedCategoryKey: 'plan',
          linkedEntityId: 'plan-linked-1',
        );
        final room = ScheduleRoom(
          id: 'room-shared-1',
          name: '팀 모임방',
          inviteCode: 'TEAM1234',
          members: const [],
          dates: const {},
          events: [roomEvent],
        );

        final container = _makeContainer(
          categories: [_cat('cat-plan-1', 'plan', '일정 / 약속')],
          plans: [plan],
          rooms: [room],
        );
        addTearDown(container.dispose);

        late WidgetRef capturedRef;
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              home: Consumer(
                builder: (context, ref, _) {
                  capturedRef = ref;
                  return const SizedBox.shrink();
                },
              ),
            ),
          ),
        );

        await deletePersonalCalendarEvent(
          capturedRef,
          event: CalendarEvent(
            id: plan.id,
            planItemId: plan.id,
            title: plan.title,
            date: plan.date,
            source: 'personal',
            colorHex: '#6366F1',
            categoryKey: 'plan',
          ),
          matchedPlan: plan,
          selection: const SmartDeleteSelection({
            DeleteTargetScope.personalCalendar,
            DeleteTargetScope.roomShared,
          }),
        );

        expect(container.read(planListProvider), isEmpty);
        expect(container.read(scheduleRoomsProvider).first.events, isEmpty);

        // 내 캘린더 레코드 + 모임 공유 레코드 2개가 독립 휴지통 항목으로 보관됨
        final trashItems = container.read(trashBinProvider);
        expect(trashItems, hasLength(2));
        final calTrash = trashItems
            .firstWhere((t) => t.trashScope == 'personal_calendar');
        final roomTrash =
            trashItems.firstWhere((t) => t.trashScope == 'room_shared');

        // 모임방 자체가 사라진 상태에서도 두 휴지통 항목을 각각 크래시 없이 복구 가능
        container.read(scheduleRoomsProvider.notifier).state = const [];

        expect(container.read(trashServiceProvider).restore(calTrash), isTrue);
        final restoredPersonal = container
            .read(planListProvider)
            .firstWhere((p) => p.id == 'plan-linked-1');
        expect(restoredPersonal.roomLinks, isEmpty);

        expect(container.read(trashServiceProvider).restore(roomTrash), isTrue);
        expect(
          container
              .read(planListProvider)
              .any((p) => p.id == 'restored-ev-room-plan-plan-linked-1'),
          isTrue,
        );
        expect(container.read(trashBinProvider), isEmpty);
        // HomeWidgetSyncService 3초 타임아웃 타이머 정리
        await tester.pump(const Duration(seconds: 4));
      },
    );

    testWidgets(
      '모임방에서 모임 공유 일정만 삭제 시 연결된 개인 캘린더 일정은 그대로 유지된다',
      (tester) async {
        final plan = PlanItem(
          id: 'plan-from-room-1',
          title: '강릉 바다 모임',
          date: DateTime(2026, 8, 20),
          isAllDay: true,
          categoryKey: 'plan',
          categoryInstanceId: 'cat-plan-1',
          roomLinks: const ['room-gangneung'],
        );
        final roomEvent = RoomSharedEvent(
          id: 'room-plan-plan-from-room-1',
          roomId: 'room-gangneung',
          title: '강릉 바다 모임',
          authorUid: 'uid-me',
          date: DateTime(2026, 8, 20),
          isAllDay: true,
          linkedCategoryId: 'cat-plan-1',
          linkedCategoryKey: 'plan',
          linkedEntityId: 'plan-from-room-1',
        );
        final room = ScheduleRoom(
          id: 'room-gangneung',
          name: '강릉 모임',
          inviteCode: 'GANG1234',
          members: const [
            RoomMember(uid: 'uid-me', name: '나', icon: '🐱', isHost: true),
            RoomMember(uid: 'uid-friend', name: '지민', icon: '🐶'),
          ],
          dates: const {},
          events: [roomEvent],
        );

        final container = _makeContainer(
          categories: [_cat('cat-plan-1', 'plan', '일정 / 약속')],
          plans: [plan],
          rooms: [room],
        );
        addTearDown(container.dispose);

        late WidgetRef capturedRef;
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              home: Consumer(
                builder: (context, ref, _) {
                  capturedRef = ref;
                  return const SizedBox.shrink();
                },
              ),
            ),
          ),
        );

        // 모임 공유 일정만 체크(내 캘린더·다른 멤버 함께 삭제는 해제)
        deleteRoomEventWithTrash(
          capturedRef,
          roomId: 'room-gangneung',
          event: roomEvent,
          selection: const SmartDeleteSelection({
            DeleteTargetScope.roomShared,
          }),
        );

        // 모임방에서는 제거되고 휴지통으로 격리 이동
        expect(container.read(scheduleRoomsProvider).first.events, isEmpty);
        // 내 캘린더 원본 일정은 그대로 유지됨
        expect(container.read(planListProvider), hasLength(1));
        expect(container.read(planListProvider).first.id, 'plan-from-room-1');
        // 다른 멤버 삭제 동기화 이벤트 0건
        expect(
          container
              .read(friendSystemProvider.notifier)
              .readSharedSyncQueue()
              .where((e) => e['sourceType'] == 'room_event_delete'),
          isEmpty,
        );
      },
    );

    testWidgets(
      '파트너 연결 카테고리 일정 삭제 시 기본값은 상대방에게 삭제 동기화를 보내지 않고, 명시 체크 시에만 동기화한다',
      (tester) async {
        const me = AppUser(
          id: 'uid-me',
          nickname: '나',
          tag: '0001',
        );
        const partner = AppUser(
          id: 'uid-partner-1',
          nickname: '예비신부',
          tag: '0002',
        );
        final friendState = FriendSystemState(
          myProfile: me,
          relationships: const [],
          partnerLinks: {
            'cat-wedding-1': CategoryPartnerLink(
              categoryKey: 'cat-wedding-1',
              partner: partner,
              roomId: 'wedding_cat-wedding-1',
              connectedAt: DateTime(2026, 1, 1),
            ),
          },
        );

        final planA = PlanItem(
          id: 'plan-wed-1',
          title: '드레스 투어',
          date: DateTime(2026, 6, 1),
          isAllDay: true,
          categoryKey: 'wedding',
          categoryInstanceId: 'cat-wedding-1',
        );
        final planB = PlanItem(
          id: 'plan-wed-2',
          title: '본식 가봉',
          date: DateTime(2026, 7, 1),
          isAllDay: true,
          categoryKey: 'wedding',
          categoryInstanceId: 'cat-wedding-1',
        );

        final container = _makeContainer(
          categories: [_cat('cat-wedding-1', 'wedding', '결혼 준비')],
          plans: [planA, planB],
          friendState: friendState,
        );
        addTearDown(container.dispose);

        late WidgetRef capturedRef;
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              home: Consumer(
                builder: (context, ref, _) {
                  capturedRef = ref;
                  return const SizedBox.shrink();
                },
              ),
            ),
          ),
        );

        // 1) 기본 안전 선택(내 것만 삭제) → 상대방 삭제 동기화 큐 0건
        await deletePersonalCalendarEvent(
          capturedRef,
          event: CalendarEvent(
            id: planA.id,
            planItemId: planA.id,
            title: planA.title,
            date: planA.date,
            source: 'personal',
            colorHex: '#F472B6',
            categoryKey: 'wedding',
          ),
          matchedPlan: planA,
          selection: const SmartDeleteSelection({
            DeleteTargetScope.personalCalendar,
            DeleteTargetScope.linkedCategory,
          }),
        );
        expect(
          container
              .read(friendSystemProvider.notifier)
              .readSharedSyncQueue()
              .where((e) => e['sourceType'] == 'shared_event_delete'),
          isEmpty,
        );

        // 2) 명시적 상대방 함께 삭제 선택 → 파트너 UID 대상 shared_event_delete 1건 기록
        await deletePersonalCalendarEvent(
          capturedRef,
          event: CalendarEvent(
            id: planB.id,
            planItemId: planB.id,
            title: planB.title,
            date: planB.date,
            source: 'personal',
            colorHex: '#F472B6',
            categoryKey: 'wedding',
          ),
          matchedPlan: planB,
          selection: const SmartDeleteSelection({
            DeleteTargetScope.personalCalendar,
            DeleteTargetScope.sharedPartnerOrCompanions,
          }),
        );
        final delEvents = container
            .read(friendSystemProvider.notifier)
            .readSharedSyncQueue()
            .where((e) => e['sourceType'] == 'shared_event_delete')
            .toList();
        expect(delEvents, hasLength(1));
        expect(delEvents.first['targetUids'], contains('uid-partner-1'));
        // HomeWidgetSyncService 3초 타임아웃 타이머 정리
        await tester.pump(const Duration(seconds: 4));
      },
    );

    test('원본 카테고리가 영구 삭제된 뒤에도 카테고리 항목 휴지통 레코드를 단독 안전 복구할 수 있다', () {
      final wedCat = _cat('cat-wed-temp', 'wedding', '결혼 준비');
      final container = _makeContainer(categories: [wedCat]);
      addTearDown(container.dispose);

      container.read(trashServiceProvider).trashCategoryEntry(
            type: TrashEntityType.appointment,
            category: wedCat,
            metaKey: 'appointments',
            entry: {
              'id': 'appt-orphan-1',
              'title': '청첩장 모임',
              'date': DateTime(2026, 8, 15).toIso8601String(),
            },
            title: '청첩장 모임',
            ownerUserId: 'uid-me',
            detachedFromShared: true,
          );

      final trashItem = container.read(trashBinProvider).first;
      // 원본 카테고리 영구 삭제 시뮬레이션
      container.read(categoryListProvider.notifier).state = const [];

      final restored = container.read(trashServiceProvider).restore(trashItem);
      expect(restored, isTrue);
      expect(container.read(trashBinProvider), isEmpty);
      expect(
        container.read(planListProvider).any((p) => p.title == '청첩장 모임'),
        isTrue,
      );
    });
  });
}
