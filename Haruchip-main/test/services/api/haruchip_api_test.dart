import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haruchip/services/api/api_config.dart';
import 'package:haruchip/services/api/haruchip_api.dart';
import 'package:haruchip/services/api/token_store.dart';

/// 경로별로 정해진 응답(또는 연결 오류)을 돌려주는 가짜 서버
class _Server implements HttpClientAdapter {
  final routes = <String, FutureOr<Object> Function(RequestOptions)>{};
  final calls = <String>[];

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? s, Future<void>? c) async {
    calls.add('${o.method} ${o.path} ${o.headers['Authorization'] ?? '-'}');
    final r = await routes[o.path]!(o);
    if (r is DioException) throw r;
    final (status, body) = r as (int, Object?);
    return ResponseBody.fromString(jsonEncode(body), status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

Future<(HaruchipApi, _Server, InMemoryTokenStore)> _api() async {
  final server = _Server();
  final tokens = InMemoryTokenStore();
  await tokens.save(access: 'old-access', refresh: 'refresh-1');
  final api = HaruchipApi(
    tokens: tokens,
    dio: Dio(BaseOptions(baseUrl: 'http://fake', contentType: Headers.jsonContentType))..httpClientAdapter = server,
  );
  return (api, server, tokens);
}

void main() {
  group('서버 주소 (보안 리뷰 L-4)', () {
    test('릴리스 빌드는 HTTPS 주소가 없으면 시작 단계에서 실패한다', () {
      expect(() => pickApiBaseUrl(defined: '', release: true), throwsStateError);
      expect(() => pickApiBaseUrl(defined: 'http://api.haruchip.com', release: true), throwsStateError);
      expect(pickApiBaseUrl(defined: 'https://api.haruchip.com', release: true), 'https://api.haruchip.com');
    });

    test('디버그 빌드는 주소가 없으면 로컬 개발 서버', () {
      expect(pickApiBaseUrl(defined: '', release: false), startsWith('http://'));
      expect(pickApiBaseUrl(defined: 'http://192.168.0.10:8080', release: false), 'http://192.168.0.10:8080');
    });
  });

  group('토큰 자동 갱신', () {
    test('access 만료(A004)면 refresh 후 원래 요청을 새 토큰으로 한 번 재시도한다', () async {
      final (api, server, tokens) = await _api();
      server.routes['/api/users/me'] = (o) => o.headers['Authorization'] == 'Bearer new-access'
          ? (200, {'id': '1'})
          : (401, {'status': 401, 'code': 'A004', 'message': '토큰이 만료되었습니다.'});
      server.routes['/api/v1/auth/refresh'] = (o) => (200, {'accessToken': 'new-access', 'refreshToken': 'refresh-2'});

      final me = await api.get<Map<String, dynamic>>('/api/users/me');

      expect(me, {'id': '1'});
      expect(await tokens.readRefresh(), 'refresh-2');
      expect(server.calls.where((c) => c.startsWith('POST /api/v1/auth/refresh')).length, 1);
    });

    test('refresh 중 네트워크 오류면 토큰을 지우지 않는다 — 강제 로그아웃 방지 (보안 리뷰 L-5)', () async {
      final (api, server, tokens) = await _api();
      var expired = false;
      api.onSessionExpired = () => expired = true;
      server.routes['/api/users/me'] = (o) => (401, {'status': 401, 'code': 'A004', 'message': 'expired'});
      server.routes['/api/v1/auth/refresh'] = (o) =>
          DioException(requestOptions: o, type: DioExceptionType.connectionTimeout);

      await expectLater(api.get<Map<String, dynamic>>('/api/users/me'), throwsA(isA<ApiException>()));
      expect(await tokens.readRefresh(), 'refresh-1');
      expect(expired, isFalse);
    });

    test('서버가 refresh 를 거부(401)하면 토큰을 지우고 세션 만료를 알린다', () async {
      final (api, server, tokens) = await _api();
      var expired = false;
      api.onSessionExpired = () => expired = true;
      server.routes['/api/users/me'] = (o) => (401, {'status': 401, 'code': 'A004', 'message': 'expired'});
      server.routes['/api/v1/auth/refresh'] = (o) => (401, {'status': 401, 'code': 'A005', 'message': '다시 로그인해주세요.'});

      await expectLater(api.get<Map<String, dynamic>>('/api/users/me'), throwsA(isA<ApiException>()));
      expect(await tokens.readRefresh(), isNull);
      expect(expired, isTrue);
    });

    test('서버 에러 응답은 code/message 가 담긴 ApiException 으로 바뀐다', () async {
      final (api, server, _) = await _api();
      server.routes['/api/rooms/x'] = (o) => (404, {'status': 404, 'code': 'R001', 'message': '모임방을 찾을 수 없습니다.'});
      await expectLater(
        api.get<Map<String, dynamic>>('/api/rooms/x'),
        throwsA(isA<ApiException>().having((e) => e.code, 'code', 'R001').having((e) => e.status, 'status', 404)),
      );
    });

    test('삭제된 계정의 access 토큰 거부(A003)는 기기 세션을 지운다', () async {
      final (api, server, tokens) = await _api();
      var expired = false;
      api.onSessionExpired = () => expired = true;
      server.routes['/api/users/me'] = (o) => (401, {'code': 'A003', 'message': '유효하지 않은 토큰입니다.'});
      await expectLater(api.get('/api/users/me'), throwsA(isA<ApiException>()));
      expect(await tokens.readAccess(), isNull);
      expect(await tokens.readRefresh(), isNull);
      expect(expired, isTrue);
    });

    test('로그아웃 중 늦게 도착한 refresh 응답은 세션을 되살리지 않는다', () async {
      final (api, server, tokens) = await _api();
      final started = Completer<void>();
      final response = Completer<Object>();
      server.routes['/api/users/me'] = (o) => (401, {'code': 'A004', 'message': 'expired'});
      server.routes['/api/v1/auth/refresh'] = (o) {
        started.complete();
        return response.future;
      };
      final pending = expectLater(api.get('/api/users/me'), throwsA(isA<ApiException>()));
      await started.future;
      final logout = api.clearSession();
      response.complete((200, {'accessToken': 'late-access', 'refreshToken': 'late-refresh'}));
      await logout;
      await pending;
      expect(await tokens.readAccess(), isNull);
      expect(await tokens.readRefresh(), isNull);
    });
  });
}
