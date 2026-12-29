import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haruchip/services/calendar/external_calendar_push_service.dart';
import 'package:haruchip/services/calendar/naver_calendar_client.dart';

class _Auth implements NaverCalendarAuth {
  _Auth(this.token);
  final String? token;
  @override
  Future<String?> accessToken({required bool interactive}) async => token;
}

/// 실제 네트워크 없이 요청을 기록하고 정해진 응답을 돌려준다.
Dio _dio(List<RequestOptions> sent, {int status = 200}) {
  final dio = Dio(BaseOptions(baseUrl: 'https://openapi.naver.com'));
  dio.interceptors.add(InterceptorsWrapper(onRequest: (o, h) {
    sent.add(o);
    final res = Response<Map<String, dynamic>>(
        requestOptions: o, statusCode: status, data: {'result': 'success', 'returnValue': {'icalUid': 'uid-1'}});
    if (status == 200) return h.resolve(res);
    h.reject(DioException(requestOptions: o, response: res));
  }));
  return dio;
}

void main() {
  final service = ExternalCalendarPushService.instance;

  Future<CalendarPushResult> push() =>
      service.pushToNaverCalendar(calendarId: 'default', title: '기념일, 저녁', startDate: DateTime(2026, 12, 31));

  test('성공: openapi.naver.com 에 토큰과 iCalendar 를 보낸다', () async {
    final sent = <RequestOptions>[];
    service.configureNaver(auth: _Auth('tkn'), api: NaverCalendarApi(dio: _dio(sent)));
    final result = await push();
    expect(result.isSuccess, isTrue);
    expect(sent.single.uri.toString(), 'https://openapi.naver.com/calendar/createSchedule.json');
    expect(sent.single.headers['Authorization'], 'Bearer tkn');
    final ical = Uri.splitQueryString(sent.single.data as String)['scheduleIcalString']!;
    expect(ical, contains('DTSTART;VALUE=DATE:20261231'));
    expect(ical, contains('DTEND;VALUE=DATE:20270101'));
    expect(ical, contains(r'SUMMARY:기념일\, 저녁'));
  });

  test('로그인 안 됨·만료·권한 없음은 성공으로 처리하지 않는다', () async {
    final sent = <RequestOptions>[];
    service.configureNaver(auth: _Auth(null), api: NaverCalendarApi(dio: _dio(sent)));
    expect((await push()).requiresReauth, isTrue);
    expect(sent, isEmpty);
    for (final status in [401, 403, 500]) {
      service.configureNaver(auth: _Auth('tkn'), api: NaverCalendarApi(dio: _dio([], status: status)));
      expect((await push()).isSuccess, isFalse);
    }
  });
}
