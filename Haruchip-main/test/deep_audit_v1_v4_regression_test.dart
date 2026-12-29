import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haruchip/features/calendar/models/schedule_room.dart';
import 'package:haruchip/features/calendar/providers/calendar_provider.dart';
import 'package:haruchip/features/calendar/providers/schedule_room_provider.dart';
import 'package:haruchip/features/categories/models/birthday_profile.dart';
import 'package:haruchip/features/categories/models/category.dart';
import 'package:haruchip/features/categories/providers/category_provider.dart';
import 'package:haruchip/features/categories/widgets/category_edit_modal.dart';
import 'package:haruchip/features/plan/models/plan_item.dart';
import 'package:haruchip/features/plan/providers/plan_provider.dart';
import 'package:haruchip/features/trash/logic/trash_service.dart';
import 'package:haruchip/features/travel/models/trip_item.dart';
import 'package:haruchip/features/travel/providers/travel_provider.dart';
import 'package:haruchip/features/widgets/providers/home_widget_provider.dart';
import 'package:haruchip/services/storage/local_store.dart';

void main() {
  group('초딥 테스트 버전 1~4 치명·상 회귀 테스트', () {
    test('A1: 오프라인 모임방 생성·일정·휴지통 복구 후 앱 재실행 시 영속 복원', () {
      final sharedStore = InMemoryLocalStore();

      final c1 = ProviderContainer(
        overrides: [localStoreProvider.overrideWithValue(sharedStore)],
      );
      addTearDown(c1.dispose);

      const host = RoomMember(
        uid: 'me',
        name: '하루',
        icon: '🐻',
        isHost: true,
      );
      final room = c1.read(scheduleRoomsProvider.notifier).createRoom(
            name: '오프라인 테스트 모임',
            hostMember: host,
          );
      final ev = RoomSharedEvent(
        id: 'ev-restore-1',
        roomId: room.id,
        title: '정기 모임',
        authorUid: 'me',
        date: DateTime(2027, 5, 10),
        isAllDay: true,
      );
      c1.read(scheduleRoomsProvider.notifier).addRoomEvent(room.id, ev);

      // 모임 공유 일정만 휴지통 이동 후 복구
      final trashed = c1.read(trashServiceProvider).trashRoomEventSeparately(
            roomId: room.id,
            event: ev,
            ownerUserId: 'me',
          );
      expect(
        c1
            .read(scheduleRoomsProvider)
            .firstWhere((r) => r.id == room.id)
            .events,
        isEmpty,
      );
      final restoredOk = c1.read(trashServiceProvider).restore(trashed);
      expect(restoredOk, isTrue);

      // 앱 강제 종료 후 재실행 시뮬레이션 (동일 LocalStore로 새 Container 생성)
      final c2 = ProviderContainer(
        overrides: [localStoreProvider.overrideWithValue(sharedStore)],
      );
      addTearDown(c2.dispose);

      final persistedRooms = c2.read(scheduleRoomsProvider);
      final revivedRoom =
          persistedRooms.where((r) => r.id == room.id).firstOrNull;
      expect(revivedRoom, isNotNull);
      expect(revivedRoom!.name, '오프라인 테스트 모임');
      expect(
        revivedRoom.events.any((e) => e.id == 'ev-restore-1'),
        isTrue,
      );
    });

    testWidgets('A2: CategoryEditModal 저장 시 colorHex가 즉시 새 색상으로 갱신됨',
        (tester) async {
      final original = Category(
        id: 'custom-cat-1',
        categoryKey: 'custom_12345',
        name: '프로젝트 A',
        emoji: '📌',
        colorHex: '#EF4444',
        createdAt: DateTime(2026, 1, 1),
      );
      Category? savedResult;

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: ElevatedButton(
                  onPressed: () async {
                    savedResult = await showCategoryEditModal(
                      context,
                      category: original,
                    );
                  },
                  child: const Text('열기'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, '프로젝트 A-리뉴얼');
      await tester.tap(find.text('완료'));
      await tester.pumpAndSettle();

      expect(savedResult, isNotNull);
      expect(savedResult!.name, '프로젝트 A-리뉴얼');
      expect(
        savedResult!.colorHex.toUpperCase(),
        savedResult!.background.colorValues.first.toUpperCase(),
      );
    });

    test('A3: TripItem.detachForUser 및 공유 격리 삭제·복구 시 companionUserIds가 비워짐',
        () {
      final store = InMemoryLocalStore();
      final container = ProviderContainer(
        overrides: [localStoreProvider.overrideWithValue(store)],
      );
      addTearDown(container.dispose);

      final travelCat = container.read(categoryListProvider.notifier).addCategory(
            name: '여행 테스트',
            categoryKey: 'travel',
            emoji: '✈️',
            colorHex: '#38BDF8',
          );

      final trip = TripItem(
        id: 'trip-jeju-1',
        destination: '제주도',
        startDate: DateTime(2027, 6, 1),
        endDate: DateTime(2027, 6, 3),
        companionUserIds: const ['friend-a'],
        companionNames: const ['친구A'],
        categoryId: travelCat.id,
      );

      final detached = trip.detachForUser('me');
      expect(detached.detachedFromShared, isTrue);
      expect(detached.companionUserIds, isEmpty);
      expect(detached.companionNames, ['친구A']);

      // TrashService 경유 격리 삭제 후 복구 검증
      container.read(travelTripListProvider.notifier).addTrip(trip);
      final trashItem = container.read(trashServiceProvider).trashTravelTrip(
            trip: trip,
            ownerUserId: 'me',
            deleteForCompanions: false,
          );
      expect(container.read(trashServiceProvider).restore(trashItem), isTrue);

      final restoredTrip = container
          .read(travelTripListProvider)
          .firstWhere((t) => t.id == 'trip-jeju-1');
      expect(restoredTrip.detachedFromShared, isTrue);
      expect(restoredTrip.companionUserIds, isEmpty);
      expect(restoredTrip.companionNames, ['친구A']);
    });

    test('B1: 카테고리 소프트/영구 삭제 시 캘린더 필터·위젯·모임 미러·유령 여행 방어', () async {
      final store = InMemoryLocalStore();
      final container = ProviderContainer(
        overrides: [localStoreProvider.overrideWithValue(store)],
      );
      addTearDown(container.dispose);

      final workCat = container.read(categoryListProvider.notifier).addCategory(
            name: '프로젝트 A',
            categoryKey: 'custom_work',
            emoji: '💼',
            colorHex: '#60A5FA',
          );
      final keepCat = container.read(categoryListProvider.notifier).addCategory(
            name: '개인 메모',
            categoryKey: 'custom_keep',
            emoji: '📝',
            colorHex: '#34D399',
          );

      final workPlan = PlanItem(
        id: 'plan-work-1',
        title: '마감일',
        date: DateTime(2027, 8, 10),
        categoryKey: 'custom_work',
        categoryInstanceId: workCat.id,
      );
      final keepPlan = PlanItem(
        id: 'plan-keep-1',
        title: '유지될 일정',
        date: DateTime(2027, 8, 12),
        categoryKey: 'custom_keep',
        categoryInstanceId: keepCat.id,
      );
      container.read(planListProvider.notifier).addItem(workPlan);
      container.read(planListProvider.notifier).addItem(keepPlan);

      // 모임방에 workPlan 미러 추가 + 위젯에 workPlan 고정 + 캘린더 필터에 workCat 선택
      final room = container.read(scheduleRoomsProvider.notifier).createRoom(
            name: '협업방',
            hostMember: const RoomMember(uid: 'me', name: '하루', isHost: true),
          );
      container.read(scheduleRoomsProvider.notifier).addRoomEvent(
            room.id,
            RoomSharedEvent(
              id: 'room-plan-${workPlan.id}',
              roomId: room.id,
              title: workPlan.title,
              authorUid: 'me',
              date: workPlan.date,
              linkedCategoryId: workCat.id,
              linkedEntityId: workPlan.id,
            ),
          );
      await container
          .read(homeWidgetSettingsProvider.notifier)
          .selectPlan(workPlan.id);
      container.read(calendarSelectedCategoriesProvider.notifier).state = {
        workCat.id,
      };

      // 1) 소프트 삭제: 캘린더 필터에서 자동 제거돼 공백 방지 + 위젯 D-Day 후보에서 제외
      final catTrash =
          container.read(trashServiceProvider).trashCategory(workCat);
      expect(
        container.read(calendarSelectedCategoriesProvider).contains(workCat.id),
        isFalse,
      );
      expect(
        container
            .read(filteredUnifiedSchedulesProvider)
            .any((e) => e.title == '유지될 일정'),
        isTrue,
      );
      expect(
        container
            .read(allActiveWidgetDdaysProvider)
            .any((d) => d.id == workPlan.id),
        isFalse,
      );

      // 2) 영구 삭제: 모임 미러 + 위젯 planId 모두 정리
      container.read(trashServiceProvider).permanentlyDelete(catTrash);
      await Future<void>.delayed(Duration.zero);

      final refreshedRoom = container
          .read(scheduleRoomsProvider)
          .firstWhere((r) => r.id == room.id);
      expect(
        refreshedRoom.events.any((e) => e.id == 'room-plan-${workPlan.id}'),
        isFalse,
      );
      expect(container.read(homeWidgetSettingsProvider).planId, isNull);

      // 3) 유일한 여행 카테고리가 휴지통에 있을 때 개별 여행 복구 시 유령 방지(카테고리 자동 복구)
      final existingTravels = container
          .read(categoryListProvider)
          .where((c) => c.categoryKey == 'travel')
          .toList();
      for (final c in existingTravels) {
        container.read(categoryListProvider.notifier).removeCategory(c.id);
      }
      final onlyTravel =
          container.read(categoryListProvider.notifier).addCategory(
                name: '유일한 여행',
                categoryKey: 'travel',
                emoji: '✈️',
                colorHex: '#38BDF8',
              );
      final trip = TripItem(
        id: 'trip-osaka-ghost-guard',
        destination: '오사카',
        startDate: DateTime(2027, 9, 1),
        endDate: DateTime(2027, 9, 4),
        categoryId: onlyTravel.id,
      );
      container.read(travelTripListProvider.notifier).addTrip(trip);
      final tripTrash = container.read(trashServiceProvider).trashTravelTrip(
            trip: trip,
            ownerUserId: 'me',
          );
      container.read(trashServiceProvider).trashCategory(onlyTravel);

      expect(
        container
            .read(categoryListProvider)
            .firstWhere((c) => c.id == onlyTravel.id)
            .isDeleted,
        isTrue,
      );
      expect(container.read(trashServiceProvider).restore(tripTrash), isTrue);
      expect(
        container
            .read(categoryListProvider)
            .firstWhere((c) => c.id == onlyTravel.id)
            .isDeleted,
        isFalse,
      );
      expect(
        container
            .read(travelTripListProvider)
            .any((t) => t.id == 'trip-osaka-ghost-guard'),
        isTrue,
      );
    });

    test('B2 & B3: 일정 수정 시 모임 미러 동기화 + leaveRoom 고아 roomLinks·linkedRoomId 정리',
        () {
      final store = InMemoryLocalStore();
      final container = ProviderContainer(
        overrides: [localStoreProvider.overrideWithValue(store)],
      );
      addTearDown(container.dispose);

      const host = RoomMember(uid: 'me', name: '하루', isHost: true);
      final roomX = container.read(scheduleRoomsProvider.notifier).createRoom(
            name: '모임 X',
            hostMember: host,
          );
      final roomY = container.read(scheduleRoomsProvider.notifier).createRoom(
            name: '모임 Y',
            hostMember: host,
          );

      final addedCat = container.read(categoryListProvider.notifier).addCategory(
            name: '약속',
            categoryKey: 'plan',
            emoji: '📅',
            colorHex: '#60A5FA',
          );
      final linkedCat = addedCat.copyWith(metadata: {'linkedRoomId': roomY.id});
      container.read(categoryListProvider.notifier).updateCategory(linkedCat);

      final originalPlan = PlanItem(
        id: 'plan-sync-1',
        title: '초기 제목',
        date: DateTime(2027, 7, 1),
        categoryKey: 'plan',
        categoryInstanceId: linkedCat.id,
        roomLinks: [roomX.id],
      );
      container.read(planListProvider.notifier).addItem(originalPlan);
      container.read(scheduleRoomsProvider.notifier).addRoomEvent(
            roomX.id,
            RoomSharedEvent(
              id: 'room-plan-${originalPlan.id}',
              roomId: roomX.id,
              title: originalPlan.title,
              authorUid: 'me',
              date: originalPlan.date,
            ),
          );

      // 수정 모드: 제목 변경 + 모임 연결 roomX -> roomY 변경
      final editedPlan = originalPlan.copyWith(
        title: '변경된 제목',
        roomLinks: [roomY.id],
      );
      container.read(planListProvider.notifier).updateItem(editedPlan);
      container.read(scheduleRoomsProvider.notifier).syncPlanMirrorsForEdit(
            item: editedPlan,
            authorUid: 'me',
            previousRoomIds: {roomX.id},
          );

      final rxAfter = container
          .read(scheduleRoomsProvider)
          .firstWhere((r) => r.id == roomX.id);
      final ryAfter = container
          .read(scheduleRoomsProvider)
          .firstWhere((r) => r.id == roomY.id);
      expect(rxAfter.events.any((e) => e.id == 'room-plan-plan-sync-1'), isFalse);
      expect(
        ryAfter.events.any(
          (e) => e.id == 'room-plan-plan-sync-1' && e.title == '변경된 제목',
        ),
        isTrue,
      );

      // leaveRoom(roomY) 시 PlanItem.roomLinks + category.metadata['linkedRoomId'] 정리
      final left =
          container.read(scheduleRoomsProvider.notifier).leaveRoom(roomY.id, 'me');
      expect(left, isTrue);

      final updatedPlan = container
          .read(planListProvider)
          .firstWhere((p) => p.id == 'plan-sync-1');
      expect(updatedPlan.roomLinks, isEmpty);

      final updatedCat = container
          .read(categoryListProvider)
          .firstWhere((c) => c.id == linkedCat.id);
      expect(updatedCat.metadata?['linkedRoomId'], isNull);
    });

    test('B4: 윤년 2/29 BirthdayProfile.nextBirthdayDate 평년 2/28 고정 (3/1 드리프트 차단)',
        () {
      final profile = BirthdayProfile(
        id: 'bday-leap',
        name: '윤년 친구',
        birthDate: DateTime(2000, 2, 29),
      );
      expect(
        profile.nextBirthdayDate(DateTime(2026, 2, 1)),
        DateTime(2026, 2, 28),
      );
      expect(
        profile.nextBirthdayDate(DateTime(2028, 2, 1)),
        DateTime(2028, 2, 29),
      );
    });
  });
}
