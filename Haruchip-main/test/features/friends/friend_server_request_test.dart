import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haruchip/features/auth/providers/auth_provider.dart';
import 'package:haruchip/features/friends/providers/friend_system_provider.dart';
import 'package:haruchip/models/user/app_user.dart';
import 'package:haruchip/services/api/haruchip_api.dart';
import 'package:haruchip/services/api/token_store.dart';

const _me = AppUser(
    id: '11111111-1111-4111-8111-111111111111', nickname: '나', tag: 'AA11');
const _other = AppUser(
    id: '22222222-2222-4222-8222-222222222222', nickname: '소은', tag: 'BB22');

class _Adapter implements HttpClientAdapter {
  _Adapter({this.status = 200});

  final int status;
  final List<String> requests = [];

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    requests.add('${options.method} ${options.path}');
    final body = options.method == 'GET'
        ? <dynamic>[]
        : {'code': 'F002', 'message': '친구 요청을 보낼 수 없는 사용자입니다.'};
    return ResponseBody.fromString(
      jsonEncode(body),
      options.method == 'GET' ? 200 : status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

ProviderContainer _container(_Adapter adapter) {
  final dio = Dio(BaseOptions(
      baseUrl: 'http://fake.local', contentType: Headers.jsonContentType))
    ..httpClientAdapter = adapter;
  final api = HaruchipApi(
      tokens: InMemoryTokenStore()..save(access: 'a', refresh: 'r'), dio: dio);
  final container = ProviderContainer(overrides: [
    haruchipApiProvider.overrideWithValue(api),
    currentUserProvider.overrideWith((ref) => _me),
  ]);
  addTearDown(container.dispose);
  return container;
}

void main() {
  test('UUID 사용자에게 보낸 친구 요청과 다시 알림이 서버까지 간다', () async {
    final adapter = _Adapter();
    final container = _container(adapter);
    final notifier = container.read(friendSystemProvider.notifier);

    expect((await notifier.sendFriendRequest(_other)).ok, isTrue);
    expect(adapter.requests, contains('POST /api/friends/requests'));

    expect((await notifier.remindFriendRequest(_other.id)).ok, isTrue);
    expect(adapter.requests,
        contains('POST /api/friends/${_other.id}/remind'));
  });

  test('서버가 거절하면 보낸 요청을 남기지 않고 이유를 돌려준다', () async {
    final container = _container(_Adapter(status: 403));
    final notifier = container.read(friendSystemProvider.notifier);

    final res = await notifier.sendFriendRequest(_other);

    expect(res.ok, isFalse);
    expect(res.error, isNotEmpty);
    expect(container.read(friendSystemProvider).hasSentRequest(_other.id),
        isFalse);
  });

  test('서버가 nicknameConfirmed=false 를 줄 때만 닉네임 설정이 필요하다', () {
    final json = {'id': _me.id, 'nickname': '나', 'tag': 'AA11'};
    expect(AppUser.fromJson(json).nicknameConfirmed, isTrue);
    expect(
        AppUser.fromJson({...json, 'nicknameConfirmed': false})
            .nicknameConfirmed,
        isFalse);
  });
}
