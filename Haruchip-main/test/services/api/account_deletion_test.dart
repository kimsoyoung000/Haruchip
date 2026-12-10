import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haruchip/services/api/haruchip_api.dart';
import 'package:haruchip/services/api/token_store.dart';
import 'package:haruchip/services/auth/auth_service.dart';

class _DeletionServer implements HttpClientAdapter {
  _DeletionServer({required this.failDeletion});
  final bool failDeletion;
  final calls = <String>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? stream,
      Future<void>? cancel) async {
    calls.add('${options.method} ${options.path}');
    final status = options.method == 'DELETE' ? (failDeletion ? 500 : 204) : 200;
    final body = options.method == 'DELETE'
        ? (failDeletion ? {'code': 'C999', 'message': '삭제 실패'} : null)
        : {
            'accessToken': 'test-access',
            'refreshToken': 'test-refresh',
            'user': {
              'id': 'test-user',
              'email': 'test@example.invalid',
              'nickname': '테스트',
              'provider': 'local',
              'tag': 'TEST',
            },
          };
    return ResponseBody.fromString(body == null ? '' : jsonEncode(body), status,
        headers: {Headers.contentTypeHeader: [Headers.jsonContentType]});
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final fail in [false, true]) {
    test('계정 삭제 실패=$fail: 서버 성공 후에만 JWT와 해당 계정 캐시 제거', () async {
      final server = _DeletionServer(failDeletion: fail);
      final tokens = InMemoryTokenStore();
      final api = HaruchipApi(
        tokens: tokens,
        dio: Dio(BaseOptions(baseUrl: 'http://test'))..httpClientAdapter = server,
      );
      final cleaned = <String>[];
      final auth = AuthService.instance;
      auth.configure(api, onAccountDeleted: (uid) async { cleaned.add(uid); });
      await auth.signInWithEmail('test@example.invalid', 'test');
      if (fail) {
        await expectLater(auth.deleteAccount(), throwsA(isA<ApiException>()));
        expect(await tokens.readAccess(), 'test-access');
        expect(auth.isLoggedIn, isTrue);
        expect(cleaned, isEmpty);
      } else {
        await auth.deleteAccount();
        expect(await tokens.readAccess(), isNull);
        expect(await tokens.readRefresh(), isNull);
        expect(auth.isLoggedIn, isFalse);
        expect(cleaned, ['test-user']);
      }
      expect(server.calls, contains('DELETE /api/v1/users/me'));
      auth.configure(HaruchipApi(tokens: InMemoryTokenStore(), baseUrl: 'http://test'));
      await auth.restoreSession();
    });
  }
}
