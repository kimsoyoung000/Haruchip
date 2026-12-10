import 'package:dio/dio.dart';

import '../auth/google_auth_service.dart';

/// 구글 캘린더 권한 토큰 공급자 (테스트에서 가짜로 교체)
abstract class GoogleCalendarAuth {
  /// [interactive] false 면 화면 없이, 허용한 적 없으면 null
  Future<String?> accessToken({required bool interactive});

  /// 401 받은 토큰을 버린다
  Future<void> invalidate(String token);
}

class SdkGoogleCalendarAuth implements GoogleCalendarAuth {
  const SdkGoogleCalendarAuth();

  @override
  Future<String?> accessToken({required bool interactive}) =>
      GoogleAuthService.instance.calendarAccessToken(interactive: interactive);

  @override
  Future<void> invalidate(String token) => GoogleAuthService.instance.clearCalendarToken(token);
}

/// 토큰이 만료·취소돼 다시 연결이 필요함
class GoogleCalendarAuthExpired implements Exception {
  const GoogleCalendarAuthExpired();
}

/// 이미 지워진 일정 (수정 대상이 구글에서 삭제됨)
class GoogleCalendarEventGone implements Exception {
  const GoogleCalendarEventGone();
}

/// Google Calendar API v3 — 일정 추가·수정·삭제만 (soyung.md §30).
///
/// 보안: 요청은 `www.googleapis.com` 고정 (SSRF 허용 도메인, CLAUDE.md §9-10), 토큰은 Authorization 헤더로만,
/// 로그 인터셉터 없음. 리다이렉트를 따라가지 않는다.
class GoogleCalendarApi {
  GoogleCalendarApi({Dio? dio})
      : _dio = dio ??
            Dio(BaseOptions(
              baseUrl: 'https://www.googleapis.com/calendar/v3',
              connectTimeout: const Duration(seconds: 10),
              receiveTimeout: const Duration(seconds: 15),
              followRedirects: false,
            ));

  final Dio _dio;

  /// events.insert → 구글 이벤트 ID
  Future<String> insertEvent(String token, String calendarId, Map<String, dynamic> event) async {
    final res = await _call(() => _dio.post<Map<String, dynamic>>(
          '/calendars/${Uri.encodeComponent(calendarId)}/events',
          data: event,
          options: _auth(token),
        ));
    final id = res.data?['id'];
    if (id is! String || id.isEmpty) {
      throw DioException(requestOptions: res.requestOptions, message: '구글 응답에 일정 ID가 없어요');
    }
    return id;
  }

  /// events.patch — 이미 보낸 일정 수정
  Future<void> patchEvent(String token, String calendarId, String eventId, Map<String, dynamic> event) async {
    await _call(() => _dio.patch<Map<String, dynamic>>(
          '/calendars/${Uri.encodeComponent(calendarId)}/events/${Uri.encodeComponent(eventId)}',
          data: event,
          options: _auth(token),
        ));
  }

  /// events.delete — 이미 없으면(404/410) 성공으로 본다
  Future<void> deleteEvent(String token, String calendarId, String eventId) async {
    try {
      await _call(() => _dio.delete<void>(
            '/calendars/${Uri.encodeComponent(calendarId)}/events/${Uri.encodeComponent(eventId)}',
            options: _auth(token),
          ));
    } on GoogleCalendarEventGone {
      // 이미 지워짐
    }
  }

  Options _auth(String token) => Options(headers: {'Authorization': 'Bearer $token'});

  Future<Response<T>> _call<T>(Future<Response<T>> Function() request) async {
    try {
      return await request();
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      if (status == 401) throw const GoogleCalendarAuthExpired();
      if (status == 404 || status == 410) throw const GoogleCalendarEventGone();
      rethrow;
    }
  }
}
