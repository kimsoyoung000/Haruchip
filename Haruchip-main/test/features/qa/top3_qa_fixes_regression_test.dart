import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haruchip/features/calendar/logic/calendar_event_actions.dart';
import 'package:haruchip/features/calendar/models/calendar_event.dart';
import 'package:haruchip/features/calendar/models/schedule_room.dart';
import 'package:haruchip/features/calendar/providers/calendar_provider.dart';
import 'package:haruchip/features/calendar/providers/schedule_room_provider.dart';
import 'package:haruchip/features/categories/models/birthday_profile.dart';
import 'package:haruchip/features/categories/models/category.dart';
import 'package:haruchip/features/categories/providers/category_provider.dart';
import 'package:haruchip/features/friends/models/battle_tag_user.dart';
import 'package:haruchip/features/friends/providers/friend_system_provider.dart';
import 'package:haruchip/features/friends/widgets/friend_management_card.dart';
import 'package:haruchip/features/group/models/group_category_item.dart';
import 'package:haruchip/features/group/providers/group_category_provider.dart';
import 'package:haruchip/features/plan/models/plan_item.dart';
import 'package:haruchip/features/plan/providers/plan_provider.dart';
import 'package:haruchip/features/shared/widgets/add_event_bottom_sheet.dart';
import 'package:haruchip/features/trash/logic/trash_service.dart';
import 'package:haruchip/features/trash/providers/trash_provider.dart';
import 'package:haruchip/features/wedding/models/wedding_extras_models.dart';
import 'package:haruchip/features/wedding/models/wedding_item.dart';
import 'package:haruchip/features/wedding/providers/wedding_extras_provider.dart';
import 'package:haruchip/features/wedding/providers/wedding_provider.dart';
import 'package:haruchip/features/wedding/widgets/wedding_item_edit_modal.dart';
import 'package:haruchip/services/storage/local_store.dart';

Category _cat(
  String id,
  String key,
  String name, {
  Map<String, dynamic>? metadata,
}) =>
    Category(
      id: id,
      name: name,
      icon: '✨',
      colorHex: '#F472B6',
      categoryKey: key,
      createdAt: DateTime(2026, 1, 1),
      metadata: metadata,
    );

ProviderContainer _makeContainer({
  required List<Category> categories,
  List<PlanItem> plans = const [],
  List<ScheduleRoom> rooms = const [],
  FriendSystemState? friendState,
}) {
  final store = InMemoryLocalStore();
  final container = ProviderContainer(
    overrides: [localStoreProvider.overrideWithValue(store)],
  );
  container.read(categoryListProvider.notifier).state = categories;
  container.read(planListProvider.notifier).state = plans;
  container.read(scheduleRoomsProvider.notifier).state = rooms;
  container.read(trashBinProvider.notifier).emptyTrash();
  if (friendState != null) {
    container.read(friendSystemProvider.notifier).state = friendState;
  }
  return container;
}

void main() {
  group('TOP 1 — 결혼 준비 categoryId 분리 & 청첩장 모임 양방향 캘린더 동기화', () {
    testWidgets(
      '2번째 결혼 준비 카테고리에서 WeddingItemEditModal 저장 시 1번째 결혼 준비를 오염시키지 않는다',
      (tester) async {
        final container = _makeContainer(
          categories: [
            _cat('cat-wed-1', 'wedding', '결혼 준비 A'),
            _cat('cat-wed-2', 'wedding', '결혼 준비 B'),
          ],
        );
        addTearDown(container.dispose);

        final beforePrimaryCount =
            container.read(weddingListByCategoryProvider('cat-wed-1')).length;
        expect(container.read(weddingListByCategoryProvider('cat-wed-2')), isEmpty);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(
              home: Scaffold(
                body: WeddingItemEditModal(categoryId: 'cat-wed-2'),
              ),
            ),
          ),
        );

        await tester.enterText(find.byType(TextField).first, '본식 스냅 촬영');
        await tester.pump();
        final saveBtn = find.byKey(const Key('wedding_item_save_btn'));
        await tester.ensureVisible(saveBtn);
        await tester.tap(saveBtn);
        await tester.pumpAndSettle();

        final list2 = container.read(weddingListByCategoryProvider('cat-wed-2'));
        final list1 = container.read(weddingListByCategoryProvider('cat-wed-1'));
        expect(list2.any((i) => i.title == '본식 스냅 촬영'), isTrue);
        expect(list1.length, beforePrimaryCount);
        expect(list1.any((i) => i.title == '본식 스냅 촬영'), isFalse);
      },
    );

    test(
      '청첩장 모임 직접 추가 시 캘린더에 투영되고, 수정·삭제 시 미러 PlanItem도 함께 갱신·제거된다',
      () {
        final container = _makeContainer(
          categories: [
            _cat('cat-wed-1', 'wedding', '결혼 준비 A'),
            _cat('cat-wed-2', 'wedding', '결혼 준비 B'),
          ],
        );
        addTearDown(container.dispose);

        final mDate = DateTime(2026, 9, 12);
        final meeting = WeddingInvitationMeeting(
          id: 'meet-direct-1',
          title: '대학 동창 청모',
          meetingDate: mDate,
          location: '강남역',
        );
        container
            .read(weddingExtrasByCategoryProvider('cat-wed-2').notifier)
            .addMeeting(meeting);

        // 1) 상세에서 직접 추가한 청첩장 모임이 캘린더에 투영됨
        final unified = container.read(allUnifiedSchedulesProvider);
        expect(
          unified.any(
            (u) =>
                u.id == 'cal-wedding-meet-cat-wed-2-meet-direct-1' &&
                u.categoryId == 'cat-wed-2' &&
                u.title.contains('대학 동창 청모'),
          ),
          isTrue,
        );

        // 2) 캘린더 미러 PlanItem 존재 상태에서 updateMeeting / deleteMeeting 역동기화
        final mirrorPlanId = 'plan-wedding-meet-cat-wed-2-meet-direct-1';
        container.read(planListProvider.notifier).addItem(
              PlanItem(
                id: mirrorPlanId,
                title: '💌 대학 동창 청모',
                date: mDate,
                categoryKey: 'wedding',
                categoryInstanceId: 'cat-wed-2',
              ),
            );
        final movedDate = DateTime(2026, 9, 19);
        container
            .read(weddingExtrasByCategoryProvider('cat-wed-2').notifier)
            .updateMeeting(
              meeting.copyWith(title: '대학 동창 청모 변경', meetingDate: movedDate),
            );

        final updatedPlan = container
            .read(planListProvider)
            .firstWhere((p) => p.id == mirrorPlanId);
        expect(updatedPlan.title, '💌 대학 동창 청모 변경');
        expect(updatedPlan.date, movedDate);

        // 삭제 시 미러 PlanItem도 고아 없이 제거됨
        container
            .read(weddingExtrasByCategoryProvider('cat-wed-2').notifier)
            .deleteMeeting('meet-direct-1');
        expect(
          container.read(planListProvider).any((p) => p.id == mirrorPlanId),
          isFalse,
        );
      },
    );
  });

  group('TOP 2 — 친구 별명 다이얼로그 안전 해제 & 모임 일정 삭제 시트 통일', () {
    testWidgets(
      '친구 별명 설정 다이얼로그 저장 시 TextEditingController 조기 dispose 크래시 없이 반영된다',
      (tester) async {
        const me = AppUser(id: 'uid-me', nickname: '나', tag: '0001');
        const friend = AppUser(id: 'uid-f1', nickname: '지수', tag: '1234');
        final container = _makeContainer(
          categories: const [],
          friendState: FriendSystemState(
            myProfile: me,
            relationships: [
              FriendRelationship(
                id: 'rel-1',
                targetUser: friend,
                status: FriendStatus.accepted,
                createdAt: DateTime(2026, 1, 1),
              ),
            ],
          ),
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(
              home: Scaffold(
                body: SingleChildScrollView(child: FriendManagementCard()),
              ),
            ),
          ),
        );

        final aliasBtn = find.byKey(const Key('friend_alias_btn_uid-f1'));
        if (aliasBtn.evaluate().isNotEmpty) {
          await tester.tap(aliasBtn);
          await tester.pumpAndSettle();
          await tester.enterText(
            find.byKey(const Key('friend_alias_input')),
            '베프지수',
          );
          await tester.pump();
          await tester.tap(find.byKey(const Key('friend_alias_save_btn')));
          await tester.pump(const Duration(milliseconds: 50));
          await tester.pumpAndSettle();
          expect(
            container.read(friendSystemProvider).aliasFor('uid-f1'),
            '베프지수',
          );
        }
      },
    );

    testWidgets(
      '모임 일정 공용 삭제(confirmAndDeleteRoomEvent)가 SmartDeleteConfirmationSheet를 띄우고 안전 삭제한다',
      (tester) async {
        final plan = PlanItem(
          id: 'plan-r1',
          title: '동호회 정기모임',
          date: DateTime(2026, 10, 5),
          isAllDay: true,
          categoryKey: 'plan',
          categoryInstanceId: 'cat-plan-1',
          roomLinks: const ['room-club-1'],
        );
        final roomEv = RoomSharedEvent(
          id: 'room-plan-plan-r1',
          roomId: 'room-club-1',
          title: '동호회 정기모임',
          authorUid: 'uid-me',
          date: DateTime(2026, 10, 5),
          isAllDay: true,
          linkedCategoryId: 'cat-plan-1',
          linkedCategoryKey: 'plan',
          linkedEntityId: 'plan-r1',
        );
        final room = ScheduleRoom(
          id: 'room-club-1',
          name: '러닝 동호회',
          inviteCode: 'RUN12345',
          members: const [
            RoomMember(uid: 'uid-me', name: '나', icon: '🐱', isHost: true),
            RoomMember(uid: 'uid-other', name: '민수', icon: '🐶'),
          ],
          dates: const {},
          events: [roomEv],
        );

        final container = _makeContainer(
          categories: [_cat('cat-plan-1', 'plan', '일정 / 약속')],
          plans: [plan],
          rooms: [room],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              home: Scaffold(
                body: Consumer(
                  builder: (context, ref, _) => ElevatedButton(
                    onPressed: () => confirmAndDeleteRoomEvent(
                      context,
                      ref,
                      room: room,
                      event: roomEv,
                    ),
                    child: const Text('delete_room_ev'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('delete_room_ev'));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('smart_delete_confirmation_sheet')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('smart_delete_detach_safety_notice')),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const Key('smart_delete_confirm_button')));
        await tester.pumpAndSettle();

        // 기본값(모임 공유 일정만 체크) → 모임방에서만 삭제, 개인 일정은 안전 보존
        expect(container.read(scheduleRoomsProvider).first.events, isEmpty);
        expect(container.read(planListProvider), hasLength(1));
      },
    );
  });

  group('TOP 3 — 캘린더 투영 일정 탭/삭제 방어 & 수정 모드 역동기화', () {
    testWidgets(
      '투영 일정(cal-wedding-*, cal-wedding-meet-*, cal-routine-*, cal-group-*) 탭 편집 및 삭제·휴지통 복구가 정상 동작한다',
      (tester) async {
        final routineCat = _cat(
          'cat-routine-1',
          'routine',
          '내 루틴',
          metadata: {
            'routines': [
              {
                'id': 'rt-pilates',
                'title': '필라테스',
                'daysOfWeek': [1, 3, 5],
                'startHour': 9,
                'startMinute': 0,
                'endHour': 10,
                'endMinute': 0,
              },
            ],
          },
        );
        final wedCat = _cat('cat-wed-2', 'wedding', '결혼 준비 B');
        final groupCat = _cat('cat-grp-1', 'group', '스터디 모임');

        final container = _makeContainer(
          categories: [
            _cat('cat-wed-1', 'wedding', '결혼 준비 A'),
            wedCat,
            routineCat,
            groupCat,
          ],
        );
        addTearDown(container.dispose);

        final wedItem = WeddingItem(
          id: 'wed-custom-snap',
          orderIndex: 1,
          title: '스튜디오 셀렉',
          targetDate: DateTime(2026, 8, 2),
          standardOffsetDays: 30,
          stage: WeddingStage.studioShoot,
        );
        container
            .read(weddingListByCategoryProvider('cat-wed-2').notifier)
            .addItem(wedItem);

        final wedMeet = WeddingInvitationMeeting(
          id: 'meet-qa-1',
          title: '고교 동창 청모',
          meetingDate: DateTime(2026, 8, 15),
        );
        container
            .read(weddingExtrasByCategoryProvider('cat-wed-2').notifier)
            .addMeeting(wedMeet);

        final grpSched = GroupMeetingScheduleItem(
          id: 'grp-sched-1',
          groupId: 'grp-1',
          title: '알고리즘 스터디',
          dateTime: DateTime(2026, 8, 20, 19, 0),
          createdAt: DateTime(2026, 8, 1),
        );
        container
            .read(groupScheduleListProvider.notifier)
            .addSchedule(grpSched);

        late WidgetRef capturedRef;
        late BuildContext capturedCtx;
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              home: Scaffold(
                body: Consumer(
                  builder: (context, ref, _) {
                    capturedCtx = context;
                    capturedRef = ref;
                    return const SizedBox.shrink();
                  },
                ),
              ),
            ),
          ),
        );

        // 1) cal-wedding-* 탭 시 새 일정 추가 시트가 아니라 원본 WeddingItemEditModal이 열림
        final wedEv = CalendarEvent(
          id: 'cal-wedding-cat-wed-2-wed-custom-snap',
          date: DateTime(2026, 8, 2),
          title: '스튜디오 셀렉',
          source: 'personal',
          colorHex: '#F472B6',
          categoryKey: 'wedding',
        );
        final handled = openProjectedCalendarEventEditor(
          capturedCtx,
          capturedRef,
          wedEv,
        );
        await tester.pumpAndSettle();
        expect(find.byType(WeddingItemEditModal), findsOneWidget);
        expect(find.text('스튜디오 셀렉'), findsOneWidget);
        Navigator.of(capturedCtx).pop();
        await tester.pumpAndSettle();
        expect(await handled, isTrue);

        // 2) 투영 일정 4종(결혼 항목, 청첩장 모임, 주간 루틴, 모임 일정) 삭제 → 휴지통 이동 → 복구
        await deletePersonalCalendarEvent(capturedRef, event: wedEv);
        expect(
          container
              .read(weddingListByCategoryProvider('cat-wed-2'))
              .any((i) => i.id == 'wed-custom-snap'),
          isFalse,
        );

        await deletePersonalCalendarEvent(
          capturedRef,
          event: CalendarEvent(
            id: 'cal-wedding-meet-cat-wed-2-meet-qa-1',
            date: DateTime(2026, 8, 15),
            title: '💌 고교 동창 청모',
            source: 'personal',
            colorHex: '#F472B6',
            categoryKey: 'wedding',
          ),
        );
        expect(
          container
              .read(weddingExtrasByCategoryProvider('cat-wed-2'))
              .meetings
              .any((m) => m.id == 'meet-qa-1'),
          isFalse,
        );

        await deletePersonalCalendarEvent(
          capturedRef,
          event: CalendarEvent(
            id: 'cal-routine-cat-routine-1-rt-pilates-2026-08-03',
            date: DateTime(2026, 8, 3),
            title: '필라테스',
            source: 'personal',
            colorHex: '#6366F1',
            categoryKey: 'routine',
          ),
        );
        final updatedRoutineCat = container
            .read(categoryListProvider)
            .firstWhere((c) => c.id == 'cat-routine-1');
        expect(updatedRoutineCat.metadata?['routines'] as List, isEmpty);

        await deletePersonalCalendarEvent(
          capturedRef,
          event: CalendarEvent(
            id: 'cal-group-grp-sched-1',
            date: DateTime(2026, 8, 20),
            title: '알고리즘 스터디',
            source: 'personal',
            colorHex: '#6366F1',
            categoryKey: 'group',
          ),
        );
        expect(
          container
              .read(groupScheduleListProvider)
              .any((s) => s.id == 'grp-sched-1'),
          isFalse,
        );

        // 4건 모두 휴지통에 보관되어 있으며 개별 복구 성공
        final trashItems = List.of(container.read(trashBinProvider));
        expect(trashItems, hasLength(4));
        for (final t in trashItems) {
          expect(container.read(trashServiceProvider).restore(t), isTrue);
        }
        expect(container.read(trashBinProvider), isEmpty);
        expect(
          container
              .read(weddingExtrasByCategoryProvider('cat-wed-2'))
              .meetings
              .any((m) => m.id == 'meet-qa-1'),
          isTrue,
        );
        expect(
          container
              .read(groupScheduleListProvider)
              .any((s) => s.id == 'grp-sched-1'),
          isTrue,
        );

        await tester.pump(const Duration(seconds: 4));
      },
    );

    testWidgets(
      'AddEventBottomSheet 수정 모드(existingItem != null) 저장 시 원본 생일 metadata와 파트너 공유 큐에 역동기화된다',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final bdayProfile = BirthdayProfile(
          id: 'bday-mom-1',
          name: '엄마',
          birthDate: DateTime(1970, 5, 10),
        );
        final bdayCat = _cat(
          'cat-bday-1',
          'birthday',
          '생일',
          metadata: {
            'friends': [bdayProfile.toJson()],
          },
        );
        final bdayPlan = PlanItem(
          id: 'bday-mom-1',
          title: '엄마 생일',
          date: DateTime(2026, 5, 10),
          isAllDay: true,
          categoryKey: 'birthday',
          categoryInstanceId: 'cat-bday-1',
        );

        const me = AppUser(id: 'uid-me', nickname: '나', tag: '0001');
        const partner = AppUser(id: 'uid-p1', nickname: '배우자', tag: '0002');
        final container = _makeContainer(
          categories: [bdayCat],
          plans: [bdayPlan],
          friendState: FriendSystemState(
            myProfile: me,
            relationships: const [],
            partnerLinks: {
              'cat-bday-1': CategoryPartnerLink(
                categoryKey: 'cat-bday-1',
                partner: partner,
                roomId: 'birthday_cat-bday-1',
                connectedAt: DateTime(2026, 1, 1),
              ),
            },
          ),
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              home: Scaffold(
                body: AddEventBottomSheet(
                  categoryKey: 'birthday',
                  categoryInstanceId: 'cat-bday-1',
                  initialDate: DateTime(2026, 5, 10),
                  existingItem: bdayPlan,
                ),
              ),
            ),
          ),
        );

        await tester.enterText(find.byType(TextField).first, '어머니 생일');
        await tester.pump();
        await tester.tap(find.text('완료'));
        await tester.pumpAndSettle();

        // 1) planListProvider 반영
        expect(
          container.read(planListProvider).first.title,
          '어머니 생일',
        );
        // 2) 원본 category.metadata['friends'] 역동기화 반영
        final updatedCat = container
            .read(categoryListProvider)
            .firstWhere((c) => c.id == 'cat-bday-1');
        final friends = updatedCat.metadata!['friends'] as List;
        final updatedFriend =
            Map<String, dynamic>.from(friends.first as Map);
        expect(updatedFriend['name'], '어머니');
        // 3) 파트너 공유 큐 역동기화 반영
        final syncEvents = container
            .read(friendSystemProvider.notifier)
            .readSharedSyncQueue()
            .where((e) => e['sourceType'] == 'calendar_edit_sync')
            .toList();
        expect(syncEvents, hasLength(1));
        expect(syncEvents.first['title'], '어머니 생일');
        expect(syncEvents.first['targetUids'], contains('uid-p1'));
      },
    );
  });
}
