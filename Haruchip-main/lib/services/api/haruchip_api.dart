import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import 'api_config.dart';
import 'token_store.dart';

/// 서버가 돌려준 에러 (`{"status":401,"code":"A002","message":"..."}`).
/// [code] 로 분기하고, [message] 는 사용자에게 그대로 보여줘도 되는 한국어 문구다.
class ApiException implements Exception {
  ApiException(this.status, this.code, this.message);

  final int status;
  final String code;
  final String message;

  bool get isNetwork => status == 0;

  @override
  String toString() => message;
}

/// 하루칩 백엔드 HTTP 클라이언트 (Firebase SDK 대체).
///
/// - 모든 요청에 `Authorization: Bearer <access>` 를 붙인다.
/// - 서버가 401 + A004(access 만료)를 주면 refresh 로 새 토큰을 받아 원래 요청을 한 번 재시도한다.
///   동시에 여러 요청이 만료돼도 refresh 는 한 번만 한다(single-flight).
/// - refresh 까지 실패하면 토큰을 지우고 [onSessionExpired] 를 호출 → 로그인 화면으로.
class HaruchipApi {
  HaruchipApi({
    required this.tokens,
    String? baseUrl,
    Dio? dio,
  }) : dio = dio ??
            Dio(BaseOptions(
              baseUrl: baseUrl ?? resolveApiBaseUrl(),
              connectTimeout: const Duration(seconds: 5),
              sendTimeout: const Duration(seconds: 8),
              receiveTimeout: const Duration(seconds: 10),
              contentType: Headers.jsonContentType,
              responseType: ResponseType.json,
            )) {
    this.dio.interceptors.add(InterceptorsWrapper(
          onRequest: (options, handler) async {
            final epoch = options.extra.putIfAbsent('sessionEpoch', () => _sessionEpoch);
            if (options.extra['skipAuth'] != true) {
              String? access;
              try {
                access = await tokens.readAccess();
              } catch (_) {
                access = null;
              }
              if (epoch != _sessionEpoch) {
                return handler.reject(DioException(requestOptions: options, type: DioExceptionType.cancel));
              }
              if (access != null) options.headers['Authorization'] = 'Bearer $access';
            }
            handler.next(options);
          },
          onError: (error, handler) async {
            final res = error.response;
            final request = error.requestOptions;
            final code = _codeOf(res?.data);
            if (request.extra['skipAuth'] == true || request.extra['sessionEpoch'] != _sessionEpoch) {
              return handler.next(error);
            }
            if (request.headers['Authorization'] != null &&
                ((res?.statusCode == 401 && code == 'A003') || (res?.statusCode == 403 && code == 'A009'))) {
              final epoch = _sessionEpoch;
              await clearSession();
              if (_sessionEpoch == epoch + 1) onSessionExpired?.call();
              return handler.next(error);
            }
            final isExpired = res?.statusCode == 401 && code == 'A004';
            if (!isExpired || error.requestOptions.extra['retried'] == true) {
              return handler.next(error);
            }
            final ok = await _refreshOnce();
            if (!ok || request.extra['sessionEpoch'] != _sessionEpoch) return handler.next(error);
            try {
              final retry = await this.dio.fetch<dynamic>(
                    error.requestOptions..extra['retried'] = true,
                  );
              handler.resolve(retry);
            } on DioException catch (e) {
              handler.next(e);
            }
          },
        ));
  }

  final Dio dio;
  final TokenStore tokens;

  /// refresh 실패(재로그인 필요) 시 호출 — AuthService 가 등록한다.
  VoidCallback? onSessionExpired;

  Completer<bool>? _refreshing;
  int _sessionEpoch = 0;

  /// 로그인/로그아웃/탈퇴 때 이전 세션의 진행 중인 refresh가 새 세션을 덮어쓰지 못하게 한다.
  Future<void> replaceSession({required String access, required String refresh}) async {
    final epoch = ++_sessionEpoch;
    await _refreshing?.future;
    if (epoch == _sessionEpoch) await tokens.save(access: access, refresh: refresh);
  }

  Future<void> clearSession() async {
    final epoch = ++_sessionEpoch;
    await _refreshing?.future;
    if (epoch == _sessionEpoch) await tokens.clear();
  }

  static String? _codeOf(dynamic data) {
    if (data is List<int>) {
      try { data = jsonDecode(utf8.decode(data)); } catch (_) { return null; }
    }
    return data is Map ? data['code'] as String? : null;
  }

  Future<bool> _refreshOnce() {
    final running = _refreshing;
    if (running != null) return running.future;
    final c = Completer<bool>();
    _refreshing = c;
    final epoch = _sessionEpoch;
    () async {
      try {
        final refresh = await tokens.readRefresh();
        if (refresh == null) {
          c.complete(false);
          return;
        }
        final res = await dio.post<Map<String, dynamic>>(
          '/api/v1/auth/refresh',
          data: {'refreshToken': refresh},
          options: Options(extra: {'skipAuth': true, 'retried': true}),
        );
        final body = res.data!;
        if (epoch != _sessionEpoch) {
          c.complete(false);
          return;
        }
        await tokens.save(access: body['accessToken'] as String, refresh: body['refreshToken'] as String);
        c.complete(true);
      } on DioException catch (e) {
        // 서버가 refresh 를 거부(401/403)했을 때만 로그아웃 — 지하철 등 네트워크 오류로
        // 유효한 refresh 토큰까지 지워 강제 로그아웃되던 문제 수정 (보안 리뷰 L-5)
        final status = e.response?.statusCode;
        if (epoch == _sessionEpoch && (status == 401 || status == 403)) {
          await tokens.clear();
          onSessionExpired?.call();
        }
        c.complete(false);
      } catch (_) {
        c.complete(false);
      } finally {
        _refreshing = null;
      }
    }();
    return c.future;
  }

  // ── 편의 메서드: 실패 시 ApiException 으로 변환 ──

  Future<T?> get<T>(
    String path, {
    Map<String, dynamic>? query,
    Duration? timeout,
    CancelToken? cancelToken,
  }) =>
      _wrap(() => dio.get<T>(
            path,
            queryParameters: query,
            cancelToken: cancelToken,
            options: timeout != null
                ? Options(sendTimeout: timeout, receiveTimeout: timeout)
                : null,
          ));

  Future<T?> post<T>(String path, {Object? data, bool auth = true}) =>
      _wrap(() => dio.post<T>(path, data: data, options: Options(extra: {'skipAuth': !auth})));

  Future<T?> put<T>(String path, {Object? data}) => _wrap(() => dio.put<T>(path, data: data));

  Future<T?> patch<T>(String path, {Object? data}) => _wrap(() => dio.patch<T>(path, data: data));

  Future<T?> delete<T>(String path, {Object? data}) =>
      _wrap(() => dio.delete<T>(path, data: data));

  Future<T?> _wrap<T>(Future<Response<T>> Function() call) async {
    try {
      final res = await call();
      return res.data;
    } on DioException catch (e) {
      if (e.requestOptions.path.contains('/auth/login/')) {
        debugPrint(
          '[KAKAO_LOGIN_DEBUG] HaruchipApi DioException '
          'path=${e.requestOptions.path} '
          'type=${e.type} '
          'status=${e.response?.statusCode} '
          'body=${_sanitizeDebugBody(e.response?.data)}',
        );
      }
      throw toApiException(e);
    }
  }

  static String _sanitizeDebugBody(dynamic data) {
    if (data == null) return 'null';
    if (data is Map) {
      final safe = <String, dynamic>{};
      for (final entry in data.entries) {
        final k = entry.key.toString();
        final lower = k.toLowerCase();
        if (lower.contains('token') ||
            lower.contains('secret') ||
            lower.contains('password') ||
            lower.contains('key')) {
          safe[k] = '<redacted>';
        } else {
          safe[k] = entry.value;
        }
      }
      final encoded = safe.toString();
      return encoded.length > 400 ? '${encoded.substring(0, 400)}...' : encoded;
    }
    final text = data.toString();
    return text.length > 400 ? '${text.substring(0, 400)}...' : text;
  }

  static ApiException toApiException(DioException e) {
    final res = e.response;
    if (res == null) {
      return ApiException(0, 'NETWORK', '서버에 연결할 수 없어요. 네트워크를 확인해주세요.');
    }
    final data = res.data;
    if (data is Map && data['code'] is String) {
      return ApiException(res.statusCode ?? 0, data['code'] as String,
          (data['message'] as String?) ?? '요청을 처리하지 못했어요.');
    }
    return ApiException(res.statusCode ?? 0, 'HTTP_${res.statusCode}', '요청을 처리하지 못했어요.');
  }
}
