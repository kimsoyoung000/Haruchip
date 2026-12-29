import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haruchip/features/calendar/models/schedule_room.dart';
import 'package:haruchip/features/calendar/providers/schedule_room_provider.dart';
import 'package:haruchip/features/categories/models/category.dart';
import 'package:haruchip/features/categories/models/exam_model.dart';
import 'package:haruchip/features/categories/providers/category_provider.dart';
import 'package:haruchip/features/hobby/models/hobby_item.dart';
import 'package:haruchip/features/hobby/providers/hobby_provider.dart';
import 'package:haruchip/features/plan/providers/plan_provider.dart';
import 'package:haruchip/features/shared/widgets/add_event_bottom_sheet.dart';
import 'package:haruchip/features/travel/models/trip_item.dart';
import 'package:haruchip/features/travel/providers/travel_provider.dart';
import 'package:haruchip/services/storage/local_store.dart';

void main() {
  ProviderContainer createContainer() {
    final store = InMemoryLocalStore();
    return ProviderContainer(
      overrides: [localStoreProvider.overrideWithValue(store)],
    );
  }

  group('3단계: 모임(Room) → 개인 카테고리 100% 동일 연동 & roomId/category_id 분리 추적 & 공유 주체 격리', () {
    testWidgets(
      '1. 모임방(Room)에서 여행 카테고리 연동 일정 추가 시 2차 UI 노출 + Day 일정 반영 + roomId/linkedCategoryId 분리 보관',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final now = DateTime.now();
        final start =
            DateTime(now.year, now.month, now.day).add(const Duration(days: 8));

        final travelCat = CategoryModel(
          id: 'cat-travel-room-1',
          categoryKey: 'travel',
          name: '오사카 모임 여행',
          icon: '✈️',
          colorHex: '#38BDF8',
          createdAt: now,
          metadata: const {
            'isolatedInstance': true,
            'linkedRoomId': 'room-osaka-crew',
          },
        );
        const room = ScheduleRoom(
          id: 'room-osaka-crew',
          name: '오사카 여행 크루',
          inviteCode: 'OSAKA1',
          members: [
            RoomMember(uid: 'me', name: '나', icon: '🐱', isHost: true),
            RoomMember(uid: 'u2', name: '민지', icon: '🐰', isHost: false),
          ],
          dates: {},
        );

        final container = createContainer();
        addTearDown(container.dispose);
        container.read(categoryListProvider.notifier).state = [travelCat];
        container.read(scheduleRoomsProvider.notifier).state = [room];
        container.read(planListProvider.notifier).replaceAll(const []);
        container.read(travelTripListProvider.notifier).addTrip(
              TripItem(
                id: 'trip-osaka-crew',
                categoryId: 'cat-travel-room-1',
                destination: '오사카 3박4일',
                startDate: start,
                endDate: start.add(const Duration(days: 3)),
                linkedRoomId: 'room-osaka-crew',
                companionUserIds: const ['u2'],
                companionNames: const ['민지'],
              ),
            );

        // 모임방에서 여행 카테고리 연결 상태로 AddEventBottomSheet 오픈
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              home: Scaffold(
                body: AddEventBottomSheet(
                  key: const ValueKey('room-travel-sheet'),
                  categoryKey: 'travel',
                  categoryInstanceId: 'cat-travel-room-1',
                  initialRoomId: 'room-osaka-crew',
                  initialDate: start.add(const Duration(days: 1)),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 모임용 내 카테고리 연동 카드 + 2차 여행 선택 UI('어디 여행인가요?') 동시 노출
        expect(find.byKey(const Key('add_event_category_selector')), findsNothing);
        expect(find.byKey(const Key('room_event_personal_category_link_card')), findsOneWidget);
        expect(find.byKey(const Key('add_event_travel_sub_selector')), findsOneWidget);
        expect(find.text('어디 여행인가요?'), findsOneWidget);

        // 제목 입력 후 저장
        await tester.enterText(find.byType(TextField).first, '교토 당일치기');
        await tester.pumpAndSettle();
        await tester.tap(find.text('추가'));
        await tester.pumpAndSettle();

        // 1) 개인 여행 카테고리 내부 일자별 일정에 즉시 반영 & linkedRoomId 분리 보관
        final trip = container
            .read(travelTripsForCategoryProvider('cat-travel-room-1'))
            .firstWhere((t) => t.id == 'trip-osaka-crew');
        expect(trip.daySchedules, hasLength(1));
        expect(trip.daySchedules.first.title, '교토 당일치기');
        expect(trip.daySchedules.first.dayNumber, 2);
        expect(trip.daySchedules.first.linkedRoomId, 'room-osaka-crew');
        expect(trip.daySchedules.first.detachedFromShared, isFalse);

        // 2) 모임 공유 캘린더 RoomSharedEvent에 roomId와 linkedCategoryId 분리 보관
        final updatedRoom = container
            .read(scheduleRoomsProvider)
            .firstWhere((r) => r.id == 'room-osaka-crew');
        final roomEvent = updatedRoom.sharedEvents
            .firstWhere((e) => e.title == '교토 당일치기');
        expect(roomEvent.roomId, 'room-osaka-crew');
        expect(roomEvent.linkedCategoryId, 'cat-travel-room-1');
        expect(roomEvent.linkedCategoryKey, 'travel');
        expect(roomEvent.linkedEntityId, trip.daySchedules.first.id);
        expect(roomEvent.isSharedOwner, isTrue);
        expect(roomEvent.detachedFromShared, isFalse);
      },
    );

    testWidgets(
      '2. 모임방(Room)에서 시험·결혼·취미 연동 시에도 1~2단계 2차 선택 UI가 캘린더와 100% 동일하게 표시된다',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final now = DateTime.now();
        final examCat = CategoryModel(
          id: 'cat-room-exam',
          categoryKey: 'exam',
          name: '스터디 시험',
          icon: '📚',
          colorHex: '#818CF8',
          createdAt: now,
          metadata: {
            'isolatedInstance': true,
            'isInitialized': true,
            'exams': [
              ExamProfile(
                id: 'exam-toeic',
                title: '토익 정기시험',
                stages: [
                  ExamStageItem(
                    id: 'st-toeic',
                    stageType: ExamStageType.writtenTest,
                    name: '본 시험',
                    startDate: now.add(const Duration(days: 15)),
                  ),
                ],
              ).toJson(),
            ],
          },
        );
        final wedCat = CategoryModel(
          id: 'cat-room-wed',
          categoryKey: 'wedding',
          name: '결혼 모임',
          icon: '💍',
          colorHex: '#FDA4AF',
          createdAt: now,
          metadata: const {'isolatedInstance': true},
        );
        final hobbyCat = CategoryModel(
          id: 'cat-room-hobby',
          categoryKey: 'hobby',
          name: '클라이밍 크루',
          icon: '🎨',
          colorHex: '#6EE7B7',
          createdAt: now,
          metadata: const {'isolatedInstance': true},
        );
        const studyRoom = ScheduleRoom(
          id: 'room-study',
          name: '스터디방',
          inviteCode: 'STDY01',
          members: [RoomMember(uid: 'me', name: '나', icon: '🐱', isHost: true)],
          dates: {},
        );

        final container = createContainer();
        addTearDown(container.dispose);
        container.read(categoryListProvider.notifier).state = [
          examCat,
          wedCat,
          hobbyCat,
        ];
        container.read(scheduleRoomsProvider.notifier).state = [studyRoom];
        container.read(hobbyListProvider.notifier).addHobby(
              HobbyItem(
                id: 'h-climb',
                categoryId: 'cat-room-hobby',
                name: '볼더링',
                icon: '🧗',
                startDate: now,
                createdAt: now,
              ),
            );

        // 시험 모임 시트
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(
              home: Scaffold(
                body: AddEventBottomSheet(
                  key: ValueKey('room-exam-sheet'),
                  categoryKey: 'exam',
                  categoryInstanceId: 'cat-room-exam',
                  initialRoomId: 'room-study',
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('add_event_exam_sub_selector')), findsOneWidget);
        expect(find.byKey(const Key('exam_sub_chip_exam-toeic')), findsOneWidget);

        // 결혼 모임 시트
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(
              home: Scaffold(
                body: AddEventBottomSheet(
                  key: ValueKey('room-wed-sheet'),
                  categoryKey: 'wedding',
                  categoryInstanceId: 'cat-room-wed',
                  initialRoomId: 'room-study',
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('add_event_wedding_sub_selector')), findsOneWidget);
        expect(find.byKey(const Key('wedding_sub_chip_invitation_meeting')), findsOneWidget);

        // 취미 모임 시트
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(
              home: Scaffold(
                body: AddEventBottomSheet(
                  key: ValueKey('room-hobby-sheet'),
                  categoryKey: 'hobby',
                  categoryInstanceId: 'cat-room-hobby',
                  initialRoomId: 'room-study',
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('add_event_hobby_sub_selector')), findsOneWidget);
        expect(find.byKey(const Key('hobby_sub_chip_h-climb')), findsOneWidget);
        expect(find.byKey(const Key('hobby_sub_chip_create_and_return')), findsOneWidget);
      },
    );

    test(
      '3. 공유 데이터 보관·분리(detachForUser) 시 userId별 상태 격리 및 기존 레거시 JSON 100% 하위 호환 검증',
      () {
        final pastStart = DateTime(2025, 5, 1);
        final pastEnd = DateTime(2025, 5, 4);

        // 레거시 JSON (신규 공유 격리 필드 미포함) 복원 호환성 검증
        final legacyTripJson = <String, dynamic>{
          'id': 'legacy-trip-1',
          'categoryId': 'cat-travel-1',
          'destination': '제주도',
          'startDate': pastStart.toIso8601String(),
          'endDate': pastEnd.toIso8601String(),
          'daySchedules': [
            {
              'id': 'ds-1',
              'dayNumber': 1,
              'title': '성산일출봉',
            },
          ],
        };
        final legacyTrip = TripItem.fromJson(legacyTripJson);
        expect(legacyTrip.isSharedOwner, isTrue);
        expect(legacyTrip.detachedFromShared, isFalse);
        expect(legacyTrip.linkedRoomId, isNull);
        expect(legacyTrip.ownerUserId, isNull);
        expect(legacyTrip.daySchedules.first.detachedFromShared, isFalse);

        final legacyRoomEventJson = <String, dynamic>{
          'id': 'legacy-rev-1',
          'roomId': 'room-1',
          'title': '회식',
          'authorUid': 'u1',
          'date': pastStart.toIso8601String(),
        };
        final legacyRoomEvent = RoomSharedEvent.fromJson(legacyRoomEventJson);
        expect(legacyRoomEvent.isSharedOwner, isTrue);
        expect(legacyRoomEvent.detachedFromShared, isFalse);
        expect(legacyRoomEvent.linkedCategoryId, isNull);

        // 공유 여행(상대방 소유)을 내 로컬 보관함으로 detachForUser 격리 시 원본에 영향 없음
        final partnerTrip = TripItem(
          id: 'shared-trip-99',
          categoryId: 'cat-travel-1',
          destination: '방콕 여행',
          startDate: pastStart,
          endDate: pastEnd,
          ownerUserId: 'uid-partner',
          isSharedOwner: false,
          linkedRoomId: 'room-bkk',
          detachedFromShared: false,
          daySchedules: const [
            DayScheduleItem(
              id: 'bkk-day-1',
              dayNumber: 1,
              title: '왕궁 투어',
              ownerUserId: 'uid-partner',
              linkedRoomId: 'room-bkk',
            ),
          ],
        );

        final myArchivedLocalCopy = partnerTrip.detachForUser('uid-me');
        expect(myArchivedLocalCopy.isArchived(), isTrue);
        expect(myArchivedLocalCopy.ownerUserId, 'uid-me');
        expect(myArchivedLocalCopy.isSharedOwner, isTrue);
        expect(myArchivedLocalCopy.detachedFromShared, isTrue);
        expect(myArchivedLocalCopy.linkedRoomId, 'room-bkk');
        expect(myArchivedLocalCopy.daySchedules.first.detachedFromShared, isTrue);

        // JSON 왕복 직렬화 후에도 격리 필드 유지
        final roundTrip = TripItem.fromJson(myArchivedLocalCopy.toJson());
        expect(roundTrip.ownerUserId, 'uid-me');
        expect(roundTrip.detachedFromShared, isTrue);
        expect(roundTrip.linkedRoomId, 'room-bkk');

        // 상대방 원본은 불변 유지
        expect(partnerTrip.ownerUserId, 'uid-partner');
        expect(partnerTrip.isSharedOwner, isFalse);
        expect(partnerTrip.detachedFromShared, isFalse);
      },
    );
  });
}
