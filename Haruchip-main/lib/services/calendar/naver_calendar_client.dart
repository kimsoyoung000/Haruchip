import 'package:dio/dio.dart';
import 'package:flutter_naver_login/flutter_naver_login.dart';

import '../auth/naver_auth_service.dart';

/// 네이버 캘린더 권한 토큰 공급자 (테스트에서 가짜로 교체)
abstract class NaverCalendarAuth {
  /// [interactive] false 면 화면 없이, 네이버에 로그인한 적 없으면 null
  Future<String?> accessToken({required bool interactive});
}

class SdkNaverCalendarAuth implements NaverCalendarAuth {
  const SdkNaverCalendarAuth();

  @override
  Future<String?> accessToken({required bool interactive}) async {
    if (interactive) return NaverAuthService.instance.obtainAccessToken();
    try {
      final current = await FlutterNaverLogin.getCurrentAccessToken();
      return current.accessToken.isEmpty ? null : current.accessToken;
    } catch (_) {
      return null;
    }
  }
}

/// 토큰이 만료·취소돼 다시 연결이 필요함
class NaverCalendarAuthExpired implements Exception {
  const NaverCalendarAuthExpired();
}

/// 네이버 개발자센터 앱에 "캘린더" API 권한이 없음 (403)
class NaverCalendarForbidden implements Exception {
  const NaverCalendarForbidden();
}

/// 네이버 캘린더 일정 추가 API. 네이버는 **추가만** 제공한다 (수정·삭제 API 없음).
/// https://github.com/naver/naver-openapi-guide/blob/master/ko/login/calendar-api/calendar-api.md
///
/// 보안: 주소는 openapi.naver.com 고정, 토큰은 Authorization 헤더로만, 리다이렉트를 따라가지 않는다.
class NaverCalendarApi {
  NaverCalendarApi({Dio? dio})
      : _dio = dio ??
            Dio(BaseOptions(
              baseUrl: 'https://openapi.naver.com',
              connectTimeout: const Duration(seconds: 10),
              receiveTimeout: const Duration(seconds: 15),
              followRedirects: false,
            ));

  final Dio _dio;

  /// 성공하면 네이버가 준 일정 UID(없으면 빈 문자열)를 돌려준다.
  Future<String> createSchedule(String token, String ical) async {
    try {
      final res = await _dio.post<Map<String, dynamic>>(
        '/calendar/createSchedule.json',
        data: 'calendarId=defaultCalendarId&scheduleIcalString=${Uri.encodeQueryComponent(ical)}',
        options: Options(
          contentType: Headers.formUrlEncodedContentType,
          headers: {'Authorization': 'Bearer $token'},
        ),
      );
      final body = res.data;
      if (body?['result'] != 'success') {
        throw DioException(requestOptions: res.requestOptions, message: '네이버 캘린더가 일정을 받지 않았어요');
      }
      final value = body?['returnValue'];
      return value is Map ? '${value['icalUid'] ?? ''}' : '';
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      if (status == 401) throw const NaverCalendarAuthExpired();
      if (status == 403) throw const NaverCalendarForbidden();
      rethrow;
    }
  }
}

/// 하루칩 일정을 네이버가 받는 iCalendar 문자열로 바꾼다.
/// [start]~[end] 는 종일이면 날짜만 쓰고, 종료일은 iCalendar 규칙상 다음 날(포함 안 함)이다.
String buildNaverIcal({
  required String uid,
  required String title,
  required DateTime start,
  DateTime? end,
  required bool isAllDay,
  required String description,
  String? rrule,
  DateTime? now,
}) {
  String two(int v) => v.toString().padLeft(2, '0');
  String day(DateTime d) => '${d.year.toString().padLeft(4, '0')}${two(d.month)}${two(d.day)}';
  String time(DateTime d) => '${day(d)}T${two(d.hour)}${two(d.minute)}${two(d.second)}';
  String text(String v) => v
      .replaceAll('\\', '\\\\')
      .replaceAll(';', '\\;')
      .replaceAll(',', '\\,')
      .replaceAll(RegExp(r'\r?\n'), '\\n');

  final last = end == null || end.isBefore(start) ? start : end;
  final finish = last.isAfter(start) ? last : start.add(const Duration(hours: 1));
  final stamp = (now ?? DateTime.now()).toUtc();

  return [
    'BEGIN:VCALENDAR',
    'VERSION:2.0',
    'PRODID:Naver Calendar',
    'CALSCALE:GREGORIAN',
    'BEGIN:VTIMEZONE',
    'TZID:Asia/Seoul',
    'BEGIN:STANDARD',
    'DTSTART:19700101T000000',
    'TZNAME:GMT+09:00',
    'TZOFFSETFROM:+0900',
    'TZOFFSETTO:+0900',
    'END:STANDARD',
    'END:VTIMEZONE',
    'BEGIN:VEVENT',
    'SEQUENCE:0',
    'CLASS:PUBLIC',
    'TRANSP:OPAQUE',
    'UID:${uid.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '')}@haruchip',
    if (isAllDay) ...[
      'DTSTART;VALUE=DATE:${day(start)}',
      'DTEND;VALUE=DATE:${day(DateTime(last.year, last.month, last.day + 1))}',
    ] else ...[
      'DTSTART;TZID=Asia/Seoul:${time(start)}',
      'DTEND;TZID=Asia/Seoul:${time(finish)}',
    ],
    'SUMMARY:${text(title)}',
    'DESCRIPTION:${text(description)}',
    if (rrule != null) rrule,
    'DTSTAMP:${time(stamp)}Z',
    'END:VEVENT',
    'END:VCALENDAR',
  ].join('\n');
}
