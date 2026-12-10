import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haruchip/services/api/haruchip_api.dart';
import 'package:haruchip/services/api/token_store.dart';
import 'package:haruchip/services/api/protected_image.dart';

class _Images implements HttpClientAdapter {
  final calls = <RequestOptions>[];
  @override
  Future<ResponseBody> fetch(
      RequestOptions o, Stream<Uint8List>? stream, Future<void>? cancel) async {
    calls.add(o);
    if (o.path == '/api/v1/auth/refresh') {
      return ResponseBody.fromString(
          jsonEncode({'accessToken': 'new', 'refreshToken': 'next'}), 200,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType]
          });
    }
    if (o.headers['Authorization'] != 'Bearer new') {
      return ResponseBody.fromString('{"code":"A004"}', 401, headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType]
      });
    }
    return ResponseBody.fromBytes([1, 2, 3], 200,
        headers: {
          Headers.contentTypeHeader: ['image/png']
        });
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  const base = 'https://api.haruchip.test';
  const path = '/api/files/12345678-1234-4234-8234-123456789abc.png';
  test('다른 호스트·포트·사용자정보·blob에는 로그인 정보를 보내지 않는다', () async {
    for (final url in [
      'https://evil.test$path',
      'https://api.haruchip.test:444$path',
      'https://evil@api.haruchip.test$path',
      'blob:123',
      '/api/files/x'
    ]) {
      expect(isProtectedFileUrl(url, base), isFalse);
      await expectLater(fetchProtectedFile(url, null), throwsStateError);
    }
    expect(isProtectedFileUrl('$base$path', base), isTrue);
    expect(isProtectedFileUrl('$base$path', ''), isFalse);
  });
  test('이미지도 인증 헤더로 요청하고 만료 토큰을 갱신한 뒤 재시도한다', () async {
    final adapter = _Images();
    final store = InMemoryTokenStore();
    await store.save(access: 'old', refresh: 'previous');
    final api = HaruchipApi(
        tokens: store,
        dio: Dio(BaseOptions(baseUrl: base))..httpClientAdapter = adapter);
    expect(await fetchProtectedFile('$base$path', api), [1, 2, 3]);
    expect(adapter.calls.length, 3);
    expect(adapter.calls.last.headers['Authorization'], 'Bearer new');
    expect(adapter.calls.last.followRedirects, isFalse);
    expect(await store.readRefresh(), 'next');
    final count = adapter.calls.length;
    await expectLater(
        fetchProtectedFile('https://evil.test$path', api), throwsStateError);
    expect(adapter.calls.length, count);
  });
}
