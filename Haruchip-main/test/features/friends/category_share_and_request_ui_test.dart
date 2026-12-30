import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haruchip/core/security/input_sanitizer.dart';
import 'package:haruchip/features/calendar/models/schedule_room.dart';
import 'package:haruchip/features/calendar/providers/schedule_room_provider.dart';
import 'package:haruchip/features/calendar/screens/schedule_room_list_screen.dart';
import 'package:haruchip/features/categories/providers/category_provider.dart';
import 'package:haruchip/features/friends/models/battle_tag_user.dart';
import 'package:haruchip/features/friends/providers/friend_system_provider.dart';
import 'package:haruchip/features/friends/widgets/friend_management_card.dart';
import 'package:haruchip/features/friends/widgets/partner_soft_dropdown_button.dart';
import 'package:haruchip/features/trash/logic/trash_service.dart';
import 'package:haruchip/features/travel/models/trip_item.dart';
import 'package:haruchip/features/travel/providers/travel_provider.dart';

void main() {
  group('1. 소셜 로그인 랜덤 닉네임 자동 배정', () {
    test('generateRandomNickname 은 2~10자, 금칙어·공백 없는 유효한 닉네임을 생성한다', () {
      for (var i = 0; i < 30; i++) {
        final nick = generateRandomNickname();
        expect(HaruInputSanitizer.validateNickname(nick), isNull);
        expect(nick.contains(' '), isFalse);
      }
    });
  });

  group('2. 친구 요청 & 모임 요청 상태/UI 보완', () {
    testWidgets('친구 요청 보낸 화면: 회색 `OOO 요청중...` + [취소], 받은 화면: [수락] / [X]',
        (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      const sentTarget =
          AppUser(id: 'u_sent', nickname: '용이', tag: '9A4M');
      const incomingUser =
          AppUser(id: 'u_in', nickname: '민지', tag: '3C8P');

      final notifier = container.read(friendSystemProvider.notifier);
      await notifier.sendFriendRequest(sentTarget);
      notifier.receiveFriendRequest(
        FriendRequestItem(
          id: 'in_1',
          fromUser: incomingUser,
          createdAt: DateTime.now(),
        ),
      );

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
      await tester.pumpAndSettle();

      // 보낸 요청: `용이 요청중...` + [취소]
      expect(find.text('용이 요청중...'), findsOneWidget);
      expect(find.byKey(const Key('friend_cancel_request_u_sent')),
          findsOneWidget);

      // 받은 요청: [수락] / [X(거절)]
      expect(find.byKey(const Key('friend_accept_request_in_1')),
          findsOneWidget);
      expect(find.byKey(const Key('friend_reject_request_in_1')),
          findsOneWidget);

      // 수락 시 즉시 친구 목록에 활성화
      await tester.tap(find.byKey(const Key('friend_accept_request_in_1')));
      await tester.pumpAndSettle();
      expect(container.read(friendSystemProvider).isFriend('u_in'), isTrue);

      // 보낸 요청 취소 시 즉시 제거
      await tester.tap(find.byKey(const Key('friend_cancel_request_u_sent')));
      await tester.pumpAndSettle();
      expect(
          container.read(friendSystemProvider).hasSentRequest('u_sent'), isFalse);
    });

    testWidgets('모임 요청: 보낸 사람 `OOO 요청중...` + [취소], 받는 사람 인라인 [수락]/[X]',
        (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final roomNotifier = container.read(scheduleRoomsProvider.notifier);
      final room = roomNotifier.createRoom(
        name: '주말 브런치',
        hostMember: const RoomMember(
          uid: 'me',
          name: '소영',
          icon: 'simple_chick',
          isHost: true,
        ),
      );
      roomNotifier.sendRoomInvitations(room.id, const [
        BattleTagUser(uid: 'u_friend', nickname: '민수', tag: '4821'),
      ]);

      // 받은 모임 요청 1건 추가
      container.read(pendingRoomInvitationsProvider.notifier).state = [
        RoomInvitation(
          id: 'inv_1',
          roomId: 'room_incoming_1',
          roomName: '제주도 번개',
          categoryTag: '여행',
          inviterName: '지민',
          createdAt: DateTime.now(),
        ),
      ];

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: ScheduleRoomListScreen()),
        ),
      );
      await tester.pumpAndSettle();

      // 보낸 사람 화면: 카드에 `민수 요청중...` + 취소 버튼
      expect(find.text('민수 요청중...'), findsOneWidget);
      expect(
        find.byKey(Key('room_card_cancel_invite_${room.id}_u_friend')),
        findsOneWidget,
      );

      // 받는 사람 화면: 인라인 받은 모임 요청 + [수락] / [X]
      expect(find.byKey(const Key('inline_room_invite_card_inv_1')),
          findsOneWidget);
      expect(find.byKey(const Key('inline_room_invite_accept_inv_1')),
          findsOneWidget);
      expect(find.byKey(const Key('inline_room_invite_reject_inv_1')),
          findsOneWidget);

      // 보낸 요청 취소
      await tester.tap(
        find.byKey(Key('room_card_cancel_invite_${room.id}_u_friend')),
      );
      await tester.pumpAndSettle();
      expect(find.text('민수 요청중...'), findsNothing);

      // 받은 요청 수락 → 즉시 참여 중인 모임 목록에 활성화
      await tester
          .tap(find.byKey(const Key('inline_room_invite_accept_inv_1')));
      await tester.pumpAndSettle();
      expect(
        container
            .read(scheduleRoomsProvider)
            .any((r) => r.id == 'room_incoming_1'),
        isTrue,
      );
    });
  });

  group('3. 카테고리 연동 요청 시스템 (커플 · 여행 · 군대 · 결혼준비)', () {
    test('친구가 아닌 사람에게는 카테고리 연동 요청을 보낼 수 없다', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      const stranger =
          AppUser(id: 'u_stranger', nickname: '낯선사람', tag: '1111');
      final res = await container
          .read(friendSystemProvider.notifier)
          .sendCategoryShareRequest(
            categoryKey: 'couple',
            target: stranger,
          );
      expect(res.ok, isFalse);
      expect(res.error, contains('친구'));
    });

    test('여행 연동 요청 수락 시 여행 카테고리 없으면 자동 생성 + 특정 여행 1개만 추가·연동', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      // B에게 여행 카테고리가 없는 상태로 초기화
      container.read(categoryListProvider.notifier).state = const [];
      container.read(travelTripListProvider.notifier).state = const [];

      const sender = AppUser(id: 'u_a', nickname: '소영', tag: '7F2K');
      final sharedTrip = TripItem(
        id: 'trip_jeju_1',
        destination: '제주도 2박3일',
        startDate: DateTime(2027, 3, 10),
        endDate: DateTime(2027, 3, 12),
        themeColorHex: '#0369A1',
      );
      final req = CategoryShareRequest(
        id: 'csr_travel_1',
        categoryKey: 'travel',
        categoryName: '여행',
        scope: CategoryShareScope.trip,
        targetTripId: sharedTrip.id,
        targetTripTitle: sharedTrip.destination,
        tripSnapshot: sharedTrip.toJson(),
        roomId: 'travel_trip_trip_jeju_1_a_b',
        fromUser: sender,
        toUser: container.read(friendSystemProvider).myProfile,
        direction: 'incoming',
        createdAt: DateTime.now(),
      );

      final notifier = container.read(friendSystemProvider.notifier);
      notifier.receiveCategoryShareRequest(req);
      expect(
        req.incomingMessage,
        '소영 #7F2K님에게 [여행] 카테고리 요청이 왔습니다.',
      );

      final accepted = await notifier.acceptCategoryShareRequest(req.id);
      expect(accepted.ok, isTrue);

      // B에게 여행 카테고리가 자동 생성되었고 그 안에 해당 여행 1건만 추가됨
      final travelCats = container
          .read(categoryListProvider)
          .where((c) => c.categoryKey == 'travel' && !c.isDeleted)
          .toList();
      expect(travelCats.length, 1);

      final trips = container.read(travelTripListProvider);
      expect(trips.length, 1);
      expect(trips.first.id, 'trip_jeju_1');
      expect(trips.first.categoryId, travelCats.first.id);
    });

    test('이미 여행 카테고리가 있으면 기존 여행 목록에 요청한 여행 1개만 추가되고 기존 여행은 유지된다',
        () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final existingCat =
          container.read(categoryListProvider.notifier).addCategory(
                categoryKey: 'travel',
                name: '내 여행',
                emoji: 'simple_airplane',
                colorHex: '#A9DEF9',
              );
      final myExistingTrip = TripItem(
        id: 'trip_busan_mine',
        destination: '부산 혼자 여행',
        startDate: DateTime(2027, 1, 5),
        endDate: DateTime(2027, 1, 7),
        themeColorHex: '#0369A1',
        categoryId: existingCat.id,
      );
      container.read(travelTripListProvider.notifier).state = [myExistingTrip];

      const sender = AppUser(id: 'u_a', nickname: '소영', tag: '7F2K');
      final sharedTrip = TripItem(
        id: 'trip_osaka_shared',
        destination: '오사카 우정여행',
        startDate: DateTime(2027, 4, 1),
        endDate: DateTime(2027, 4, 4),
        themeColorHex: '#0369A1',
      );
      final req = CategoryShareRequest(
        id: 'csr_travel_2',
        categoryKey: 'travel',
        categoryName: '여행',
        scope: CategoryShareScope.trip,
        targetTripId: sharedTrip.id,
        targetTripTitle: sharedTrip.destination,
        tripSnapshot: sharedTrip.toJson(),
        roomId: 'travel_trip_trip_osaka_shared_a_b',
        fromUser: sender,
        toUser: container.read(friendSystemProvider).myProfile,
        direction: 'incoming',
        createdAt: DateTime.now(),
      );

      final notifier = container.read(friendSystemProvider.notifier);
      notifier.receiveCategoryShareRequest(req);
      await notifier.acceptCategoryShareRequest(req.id);

      // 여행 카테고리가 중복 생성되지 않고 기존 카테고리에 1건만 추가됨
      final travelCats = container
          .read(categoryListProvider)
          .where((c) => c.categoryKey == 'travel' && !c.isDeleted)
          .toList();
      expect(travelCats.length, 1);

      final trips = container.read(travelTripListProvider);
      expect(trips.length, 2);
      expect(trips.any((t) => t.id == 'trip_busan_mine'), isTrue);
      expect(
        trips.any(
          (t) => t.id == 'trip_osaka_shared' && t.categoryId == existingCat.id,
        ),
        isTrue,
      );

      // 삭제 격리 확인: 한쪽에서 삭제해도 detachedFromShared = true 로 내 휴지통에만 격리
      final sharedStored =
          trips.firstWhere((t) => t.id == 'trip_osaka_shared');
      final trashItem = container.read(trashServiceProvider).trashTravelTrip(
            trip: sharedStored,
            ownerUserId: container.read(friendSystemProvider).myProfile.id,
            deleteForCompanions: false,
          );
      expect(trashItem.detachedFromShared, isTrue);
      expect(
        container
            .read(friendSystemProvider)
            .partnerLinks
            .containsKey('travel_trip:trip_osaka_shared'),
        isFalse,
      );
    });

    testWidgets(
        '설정 -> 친구 -> [카테고리 요청] 탭에서 요청 문구와 [수락]/[거절] 및 보낸 요청 [취소]가 동작한다',
        (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      const sender = AppUser(id: 'u_sender', nickname: '소영', tag: '7F2K');
      final notifier = container.read(friendSystemProvider.notifier);
      notifier.receiveCategoryShareRequest(
        CategoryShareRequest(
          id: 'csr_couple_1',
          categoryKey: 'couple',
          categoryName: '커플',
          scope: CategoryShareScope.category,
          roomId: 'couple_a_b',
          fromUser: sender,
          toUser: container.read(friendSystemProvider).myProfile,
          direction: 'incoming',
          createdAt: DateTime.now(),
        ),
      );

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
      await tester.pumpAndSettle();

      // [카테고리 요청] 탭 전환
      await tester.tap(find.byKey(const Key('friend_tab_category_requests')));
      await tester.pumpAndSettle();

      expect(
        find.text('소영 #7F2K님에게 [커플] 카테고리 요청이 왔습니다.'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('category_req_accept_csr_couple_1')),
          findsOneWidget);
      expect(find.byKey(const Key('category_req_reject_csr_couple_1')),
          findsOneWidget);

      await tester.tap(find.byKey(const Key('category_req_accept_csr_couple_1')));
      await tester.pumpAndSettle();

      expect(
        container.read(friendSystemProvider).incomingCategoryRequests,
        isEmpty,
      );
      expect(
        container
            .read(friendSystemProvider)
            .partnerLinks
            .values
            .any((l) => l.partner.id == 'u_sender'),
        isTrue,
      );
    });

    testWidgets(
        'PartnerSoftDropdownButton: 친구 선택 시 `OOO님 요청중...` + [취소]가 표시된다',
        (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      const friend = BattleTagUser(
        uid: 'user_soyoung_7f2k',
        nickname: '소영',
        tag: '7F2K',
        avatarIcon: 'simple_rabbit',
      );
      final notifier = container.read(friendSystemProvider.notifier);
      notifier.receiveFriendRequest(
        FriendRequestItem(
          id: 'r_partner_1',
          fromUser: friend,
          createdAt: DateTime.now(),
        ),
      );
      await notifier.acceptFriendRequest('r_partner_1');

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Scaffold(
              appBar: AppBar(
                title: const Text('커플'),
                actions: const [
                  PartnerSoftDropdownButton(
                    categoryKey: 'couple',
                    categoryName: '커플',
                  ),
                ],
              ),
              body: const SizedBox.shrink(),
            ),
          ),
        ),
      );

      await tester.tap(
        find.byKey(const Key('partner_share_dropdown_button_couple')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('partner_invite_from_friends_btn')));
      await tester.pumpAndSettle();

      // 친구 목록에서 선택 후 [요청] 클릭
      await tester.tap(find.text('요청'));
      await tester.pumpAndSettle();

      // 다시 드롭다운 오픈 -> 회색 `소영님 요청중...` + [취소]
      await tester.tap(
        find.byKey(const Key('partner_share_dropdown_button_couple')),
      );
      await tester.pumpAndSettle();
      expect(find.text('소영님 요청중...'), findsOneWidget);
      expect(find.text('취소'), findsOneWidget);

      // [취소] 클릭 -> 요청 취소
      await tester.tap(find.text('취소'));
      await tester.pumpAndSettle();
      expect(
        container.read(friendSystemProvider).outgoingCategoryRequests,
        isEmpty,
      );
    });
  });
}
