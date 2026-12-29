import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haruchip/core/theme/category_theme_tokens.dart';
import 'package:haruchip/features/auth/providers/auth_provider.dart';
import 'package:haruchip/features/calendar/data/room_remote.dart';
import 'package:haruchip/features/calendar/models/schedule_room.dart';
import 'package:haruchip/features/calendar/providers/schedule_room_provider.dart';
import 'package:haruchip/features/categories/providers/category_provider.dart';
import 'package:haruchip/features/friends/models/battle_tag_user.dart';
import 'package:haruchip/features/friends/providers/friend_system_provider.dart';
import 'package:haruchip/features/friends/widgets/friend_management_card.dart';
import 'package:haruchip/features/plan/models/plan_item.dart';
import 'package:haruchip/features/plan/providers/plan_provider.dart';
import 'package:haruchip/features/professional/models/routine_model.dart';
import 'package:haruchip/features/professional/widgets/routine_category_view.dart';
import 'package:haruchip/services/api/haruchip_api.dart';
import 'package:haruchip/services/api/token_store.dart';

class _RecordingHttpAdapter implements HttpClientAdapter {
  _RecordingHttpAdapter({this.handler});

  final ResponseBody Function(RequestOptions options)? handler;
  final List<({String method, String path, Object? data})> requests = [];

  static ResponseBody jsonResponse(Object? body, [int status = 200]) {
    return ResponseBody.fromString(
      body == null ? '' : jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add((
      method: options.method,
      path: options.path,
      data: options.data,
    ));
    if (handler != null) {
      return handler!(options);
    }
    return jsonResponse(null, 204);
  }

  @override
  void close({bool force = false}) {}
}

HaruchipApi _buildFakeApi(_RecordingHttpAdapter adapter) {
  final tokens = InMemoryTokenStore()..save(access: '100', refresh: 'ref');
  final dio = Dio(
    BaseOptions(
      baseUrl: 'http://fake.local',
      contentType: Headers.jsonContentType,
    ),
  )..httpClientAdapter = adapter;
  return HaruchipApi(tokens: tokens, dio: dio);
}

void main() {
  group('TOP 3: FriendSystemProvider 안정화 및 요청 취소 UX', () {
    test(
      'removeFriend() & blockUser() 시 10초 폴링 타이머 취소, 잔류 메타 정리, 서버 공유방 탈퇴 호출(실패 방어 포함)',
      () async {
        final adapter = _RecordingHttpAdapter(
          handler: (o) {
            if (o.method == 'GET' && o.path == '/api/friends') {
              return _RecordingHttpAdapter.jsonResponse(<dynamic>[]);
            }
            if (o.method == 'GET' && o.path.startsWith('/api/shared-rooms/')) {
              return _RecordingHttpAdapter.jsonResponse({
                'version': 1,
                'payload': <String, dynamic>{},
              });
            }
            if (o.method == 'DELETE' && o.path.contains('/members/me')) {
              // 서버 오프라인/500 오류 시에도 예외를 삼키고 로컬 정리가 유지되어야 함
              return _RecordingHttpAdapter.jsonResponse(
                {'status': 500, 'code': 'E500', 'message': 'server down'},
                500,
              );
            }
            return _RecordingHttpAdapter.jsonResponse(<String, dynamic>{});
          },
        );
        final api = _buildFakeApi(adapter);
        const me = AppUser(id: '100', nickname: '나', tag: 'AA11');
        const partnerA = AppUser(id: '201', nickname: '파트너A', tag: 'BB22');
        const partnerB = AppUser(id: '202', nickname: '파트너B', tag: 'CC33');

        final container = ProviderContainer(
          overrides: [
            haruchipApiProvider.overrideWithValue(api),
            currentUserProvider.overrideWith((ref) => me),
          ],
        );
        addTearDown(container.dispose);

        final catNotifier = container.read(categoryListProvider.notifier);
        final coupleA = catNotifier.addCategory(
          categoryKey: 'couple',
          name: '커플 A',
          emoji: 'simple_heart',
          colorHex: '#FF8DA1',
        );
        final coupleB = catNotifier.addCategory(
          categoryKey: 'couple',
          name: '커플 B',
          emoji: 'simple_heart',
          colorHex: '#98F5E1',
        );

        final notifier = container.read(friendSystemProvider.notifier);
        notifier.receiveFriendRequest(
          FriendRequestItem(id: 'in_a', fromUser: partnerA, createdAt: DateTime.now()),
        );
        notifier.receiveFriendRequest(
          FriendRequestItem(id: 'in_b', fromUser: partnerB, createdAt: DateTime.now()),
        );
        await notifier.acceptFriendRequest('in_a');
        await notifier.acceptFriendRequest('in_b');

        await notifier.connectCategoryPartner(
          categoryKey: 'couple',
          categoryId: coupleA.id,
          partner: partnerA,
        );
        await notifier.connectCategoryPartner(
          categoryKey: 'couple',
          categoryId: coupleB.id,
          partner: partnerB,
        );

        expect(notifier.hasActivePartnerTimer(coupleA.id), isTrue);
        expect(notifier.hasActivePartnerTimer(coupleB.id), isTrue);

        // 1) removeFriend(partnerA)
        notifier.removeFriend(partnerA.id);
        await Future<void>.delayed(const Duration(milliseconds: 20));

        expect(notifier.hasActivePartnerTimer(coupleA.id), isFalse);
        expect(notifier.hasActivePartnerTimer(coupleB.id), isTrue);
        final updatedA = container
            .read(categoryListProvider)
            .firstWhere((c) => c.id == coupleA.id);
        expect(updatedA.metadata?['partnerUid'], isNull);
        expect(updatedA.metadata?['partnerRoomId'], isNull);
        expect(updatedA.metadata?['coEditors'], isNull);
        expect(
          adapter.requests.any(
            (r) =>
                r.method == 'DELETE' &&
                r.path.startsWith('/api/shared-rooms/') &&
                r.path.endsWith('/members/me') &&
                r.path.contains(coupleA.id),
          ),
          isTrue,
        );

        // 2) blockUser(partnerB)
        notifier.blockUser(partnerB);
        await Future<void>.delayed(const Duration(milliseconds: 20));

        expect(notifier.hasActivePartnerTimer(coupleB.id), isFalse);
        final updatedB = container
            .read(categoryListProvider)
            .firstWhere((c) => c.id == coupleB.id);
        expect(updatedB.metadata?['partnerUid'], isNull);
        expect(updatedB.metadata?['partnerRoomId'], isNull);
        expect(updatedB.metadata?['coEditors'], isNull);
        expect(
          adapter.requests.any(
            (r) =>
                r.method == 'DELETE' &&
                r.path.startsWith('/api/shared-rooms/') &&
                r.path.endsWith('/members/me') &&
                r.path.contains(coupleB.id),
          ),
          isTrue,
        );
      },
    );

    test(
      'acceptFriendRequest() & rejectFriendRequest() 서버 404/409 실패 시 상태 롤백 및 안내 메시지 반환',
      () async {
        final adapter = _RecordingHttpAdapter(
          handler: (o) {
            if (o.method == 'GET' && o.path == '/api/friends') {
              return _RecordingHttpAdapter.jsonResponse(<dynamic>[]);
            }
            if (o.method == 'POST' && o.path == '/api/friends/301/accept') {
              return _RecordingHttpAdapter.jsonResponse(
                {'status': 404, 'code': 'F404', 'message': 'not found'},
                404,
              );
            }
            if (o.method == 'DELETE' && o.path == '/api/friends/302') {
              return _RecordingHttpAdapter.jsonResponse(
                {'status': 409, 'code': 'F409', 'message': 'already handled'},
                409,
              );
            }
            return _RecordingHttpAdapter.jsonResponse(null, 204);
          },
        );
        final api = _buildFakeApi(adapter);
        const me = AppUser(id: '100', nickname: '나', tag: 'AA11');
        const user404 = AppUser(id: '301', nickname: '취소유저', tag: 'D404');
        const user409 = AppUser(id: '302', nickname: '중복유저', tag: 'C409');

        final container = ProviderContainer(
          overrides: [
            haruchipApiProvider.overrideWithValue(api),
            currentUserProvider.overrideWith((ref) => me),
          ],
        );
        addTearDown(container.dispose);

        final notifier = container.read(friendSystemProvider.notifier);
        notifier.receiveFriendRequest(
          FriendRequestItem(id: 'req_404', fromUser: user404, createdAt: DateTime.now()),
        );
        notifier.receiveFriendRequest(
          FriendRequestItem(id: 'req_409', fromUser: user409, createdAt: DateTime.now()),
        );

        // 404 -> 수락 롤백
        final acceptRes = await notifier.acceptFriendRequest('req_404');
        expect(acceptRes.ok, isFalse);
        expect(acceptRes.error, isNotNull);
        expect(container.read(friendSystemProvider).isFriend('301'), isFalse);
        expect(
          container
              .read(friendSystemProvider)
              .incomingRequests
              .any((r) => r.id == 'req_404'),
          isTrue,
        );

        // 409 -> 거절 롤백
        final rejectRes = await notifier.rejectFriendRequest('req_409');
        expect(rejectRes.ok, isFalse);
        expect(rejectRes.error, isNotNull);
        expect(
          container
              .read(friendSystemProvider)
              .incomingRequests
              .any((r) => r.id == 'req_409'),
          isTrue,
        );
      },
    );

    test('setFriendAlias()는 친구가 아닌 uid에 대해 accepted 관계를 임의 생성하지 않는다', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(friendSystemProvider.notifier);
      const strangerUid = 'stranger_999';
      const pendingUser = AppUser(id: 'user_soyoung_7f2k', nickname: '소영', tag: '7F2K');

      // 1) 전혀 모르는 uid
      notifier.setFriendAlias(strangerUid, '임의친구');
      expect(container.read(friendSystemProvider).isFriend(strangerUid), isFalse);
      expect(container.read(friendSystemProvider).relationshipFor(strangerUid), isNull);

      // 2) 요청 대기 중(pending) uid
      await notifier.sendFriendRequest(pendingUser);
      notifier.setFriendAlias(pendingUser.id, '아직친구아님');
      expect(container.read(friendSystemProvider).isFriend(pendingUser.id), isFalse);
      expect(container.read(friendSystemProvider).aliasFor(pendingUser.id), isNull);

      // 3) 정식 친구 수락 이후에만 별명 설정 가능
      notifier.receiveFriendRequest(
        FriendRequestItem(id: 'req_ok', fromUser: pendingUser, createdAt: DateTime.now()),
      );
      await notifier.acceptFriendRequest('req_ok');
      notifier.setFriendAlias(pendingUser.id, '소영이');
      expect(container.read(friendSystemProvider).aliasFor(pendingUser.id), '소영이');
    });

    testWidgets(
      'FriendManagementCard: 보낸 친구 요청 취소 버튼으로 pending 요청이 즉시 취소된다',
      (tester) async {
        final container = ProviderContainer();
        addTearDown(container.dispose);

        const target = AppUser(id: 'user_yong_9a4m', nickname: '용이', tag: '9A4M');
        await container.read(friendSystemProvider.notifier).sendFriendRequest(target);
        expect(container.read(friendSystemProvider).hasSentRequest(target.id), isTrue);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(
              home: Scaffold(
                body: SingleChildScrollView(
                  child: FriendManagementCard(),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('보낸 친구 요청 (1)'), findsOneWidget);
        final cancelBtn = find.byKey(Key('friend_cancel_request_${target.id}'));
        expect(cancelBtn, findsOneWidget);

        await tester.tap(cancelBtn);
        await tester.pumpAndSettle();

        expect(container.read(friendSystemProvider).hasSentRequest(target.id), isFalse);
        expect(find.text('보낸 친구 요청 (1)'), findsNothing);
      },
    );
  });

  group('TOP 3/4: ScheduleRoomListNotifier 동기화 및 고아 roomLinks 정리', () {
    test('오프라인 모드에서 inviteFriendsToRoom / leaveRoom / deleteRoom 정상 동작 및 고아 roomLinks 제거', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final roomNotifier = container.read(scheduleRoomsProvider.notifier);
      final planNotifier = container.read(planListProvider.notifier);

      final roomA = roomNotifier.createRoom(
        name: '주말 모임 A',
        hostMember: const RoomMember(uid: 'me', name: '나', icon: 'simple_chick', isHost: true),
      );
      final roomB = roomNotifier.createRoom(
        name: '주말 모임 B',
        hostMember: const RoomMember(uid: 'me', name: '나', icon: 'simple_chick', isHost: true),
      );

      // 친구 초대 (오프라인 정상 동작)
      roomNotifier.inviteFriendsToRoom(roomA.id, const [
        BattleTagUser(uid: 'u2', nickname: '소영', tag: '7F2K'),
      ]);
      expect(
        container
            .read(scheduleRoomsProvider)
            .firstWhere((r) => r.id == roomA.id)
            .members
            .any((m) => m.uid == 'u2'),
        isTrue,
      );

      // 개인 일정에 roomA, roomB 동시 연결
      final linkedPlan = PlanItem(
        id: 'plan-orphan-check',
        categoryKey: 'plan',
        title: '공유 약속',
        date: DateTime(2026, 12, 30),
        roomLinks: [roomA.id, roomB.id],
      );
      planNotifier.addItem(linkedPlan);

      // roomA 삭제 -> roomA 고아 참조 제거, roomB는 유지
      roomNotifier.deleteRoom(roomA.id);
      expect(
        container.read(scheduleRoomsProvider).any((r) => r.id == roomA.id),
        isFalse,
      );
      final updatedPlan = container
          .read(planListProvider)
          .firstWhere((p) => p.id == 'plan-orphan-check');
      expect(updatedPlan.roomLinks, [roomB.id]);

      // 혼자 남은 roomB 나가기 (오프라인 정상 동작)
      expect(roomNotifier.leaveRoom(roomB.id, 'me'), isTrue);
      expect(
        container.read(scheduleRoomsProvider).any((r) => r.id == roomB.id),
        isFalse,
      );
    });

    test('온라인 모드에서 inviteFriendsToRoom / leaveRoom / deleteRoom 이 원격 API 를 안전하게 호출한다', () async {
      final adapter = _RecordingHttpAdapter(
        handler: (o) {
          if (o.method == 'GET' && o.path == '/api/rooms') {
            return _RecordingHttpAdapter.jsonResponse([
              {
                'id': 'room-sync-1',
                'name': '동기화 방 1',
                'categoryTag': '모임',
                'inviteCode': 'HC-SYNC01',
                'sharedEventColorHex': '#FFE699',
                'members': [
                  {'uid': '1', 'name': '나', 'icon': 'simple_chick', 'colorHex': '#FFE699', 'isHost': true},
                ],
                'dates': <String, dynamic>{},
                'events': <dynamic>[],
                'meetingComments': <dynamic>[],
              },
              {
                'id': 'room-sync-2',
                'name': '동기화 방 2',
                'categoryTag': '모임',
                'inviteCode': 'HC-SYNC02',
                'sharedEventColorHex': '#FFE699',
                'members': [
                  {'uid': '1', 'name': '나', 'icon': 'simple_chick', 'colorHex': '#FFE699', 'isHost': true},
                ],
                'dates': <String, dynamic>{},
                'events': <dynamic>[],
                'meetingComments': <dynamic>[],
              },
            ]);
          }
          if (o.method == 'POST' && o.path == '/api/rooms/room-sync-1/invites') {
            // 현재 백엔드 미배포 시나리오(404) -> 에러 없이 안전하게 삼켜져야 함
            return _RecordingHttpAdapter.jsonResponse(
              {'status': 404, 'code': 'C004', 'message': 'not found'},
              404,
            );
          }
          return _RecordingHttpAdapter.jsonResponse(null, 204);
        },
      );
      final remote = ApiRoomRemote(
        _buildFakeApi(adapter),
        authChanges: Stream.value(const RoomUser(uid: '1', displayName: '나')),
        pollInterval: const Duration(minutes: 5),
      );

      final container = ProviderContainer(
        overrides: [roomRemoteProvider.overrideWithValue(remote)],
      );
      addTearDown(container.dispose);
      container.listen(scheduleRoomsProvider, (_, __) {});

      // 초기 방 로드 대기
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(container.read(scheduleRoomsProvider).length, 2);

      final notifier = container.read(scheduleRoomsProvider.notifier);
      notifier.inviteFriendsToRoom('room-sync-1', const [
        BattleTagUser(uid: '2', nickname: '친구', tag: '1234'),
      ]);
      expect(notifier.leaveRoom('room-sync-2', '1'), isTrue);
      notifier.deleteRoom('room-sync-1');

      await Future<void>.delayed(const Duration(milliseconds: 40));

      expect(
        adapter.requests.any(
          (r) => r.method == 'POST' && r.path == '/api/rooms/room-sync-1/invites',
        ),
        isTrue,
      );
      expect(
        adapter.requests.any(
          (r) => r.method == 'DELETE' && r.path == '/api/rooms/room-sync-2/members/me',
        ),
        isTrue,
      );
      expect(
        adapter.requests.any(
          (r) => r.method == 'DELETE' && r.path == '/api/rooms/room-sync-1',
        ),
        isTrue,
      );
      // 404 초대 엔드포인트는 roomSyncErrorProvider 에 오류를 띄우지 않음
      expect(container.read(roomSyncErrorProvider), isNull);
    });
  });

  group('TOP 4: RoutineCategoryView 복수 인스턴스 테마 분리', () {
    testWidgets('서로 다른 색상의 루틴 카테고리 2개가 각자의 category.id 테마 토큰으로 독립 렌더링된다', (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final catNotifier = container.read(categoryListProvider.notifier);
      final routinePink = catNotifier.addCategory(
        categoryKey: 'routine',
        name: '아침 루틴',
        emoji: 'simple_clock',
        colorHex: '#FF8DA1',
      );
      final routineMint = catNotifier.addCategory(
        categoryKey: 'routine',
        name: '운동 루틴',
        emoji: 'simple_clock',
        colorHex: '#98F5E1',
      );

      final expectedPink = CategoryThemeTokens.fromCategory(routinePink);
      final expectedMint = CategoryThemeTokens.fromCategory(routineMint);
      expect(expectedPink.accentColor, isNot(expectedMint.accentColor));

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: Column(
                  children: [
                    RoutineCategoryView(
                      key: const Key('routine_view_pink'),
                      categoryId: routinePink.id,
                      routines: const <RoutineItem>[],
                      onRoutinesChanged: (_) {},
                      onOpenAddModal: () {},
                    ),
                    RoutineCategoryView(
                      key: const Key('routine_view_mint'),
                      categoryId: routineMint.id,
                      routines: const <RoutineItem>[],
                      onRoutinesChanged: (_) {},
                      onOpenAddModal: () {},
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final pinkIcon = tester.widget<Icon>(
        find.descendant(
          of: find.byKey(const Key('routine_view_pink')),
          matching: find.byIcon(Icons.alarm_outlined),
        ),
      );
      final mintIcon = tester.widget<Icon>(
        find.descendant(
          of: find.byKey(const Key('routine_view_mint')),
          matching: find.byIcon(Icons.alarm_outlined),
        ),
      );

      expect(pinkIcon.color, expectedPink.accentTextColor);
      expect(mintIcon.color, expectedMint.accentTextColor);
      expect(pinkIcon.color, isNot(mintIcon.color));
    });
  });
}
