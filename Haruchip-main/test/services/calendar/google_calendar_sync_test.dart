import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:haruchip/features/plan/models/plan_item.dart';
import 'package:haruchip/services/auth/social_auth_errors.dart';
import 'package:haruchip/services/calendar/external_calendar_push_service.dart';
import 'package:haruchip/services/calendar/google_calendar_client.dart';
import 'package:haruchip/services/storage/local_store.dart';

class _FakeAuth implements GoogleCalendarAuth {
  String? token = 'tok-1';
  bool cancel = false;
  final List<String> invalidated = [];
  final List<bool> requests = [];

  @override
  Future<String?> accessToken({required bool interactive}) async {
    requests.add(interactive);
    if (interactive && cancel) throw const AuthCancelledException();
    return token;
  }

  @override
  Future<void> invalidate(String t) async => invalidated.add(t);
}

class _FakeApi extends GoogleCalendarApi {
  final List<String> calls = [];
  final List<Map<String, dynamic>> payloads = [];
  Exception? failNext;
  int _n = 0;

  void _maybeFail() {
    final f = failNext;
    failNext = null;
    if (f != null) throw f;
  }

  @override
  Future<String> insertEvent(String token, String calendarId, Map<String, dynamic> event) async {
    calls.add('insert $calendarId');
    payloads.add(event);
    _maybeFail();
    return 'ev-${++_n}';
  }

  @override
  Future<void> patchEvent(String token, String calendarId, String eventId, Map<String, dynamic> event) async {
    calls.add('patch $calendarId $eventId');
    payloads.add(event);
    _maybeFail();
  }
}

class _RecordingOverrides extends HttpOverrides {
  final List<String> attempts = [];
  @override
  HttpClient createHttpClient(SecurityContext? context) => _BlockedClient(attempts);
}

class _BlockedClient implements HttpClient {
  _BlockedClient(this.attempts);
  final List<String> attempts;
  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async {
    attempts.add('$method ${url.host}${url.path}');
    throw const SocketException('테스트: 외부 전송 차단');
  }

  // Dio 가 요청 전에 거는 설정(타임아웃·프록시 등)은 받아 넘긴다 — 실패시키면 요청을 열기도 전에 끝나 검증이 안 된다
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      (invocation.isSetter || invocation.isGetter) ? null : super.noSuchMethod(invocation);
}

PlanItem _plan({String id = 'plan-1', String title = '수능', DateTime? date, bool allDay = true}) => PlanItem(
      id: id,
      title: title,
      date: date ?? DateTime(2026, 11, 19),
      categoryKey: 'exam',
      isAllDay: allDay,
      calendarSync: const CalendarSyncFlags(google: true, naver: false),
    );

void main() {
  late _FakeAuth auth;
  late _FakeApi api;
  late GoogleEventIdStore ids;
  final service = ExternalCalendarPushService.instance;

  setUp(() {
    auth = _FakeAuth();
    api = _FakeApi();
    ids = GoogleEventIdStore(InMemoryLocalStore());
    service.configureGoogle(auth: auth, api: api, eventIds: ids);
    service.isGoogleConnected = false;
  });

  test('처음 보내면 기본 캘린더에 추가하고 이벤트 ID를 기억, 같은 일정을 다시 보내면 수정(중복 생성 안 함)', () async {
    final first = await service.pushPlanItem(item: _plan(), googleCalendarId: 'work');
    expect(first.single.isSuccess, isTrue);
    expect(first.single.pushedEventId, 'ev-1');
    expect(api.calls, ['insert primary'], reason: '화면의 가짜 "업무" 캘린더 ID 대신 실제 기본 캘린더');
    expect(await ids.read('plan-1'), 'ev-1');
    expect(auth.requests, [false], reason: '일정 저장 때는 권한 화면을 띄우지 않는다');

    final again = await service.pushPlanItem(item: _plan(title: '수능 (수정)'));
    expect(again.single.isSuccess, isTrue);
    expect(api.calls.last, 'patch primary ev-1');
    expect(api.payloads.last['summary'], '수능 (수정)');
    expect(service.isGoogleConnected, isTrue);
  });

  test('구글에서 지워진 일정을 수정하려 하면 새로 만들고 ID를 바꾼다', () async {
    await ids.write('plan-1', 'ev-old');
    api.failNext = const GoogleCalendarEventGone();
    final r = await service.pushPlanItem(item: _plan());
    expect(r.single.isSuccess, isTrue);
    expect(api.calls, ['patch primary ev-old', 'insert primary']);
    expect(await ids.read('plan-1'), 'ev-1');
  });

  test('권한을 허용한 적 없으면 보내지 않고 "연결 필요" 안내 (성공이라고 하지 않음)', () async {
    auth.token = null;
    final r = await service.pushPlanItem(item: _plan());
    expect(r.single.isSuccess, isFalse);
    expect(r.single.requiresReauth, isTrue);
    expect(r.single.message, contains('구글 캘린더 연결'));
    expect(api.calls, isEmpty);
  });

  test('토큰 만료(401)면 토큰을 버리고 다시 연결 안내', () async {
    api.failNext = const GoogleCalendarAuthExpired();
    final r = await service.pushPlanItem(item: _plan());
    expect(r.single.isSuccess, isFalse);
    expect(r.single.requiresReauth, isTrue);
    expect(auth.invalidated, ['tok-1']);
    expect(await ids.read('plan-1'), isNull);
    expect(service.isGoogleConnected, isFalse);
  });

  test('그 밖의 오류는 일정 제목 없이 일반 안내', () async {
    api.failNext = Exception('비밀 제목 수능');
    final r = await service.pushPlanItem(item: _plan());
    expect(r.single.isSuccess, isFalse);
    expect(r.single.message, isNot(contains('비밀')));
  });

  test('구글 형식: 종일 일정 end.date 는 다음 날(구글 규칙), 시간 일정은 기본 1시간, KST', () {
    final allDay = service.buildGooglePayload(title: 't', startDate: DateTime(2026, 12, 31));
    expect(allDay['start'], {'date': '2026-12-31'});
    expect(allDay['end'], {'date': '2027-01-01'}, reason: '같은 날이면 구글이 400으로 거절');

    final multi = service.buildGooglePayload(title: 't', startDate: DateTime(2026, 2, 27), endDate: DateTime(2026, 2, 28));
    expect(multi['end'], {'date': '2026-03-01'});

    final timed = service.buildGooglePayload(title: 't', startDate: DateTime(2026, 12, 24, 23, 30), isAllDay: false);
    expect(timed['start'], {'dateTime': '2026-12-24T23:30:00+09:00', 'timeZone': 'Asia/Seoul'});
    expect(timed['end'], {'dateTime': '2026-12-25T00:30:00+09:00', 'timeZone': 'Asia/Seoul'});
  });

  test('연결 버튼: 권한 동의 화면을 띄워 토큰을 받았을 때만 연결됨, 취소하면 연결 안 됨', () async {
    final ok = await service.connectGoogle();
    expect(ok.isSuccess, isTrue);
    expect(auth.requests, [true]);
    expect(service.isGoogleConnected, isTrue);

    service.disconnectGoogle();
    auth.cancel = true;
    final cancelled = await service.connectGoogle();
    expect(cancelled.isSuccess, isFalse);
    expect(cancelled.message, contains('취소'));
    expect(service.isGoogleConnected, isFalse);
  });

  test('실제 클라이언트: www.googleapis.com/calendar/v3 로 실제 POST 요청이 나간다 (전송은 테스트에서 차단)', () async {
    final overrides = _RecordingOverrides();
    service.configureGoogle(auth: auth, api: GoogleCalendarApi(), eventIds: ids);
    final r = await HttpOverrides.runWithHttpOverrides(() => service.pushPlanItem(item: _plan()), overrides);
    expect(overrides.attempts, contains('POST www.googleapis.com/calendar/v3/calendars/primary/events'));
    expect(r.single.isSuccess, isFalse, reason: '전송이 막혔으므로 성공이라고 하면 안 된다');
  });
}
