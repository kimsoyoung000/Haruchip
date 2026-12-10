import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:haruchip/features/plan/models/plan_item.dart';
import 'package:haruchip/services/calendar/external_calendar_push_service.dart';

/// 외부 캘린더 "실제 전송" 검증 (soyung.md §23-4).
///
/// 앱의 네트워크 요청은 모두 dart:io HttpClient 를 거치므로(Dio 포함), HttpOverrides 로
/// 클라이언트 생성을 가로채 기록한다. 요청은 밖으로 나가지 않게 즉시 실패시킨다.
/// "성공"을 반환했다면 구글/네이버 서버로 가는 요청이 최소 1건은 있어야 정상이다.
class _RecordingHttpOverrides extends HttpOverrides {
  final List<String> attempts = [];

  @override
  HttpClient createHttpClient(SecurityContext? context) {
    attempts.add('createHttpClient');
    return _BlockedHttpClient(attempts);
  }
}

class _BlockedHttpClient implements HttpClient {
  _BlockedHttpClient(this.attempts);
  final List<String> attempts;

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async {
    attempts.add('$method ${url.host}');
    throw const SocketException('테스트: 외부 전송 차단');
  }

  // Dio 가 요청 전에 거는 설정(타임아웃·프록시 등)은 받아 넘긴다 — 실패시키면 요청을 열기도 전에 끝나 검증이 안 된다
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      (invocation.isSetter || invocation.isGetter) ? null : super.noSuchMethod(invocation);
}

/// (2026-12-02 §26) 가짜 성공을 없앴으므로 skip 해제 — 이제 "요청 없이 성공" 회귀를 막는 테스트.
/// 실제 연동을 구현하면 성공 시 googleapis.com / naver.com 요청이 기록되는지 그대로 검증한다.

void main() {
  final item = PlanItem(
    id: 'real-send-1',
    title: '실제 전송 확인',
    date: DateTime(2026, 12, 24),
    categoryKey: 'couple',
    calendarSync: const CalendarSyncFlags(google: true, naver: true),
  );

  test('구글: 성공을 반환하면 googleapis.com 으로 요청이 나가야 한다', () async {
    final overrides = _RecordingHttpOverrides();
    final result = await HttpOverrides.runWithHttpOverrides(
      () => ExternalCalendarPushService.instance.pushToGoogleCalendar(
        calendarId: 'primary',
        title: item.title,
        startDate: item.date,
      ),
      overrides,
    );

    if (result.isSuccess) {
      expect(overrides.attempts.where((a) => a.contains('googleapis.com')), isNotEmpty,
          reason: '요청 없이 성공을 반환함 (가짜 성공). 기록: ${overrides.attempts}');
    }
  });

  test('네이버: 성공을 반환하면 openapi.naver.com 으로 요청이 나가야 한다', () async {
    final overrides = _RecordingHttpOverrides();
    final result = await HttpOverrides.runWithHttpOverrides(
      () => ExternalCalendarPushService.instance.pushToNaverCalendar(
        calendarId: 'default',
        title: item.title,
        startDate: item.date,
      ),
      overrides,
    );

    if (result.isSuccess) {
      expect(overrides.attempts.where((a) => a.contains('naver.com')), isNotEmpty,
          reason: '요청 없이 성공을 반환함 (가짜 성공). 기록: ${overrides.attempts}');
    }
  });
}
