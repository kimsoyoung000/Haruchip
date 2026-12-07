import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haruchip/features/calendar/data/room_remote.dart';
import 'package:haruchip/features/calendar/models/schedule_room.dart';
import 'package:haruchip/features/calendar/providers/schedule_room_provider.dart';
import 'package:haruchip/services/api/haruchip_api.dart';
import 'package:haruchip/services/api/token_store.dart';

/// 모임방 서버 동기화 — 하루칩 백엔드(`/api/rooms`)를 흉내 내는 메모리 서버 하나를 두 사용자가 같이 쓴다.
/// 실제 [ApiRoomRemote] → Dio → (가짜 HTTP 어댑터) 경로를 그대로 타므로, 서버 JSON → [ScheduleRoom]
/// 변환과 provider 동기화 흐름을 함께 검증한다. (서버 쪽 권한 검증은 백엔드 테스트가 맡는다)
const _host = RoomUser(uid: '1', displayName: '소은');
const _friend = RoomUser(uid: '2', displayName: '민수');

class _FakeRoomServer implements HttpClientAdapter {
  final rooms = <String, Map<String, dynamic>>{};
  final codes = <String, ({String roomId, DateTime expiresAt})>{};
  var _seq = 0;

  String _newCode() => 'HC-T${(++_seq).toString().padLeft(5, '0')}';

  Map<String, dynamic> _roomJson(Map<String, dynamic> r) {
    final dates = <String, List<String>>{};
    (r['availability'] as Map<String, Set<String>>).forEach((uid, ds) {
      for (final d in ds) {
        dates.putIfAbsent(d, () => []).add(uid);
      }
    });
    final members = [...(r['members'] as List<Map<String, dynamic>>)]
      ..sort((a, b) => (b['isHost'] == true ? 1 : 0) - (a['isHost'] == true ? 1 : 0));
    return {
      'id': r['id'],
      'name': r['name'],
      'categoryTag': r['categoryTag'],
      'inviteCode': r['inviteCode'],
      'sharedEventColorHex': r['color'],
      'hostUid': r['hostUid'],
      'confirmedDate': r['confirmedDate'],
      'members': members,
      'dates': dates,
      'meetingComments': r['comments'],
      'events': r['events'],
    };
  }

  ResponseBody _json(Object? body, [int status = 200]) => ResponseBody.fromString(
        body == null ? '' : jsonEncode(body),
        status,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    final me = (o.headers['Authorization'] as String?)?.replaceFirst('Bearer ', '');
    if (me == null) return _json({'status': 401, 'code': 'C002', 'message': '로그인이 필요합니다.'}, 401);
    final body = (o.data as Map?)?.cast<String, dynamic>() ?? const {};
    final path = o.path;
    final seg = path.split('/'); // ['', 'api', 'rooms', ...]

    if (o.method == 'GET' && path == '/api/rooms') {
      final mine = rooms.values
          .where((r) => (r['members'] as List<Map<String, dynamic>>).any((m) => m['uid'] == me))
          .map(_roomJson)
          .toList();
      return _json(mine);
    }
    if (o.method == 'POST' && path == '/api/rooms') {
      final id = 'room-${++_seq}';
      final code = _newCode();
      final m = body['member'] as Map;
      rooms[id] = {
        'id': id,
        'name': body['name'],
        'categoryTag': body['categoryTag'] ?? '모임',
        'inviteCode': code,
        'color': '#FFE699',
        'hostUid': me,
        'confirmedDate': null,
        'members': <Map<String, dynamic>>[
          {'uid': me, 'name': m['name'], 'icon': m['icon'], 'colorHex': m['colorHex'], 'isHost': true},
        ],
        'availability': <String, Set<String>>{},
        'comments': <Map<String, dynamic>>[],
        'events': <Map<String, dynamic>>[],
      };
      codes[code] = (roomId: id, expiresAt: DateTime.now().add(kInviteCodeLifetime));
      return _json(_roomJson(rooms[id]!), 201);
    }
    if (o.method == 'POST' && path == '/api/rooms/join') {
      final code = (body['code'] as String).toUpperCase();
      final c = codes[code];
      if (c == null) return _json({'result': 'notFound'});
      if (c.expiresAt.isBefore(DateTime.now())) return _json({'result': 'expired'});
      final r = rooms[c.roomId]!;
      final members = r['members'] as List<Map<String, dynamic>>;
      if (members.any((m) => m['uid'] == me)) return _json({'result': 'alreadyMember', 'roomId': r['id']});
      final m = body['member'] as Map;
      members.add({'uid': me, 'name': m['name'], 'icon': m['icon'], 'colorHex': m['colorHex'], 'isHost': false});
      return _json({'result': 'joined', 'roomId': r['id']});
    }
    final r = seg.length > 3 ? rooms[seg[3]] : null;
    if (r == null) return _json({'status': 404, 'code': 'R001', 'message': '모임방을 찾을 수 없습니다.'}, 404);
    final action = seg.length > 4 ? seg.sublist(4).join('/') : '';
    switch ((o.method, action)) {
      case ('PUT', 'availability/me'):
        (r['availability'] as Map<String, Set<String>>)[me] = (body['dates'] as Map).keys.cast<String>().toSet();
        return _json(null, 204);
      case ('PUT', 'confirmed-date'):
        if (r['hostUid'] != me) return _json({'status': 403, 'code': 'R002', 'message': '방장만 할 수 있는 작업입니다.'}, 403);
        r['confirmedDate'] = body['date'];
        return _json(null, 204);
      case ('POST', 'comments'):
        final member = (r['members'] as List<Map<String, dynamic>>).firstWhere((m) => m['uid'] == me);
        (r['comments'] as List<Map<String, dynamic>>).add({
          'id': body['id'],
          'authorUid': me,
          'authorName': member['name'],
          'authorIcon': member['icon'],
          'content': body['content'],
          'createdAt': DateTime.utc(2026, 12, 1, 3).toIso8601String(),
        });
        return _json({}, 200);
      case ('POST', 'invite-code'):
        final code = _newCode();
        codes[code] = (roomId: r['id'] as String, expiresAt: DateTime.now().add(kInviteCodeLifetime));
        r['inviteCode'] = code;
        return _json({'inviteCode': code});
    }
    return _json({'status': 404, 'code': 'C004', 'message': 'not found'}, 404);
  }

  @override
  void close({bool force = false}) {}
}

ApiRoomRemote _remote(_FakeRoomServer server, RoomUser user) {
  final tokens = InMemoryTokenStore()..save(access: user.uid, refresh: 'r-${user.uid}');
  final dio = Dio(BaseOptions(baseUrl: 'http://fake', contentType: Headers.jsonContentType))
    ..httpClientAdapter = server;
  return ApiRoomRemote(
    HaruchipApi(tokens: tokens, dio: dio),
    authChanges: Stream.value(user),
    pollInterval: const Duration(milliseconds: 30),
  );
}

/// 앱처럼 provider까지 띄운 사용자 한 명.
ProviderContainer _app(_FakeRoomServer server, RoomUser user) {
  final c = ProviderContainer(overrides: [roomRemoteProvider.overrideWithValue(_remote(server, user))]);
  addTearDown(c.dispose);
  c.listen(scheduleRoomsProvider, (_, __) {}); // 구독 유지
  return c;
}

Future<void> _flush() => Future<void>.delayed(const Duration(milliseconds: 120));

void main() {
  test('방 만들기: 서버가 방·방장 멤버·초대코드를 만들고 ScheduleRoom 으로 변환된다', () async {
    final server = _FakeRoomServer();
    final room = await _remote(server, _host).createRoom(
      user: _host,
      name: '동창회',
      host: const RoomMember(uid: 'x', name: '소은', icon: '🐥'),
    );

    expect(room.name, '동창회');
    expect(room.inviteCode, startsWith('HC-'));
    expect(room.members.single.uid, '1');
    expect(room.members.single.isHost, isTrue);
    expect(server.codes[room.inviteCode]!.expiresAt.difference(DateTime.now()).inDays, inInclusiveRange(6, 7));
  });

  test('친구가 코드로 참가하면 두 사람 모두 같은 방을 본다 (주기 새로고침)', () async {
    final server = _FakeRoomServer();
    final hostApp = _app(server, _host);
    final friendApp = _app(server, _friend);
    await _flush();

    final room = await hostApp.read(scheduleRoomsProvider.notifier).createRoomSynced(
          name: '동창회',
          hostMember: const RoomMember(uid: '1', name: '소은', icon: '🐥'),
        );
    final result = await friendApp.read(scheduleRoomsProvider.notifier).joinRoomSynced(
          room.inviteCode.toLowerCase(), // 소문자로 입력해도 된다
          const RoomMember(uid: '2', name: '민수', icon: '🐶'),
        );
    await _flush();

    expect(result, JoinRoomResult.joined);
    final seenByHost = hostApp.read(scheduleRoomsProvider).single;
    final seenByFriend = friendApp.read(scheduleRoomsProvider).single;
    expect(seenByHost.members.map((m) => m.uid), containsAll(['1', '2']));
    expect(seenByFriend.id, room.id);
    expect(seenByFriend.members.first.isHost, isTrue, reason: '방장이 맨 앞');
  });

  test('없는 코드 / 만료된 코드 / 이미 참가한 방', () async {
    final server = _FakeRoomServer();
    final remote = _remote(server, _host);
    final room = await remote.createRoom(user: _host, name: '모임', host: const RoomMember(uid: 'x', name: '소은', icon: '🐥'));
    const me = RoomMember(uid: '2', name: '민수', icon: '🐶');
    final friendRemote = _remote(server, _friend);

    expect(await friendRemote.joinWithCode(user: _friend, rawCode: 'HC-NOPE00', me: me), JoinRoomResult.notFound);

    server.codes['HC-OLD111'] = (roomId: room.id, expiresAt: DateTime.now().subtract(const Duration(days: 1)));
    expect(await friendRemote.joinWithCode(user: _friend, rawCode: 'HC-OLD111', me: me), JoinRoomResult.expired);

    expect(await remote.joinWithCode(user: _host, rawCode: room.inviteCode, me: me), JoinRoomResult.alreadyMember);
  });

  test('한 코드를 여러 명이 쓸 수 있다 (다회용)', () async {
    final server = _FakeRoomServer();
    final room = await _remote(server, _host)
        .createRoom(user: _host, name: '모임', host: const RoomMember(uid: 'x', name: '소은', icon: '🐥'));
    for (final u in ['3', '4', '5']) {
      final user = RoomUser(uid: u, displayName: u);
      final r = await _remote(server, user)
          .joinWithCode(user: user, rawCode: room.inviteCode, me: RoomMember(uid: user.uid, name: u, icon: '🙂'));
      expect(r, JoinRoomResult.joined);
    }
    expect((server.rooms[room.id]!['members'] as List).length, 4);
  });

  test('가능 날짜 저장·방장 확정·댓글이 다른 멤버 화면에 반영된다', () async {
    final server = _FakeRoomServer();
    final hostApp = _app(server, _host);
    final friendApp = _app(server, _friend);
    await _flush();
    final room = await hostApp.read(scheduleRoomsProvider.notifier).createRoomSynced(
          name: '동창회',
          hostMember: const RoomMember(uid: '1', name: '소은', icon: '🐥'),
        );
    await friendApp.read(scheduleRoomsProvider.notifier).joinRoomSynced(
          room.inviteCode,
          const RoomMember(uid: '2', name: '민수', icon: '🐶'),
        );
    await _flush();

    hostApp.read(scheduleRoomsProvider.notifier).setMyAvailability(room.id, '1', {'2026-11-07', '2026-11-08'});
    friendApp.read(scheduleRoomsProvider.notifier).setMyAvailability(room.id, '2', {'2026-11-08'});
    await _flush();

    final dates = hostApp.read(scheduleRoomsProvider).single.dates;
    expect(dates['2026-11-08'], containsAll(['1', '2']));
    expect(dates['2026-11-07'], ['1']);

    hostApp.read(scheduleRoomsProvider.notifier).confirmDate(room.id, '2026-11-08');
    friendApp.read(scheduleRoomsProvider.notifier).addMeetingComment(
          room.id,
          NoticeComment(
            id: 'c1',
            authorUid: '2',
            authorName: '민수',
            authorIcon: '🐶',
            content: '참석!',
            createdAt: DateTime(2026, 10, 7, 12),
          ),
        );
    await _flush();

    final seenByFriend = friendApp.read(scheduleRoomsProvider).single;
    expect(seenByFriend.confirmedDate, '2026-11-08');
    expect(hostApp.read(scheduleRoomsProvider).single.meetingComments.single.content, '참석!');
  });

  test('서버 오류는 ApiException 으로 바뀌어 동기화 오류 메시지로 표시된다', () async {
    final server = _FakeRoomServer();
    final hostApp = _app(server, _host);
    final friendApp = _app(server, _friend);
    await _flush();
    final room = await hostApp.read(scheduleRoomsProvider.notifier).createRoomSynced(
          name: '권한',
          hostMember: const RoomMember(uid: '1', name: '소은', icon: '🐥'),
        );
    await friendApp.read(scheduleRoomsProvider.notifier).joinRoomSynced(
          room.inviteCode,
          const RoomMember(uid: '2', name: '민수', icon: '🐶'),
        );
    await _flush();

    // 방장이 아닌 친구가 날짜 확정 → 서버 403
    friendApp.read(scheduleRoomsProvider.notifier).confirmDate(room.id, '2026-11-08');
    await _flush();
    expect(friendApp.read(roomSyncErrorProvider), contains('방장만'));
    await expectLater(
      _remote(server, _friend).confirmDate(roomId: room.id, date: '2026-11-08'),
      throwsA(isA<ApiException>().having((e) => e.code, 'code', 'R002')),
    );
  });

  test('로그인 전·테스트(원격 없음)에서는 기존 목업 그대로', () {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    expect(c.read(scheduleRoomsProvider), isNotEmpty);
    expect(c.read(currentUserProfileProvider).uid, '하루');
  });
}
