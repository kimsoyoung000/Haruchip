import 'dart:convert';
import 'dart:developer' as developer;

import '../auth/social_auth_errors.dart';
import '../storage/local_store.dart';
import 'google_calendar_client.dart';
import 'naver_calendar_client.dart';
import '../../features/categories/logic/repeat_rule.dart';
import '../../features/plan/models/plan_item.dart';

/// 구글 캘린더 대상 목록 모델
class GoogleCalendarTarget {
  const GoogleCalendarTarget({
    required this.id,
    required this.name,
    this.isDefault = false,
  });

  final String id;
  final String name;
  final bool isDefault;
}

/// 네이버 캘린더 대상 목록 모델
class NaverCalendarTarget {
  const NaverCalendarTarget({
    required this.id,
    required this.name,
    this.isDefault = false,
  });

  final String id;
  final String name;
  final bool isDefault;
}

/// 동기화 주기 옵션
enum SyncInterval {
  realtime('실시간'),
  hourly('1시간마다'),
  onAppLaunch('앱 실행 시'),
  manual('수동');

  const SyncInterval(this.labelKo);
  final String labelKo;
}

/// 단방향 푸시 결과 모델
class CalendarPushResult {
  const CalendarPushResult({
    required this.isSuccess,
    required this.targetService,
    required this.message,
    this.pushedEventId,
    this.requiresReauth = false,
  });

  final bool isSuccess;
  final String targetService; // 'google' | 'naver'
  final String message;
  final String? pushedEventId;
  final bool requiresReauth;
}

/// 하루칩 -> 외부 캘린더 (구글 / 네이버) 단방향 자동 동기화 & 푸시 엔진
class ExternalCalendarPushService {
  ExternalCalendarPushService._();

  static final ExternalCalendarPushService instance =
      ExternalCalendarPushService._();

  /// 화면 표시용 연결 상태. 구글은 [connectGoogle] 로 실제 권한을 받았을 때만 true (soyung.md §30).
  /// (예전엔 기본 true 라 OAuth 없이도 항상 연결된 것처럼 동작했다 — §26)
  bool isGoogleConnected = false;
  bool isNaverConnected = false;

  GoogleCalendarAuth? _googleAuth;
  GoogleCalendarApi? _googleApi;
  GoogleEventIdStore? _googleEventIds;

  /// main.dart 에서 실제 구글 클라이언트를 연결한다. 연결 전(테스트·데스크톱)에는 "준비 중"을 반환.
  void configureGoogle({required GoogleCalendarAuth auth, required GoogleCalendarApi api, required GoogleEventIdStore eventIds}) {
    _googleAuth = auth;
    _googleApi = api;
    _googleEventIds = eventIds;
  }

  /// 설정의 "구글 캘린더 연결" — 권한 동의 화면을 띄워 실제 토큰을 받았을 때만 연결로 표시.
  Future<CalendarPushResult> connectGoogle() async {
    final auth = _googleAuth;
    if (auth == null || _googleApi == null) return _googleNotReady;
    try {
      final token = await auth.accessToken(interactive: true);
      isGoogleConnected = token != null;
      return CalendarPushResult(
        isSuccess: isGoogleConnected,
        targetService: 'google',
        message: isGoogleConnected ? '구글 캘린더가 연결됐어요. 앞으로 등록하는 일정이 기본 캘린더에 추가돼요.' : '구글 캘린더 권한을 받지 못했어요.',
      );
    } on AuthCancelledException {
      return const CalendarPushResult(isSuccess: false, targetService: 'google', message: '구글 캘린더 연결을 취소했어요.');
    } catch (_) {
      return const CalendarPushResult(isSuccess: false, targetService: 'google', message: '구글 캘린더에 연결하지 못했어요. 잠시 후 다시 시도해주세요.');
    }
  }

  NaverCalendarAuth? _naverAuth;
  NaverCalendarApi? _naverApi;
  NaverSentStore? _naverSent;

  /// main.dart 에서 실제 네이버 클라이언트를 연결한다. 연결 전(테스트·데스크톱)에는 "준비 중"을 반환.
  void configureNaver({required NaverCalendarAuth auth, required NaverCalendarApi api, NaverSentStore? sent}) {
    _naverAuth = auth;
    _naverApi = api;
    _naverSent = sent;
  }

  /// 설정의 "네이버 캘린더 연결" — 네이버 로그인 토큰을 실제로 받았을 때만 연결로 표시.
  Future<CalendarPushResult> connectNaver() async {
    final auth = _naverAuth;
    if (auth == null || _naverApi == null) return _naverNotReady;
    try {
      isNaverConnected = await auth.accessToken(interactive: true) != null;
      return CalendarPushResult(
        isSuccess: isNaverConnected,
        targetService: 'naver',
        message: isNaverConnected ? '네이버 캘린더가 연결됐어요. 새로 등록하는 일정이 추가돼요.' : '네이버 로그인을 완료하지 못했어요.',
      );
    } on AuthCancelledException {
      return const CalendarPushResult(isSuccess: false, targetService: 'naver', message: '네이버 캘린더 연결을 취소했어요.');
    } catch (_) {
      return const CalendarPushResult(isSuccess: false, targetService: 'naver', message: '네이버 캘린더에 연결하지 못했어요. 잠시 후 다시 시도해주세요.');
    }
  }

  void disconnectNaver() => isNaverConnected = false;

  /// 하루칩에서 연결 표시만 끈다 (구글 계정의 권한 회수는 구글 계정 설정에서)
  void disconnectGoogle() => isGoogleConnected = false;

  static const _googleNotReady =
      CalendarPushResult(isSuccess: false, targetService: 'google', message: '구글 캘린더 연동은 아직 준비 중이에요. 일정은 하루칩에 저장됐어요.');
  static const _naverNotReady =
      CalendarPushResult(isSuccess: false, targetService: 'naver', message: '네이버 캘린더 연동은 아직 준비 중이에요. 일정은 하루칩에 저장됐어요.');
  String selectedGoogleCalendarId = 'primary';
  String selectedNaverCalendarId = 'default';
  SyncInterval syncInterval = SyncInterval.realtime;

  /// 구글 캘린더 지원 목록
  List<GoogleCalendarTarget> get googleCalendars => const [
        GoogleCalendarTarget(id: 'primary', name: '기본 캘린더', isDefault: true),
        GoogleCalendarTarget(id: 'personal', name: '개인 일정'),
        GoogleCalendarTarget(id: 'work', name: '업무 / 계획'),
      ];

  /// 네이버 캘린더 지원 목록
  List<NaverCalendarTarget> get naverCalendars => const [
        NaverCalendarTarget(id: 'default', name: '내 캘린더', isDefault: true),
        NaverCalendarTarget(id: 'personal', name: '개인'),
        NaverCalendarTarget(id: 'family', name: '가족 / 모임'),
      ];

  /// 한국 표준시(KST, UTC+9) 기준 날짜/시간 포맷 변환
  /// 종일 일정: YYYY-MM-DD
  /// 시간 일정: YYYY-MM-DDTHH:mm:ss+09:00
  String formatKstDate(DateTime date, {bool isAllDay = true}) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');

    if (isAllDay) {
      return '$y-$m-$d';
    }

    final hh = date.hour.toString().padLeft(2, '0');
    final mm = date.minute.toString().padLeft(2, '0');
    final ss = date.second.toString().padLeft(2, '0');
    return '$y-$m-${d}T$hh:$mm:$ss+09:00';
  }

  /// iCalendar 표준 RRULE 반복 규칙 문자열 생성
  String? buildRRule(RepeatConfig config, {DateTime? repeatEndDate}) {
    if (!config.isRepeating) return null;

    final buffer = StringBuffer('RRULE:');
    switch (config.type) {
      case RepeatType.daily:
        buffer.write('FREQ=DAILY');
        break;
      case RepeatType.weekly:
        buffer.write('FREQ=WEEKLY');
        if (config.weekdays.isNotEmpty) {
          const daysMap = {
            DateTime.monday: 'MO',
            DateTime.tuesday: 'TU',
            DateTime.wednesday: 'WE',
            DateTime.thursday: 'TH',
            DateTime.friday: 'FR',
            DateTime.saturday: 'SA',
            DateTime.sunday: 'SU',
          };
          final daysStr = config.weekdays.map((d) => daysMap[d] ?? 'MO').join(',');
          buffer.write(';BYDAY=$daysStr');
        }
        break;
      case RepeatType.monthly:
        buffer.write('FREQ=MONTHLY');
        if (config.daysOfMonth.isNotEmpty) {
          buffer.write(';BYMONTHDAY=${config.daysOfMonth.join(',')}');
        }
        break;
      case RepeatType.yearly:
        buffer.write('FREQ=YEARLY');
        break;
      case RepeatType.none:
        return null;
    }

    if (repeatEndDate != null) {
      final y = repeatEndDate.year.toString().padLeft(4, '0');
      final m = repeatEndDate.month.toString().padLeft(2, '0');
      final d = repeatEndDate.day.toString().padLeft(2, '0');
      buffer.write(';UNTIL=$y$m${d}T235959Z');
    }

    return buffer.toString();
  }

  /// Google Calendar 표준 색상 팔레트 (1 ~ 11)
  static const Map<String, int> _googleCalendarColorPalette = {
    '1': 0xFF7986CB, // Lavender (라벤더/블루)
    '2': 0xFF33B679, // Sage (세이지 그린)
    '3': 0xFF8E24AA, // Grape (포도/보라)
    '4': 0xFFE67C73, // Flamingo (플라밍고/코랄핑크)
    '5': 0xFFF6BF26, // Banana (바나나/옐로우)
    '6': 0xFFF4511E, // Tangerine (탠저린/오렌지)
    '7': 0xFF039BE5, // Peacock (피콕/스카이블루)
    '8': 0xFF616161, // Graphite (흑연/그레이)
    '9': 0xFF3F51B5, // Blueberry (블루베리/인디고)
    '10': 0xFF0B8043, // Basil (바질/다크그린)
    '11': 0xFFD50000, // Tomato (토마토/레드)
  };

  /// 주어진 Hex 색상과 RGB 유클리드 거리가 가장 가까운 구글 캘린더 ColorId (1~11) 반환
  String mapHexToGoogleColorId(String hexColor) {
    try {
      final clean = hexColor.replaceFirst('#', '');
      final int val = int.parse(clean.length == 6 ? 'FF$clean' : clean, radix: 16);
      final r = (val >> 16) & 0xFF;
      final g = (val >> 8) & 0xFF;
      final b = val & 0xFF;

      String closestId = '1';
      double minDistance = double.infinity;

      _googleCalendarColorPalette.forEach((id, rgbVal) {
        final gr = (rgbVal >> 16) & 0xFF;
        final gg = (rgbVal >> 8) & 0xFF;
        final gb = rgbVal & 0xFF;

        final dist = (r - gr) * (r - gr) + (g - gg) * (g - gg) + (b - gb) * (b - gb);
        if (dist < minDistance) {
          minDistance = dist.toDouble();
          closestId = id;
        }
      });
      return closestId;
    } catch (_) {
      return '1';
    }
  }

  /// 하루칩 카테고리 또는 지정 파스텔 색상에 맞는 최적의 구글 캘린더 컬러 ID 매핑 (1~11)
  String mapCategoryToGoogleColorId(String categoryKey, {String? colorHex}) {
    if (colorHex != null && colorHex.isNotEmpty) {
      return mapHexToGoogleColorId(colorHex);
    }
    return switch (categoryKey) {
      'couple' => '4', // Flamingo (연핑크)
      'solo' => '3', // Grape (연보라)
      'fandom' => '5', // Banana (파스텔 옐로우)
      'baby' => '5', // Banana / Soft Yellow
      'group' => '10', // Basil (에메랄드 그린)
      'exam' => '9', // Blueberry (인디고 블루)
      'birthday' => '4', // Flamingo (핑크/로즈)
      'military' => '8', // Graphite (카키 그레이)
      'wedding' => '4', // Flamingo (로맨틱 로즈)
      'travel' => '7', // Peacock (스카이블루)
      'hobby' => '2', // Sage (세이지/민트)
      'pet' => '6', // Tangerine (파스텔 피치/오렌지)
      'plan' => '1', // Lavender (파스텔 블루)
      _ => '1',
    };
  }

  /// 구글 캘린더 단방향 Push (일정 등록 및 사전 알림/반복 연동)
  Future<CalendarPushResult> pushToGoogleCalendar({
    required String calendarId,
    required String title,
    required DateTime startDate,
    DateTime? endDate,
    bool isAllDay = true,
    String? categoryKey,
    String? colorHex,
    String? description,
    EventReminder reminder = EventReminder.none,
    RepeatConfig? repeatConfig,
    /// 하루칩 일정 ID — 주면 같은 일정을 다시 보낼 때 구글에서 새로 만들지 않고 수정한다
    String? planId,
  }) async {
    final auth = _googleAuth;
    final api = _googleApi;
    if (auth == null || api == null) return _googleNotReady;
    try {
      final payload = buildGooglePayload(
        title: title,
        startDate: startDate,
        endDate: endDate,
        isAllDay: isAllDay,
        categoryKey: categoryKey,
        colorHex: colorHex,
        description: description,
        reminder: reminder,
        repeatConfig: repeatConfig,
      );

      final token = await auth.accessToken(interactive: false);
      if (token == null) {
        isGoogleConnected = false;
        return const CalendarPushResult(
          isSuccess: false,
          targetService: 'google',
          requiresReauth: true,
          message: '구글 캘린더가 연결되어 있지 않아요. 설정에서 "구글 캘린더 연결"을 눌러주세요. 일정은 하루칩에 저장됐어요.',
        );
      }

      // 화면의 "개인/업무" 목록은 실제 구글 캘린더 ID가 아니다 → 실제 전송은 기본 캘린더로 (§30)
      const target = 'primary';
      final previous = planId == null ? null : await _googleEventIds?.read(planId);
      String eventId;
      try {
        if (previous != null) {
          await api.patchEvent(token, target, previous, payload);
          eventId = previous;
        } else {
          eventId = await api.insertEvent(token, target, payload);
        }
      } on GoogleCalendarEventGone {
        // 구글에서 사용자가 지운 일정을 수정하려 함 → 새로 만든다
        eventId = await api.insertEvent(token, target, payload);
      } on GoogleCalendarAuthExpired {
        await auth.invalidate(token);
        isGoogleConnected = false;
        return const CalendarPushResult(
          isSuccess: false,
          targetService: 'google',
          requiresReauth: true,
          message: '구글 캘린더 연결이 만료됐어요. 설정에서 다시 연결해주세요. 일정은 하루칩에 저장됐어요.',
        );
      }
      if (planId != null) await _googleEventIds?.write(planId, eventId);
      isGoogleConnected = true;
      return CalendarPushResult(
        isSuccess: true,
        targetService: 'google',
        pushedEventId: eventId,
        message: previous != null ? '구글 캘린더 일정을 수정했어요.' : '구글 캘린더에 일정을 추가했어요.',
      );
    } catch (e) {
      // 일정 제목 등 개인정보가 섞일 수 있어 원문 대신 종류만 로그 (§9-9)
      developer.log('google calendar push failed: ${e.runtimeType}', name: 'Haruchip.CalendarSync');
      return const CalendarPushResult(
        isSuccess: false,
        targetService: 'google',
        message: '구글 캘린더로 보내지 못했어요. 일정은 하루칩에 저장됐어요.',
      );
    }
  }

  /// 구글 Calendar v3 events 형식으로 변환 (KST, 종일/시간, 반복 RRULE, 알림 overrides).
  /// 종일 일정의 end.date 는 구글 규칙상 **다음 날(포함 안 함)** 이어야 한다 — 같은 날이면 400.
  Map<String, dynamic> buildGooglePayload({
    required String title,
    required DateTime startDate,
    DateTime? endDate,
    bool isAllDay = true,
    String? categoryKey,
    String? colorHex,
    String? description,
    EventReminder reminder = EventReminder.none,
    RepeatConfig? repeatConfig,
  }) {
    final colorId = mapCategoryToGoogleColorId(categoryKey ?? 'plan', colorHex: colorHex);
    final last = endDate == null || endDate.isBefore(startDate) ? startDate : endDate;
    final formattedStart = formatKstDate(startDate, isAllDay: isAllDay);
    final formattedEnd = isAllDay
        ? formatKstDate(DateTime(last.year, last.month, last.day + 1), isAllDay: true)
        : formatKstDate(endDate == null || !endDate.isAfter(startDate) ? startDate.add(const Duration(hours: 1)) : endDate,
            isAllDay: false);
    final rrule = repeatConfig != null ? buildRRule(repeatConfig) : null;
    {
      final payload = {
        'summary': title,
        'description': description ?? '하루칩 D-Day 앱에서 자동 동기화된 일정',
        'colorId': colorId,
        'start': isAllDay ? {'date': formattedStart} : {'dateTime': formattedStart, 'timeZone': 'Asia/Seoul'},
        'end': isAllDay ? {'date': formattedEnd} : {'dateTime': formattedEnd, 'timeZone': 'Asia/Seoul'},
        if (rrule != null) 'recurrence': [rrule],
        if (reminder != EventReminder.none)
          'reminders': {
            'useDefault': false,
            'overrides': [
              {'method': 'popup', 'minutes': reminder.minutesBefore},
            ],
          },
      };

      return payload;
    }
  }

  /// 네이버 캘린더 단방향 Push. 네이버는 일정 추가만 제공해서, 이미 보낸 일정은 다시 보내지 않는다.
  Future<CalendarPushResult> pushToNaverCalendar({
    required String calendarId,
    required String title,
    required DateTime startDate,
    DateTime? endDate,
    bool isAllDay = true,
    String? description,
    EventReminder reminder = EventReminder.none,
    RepeatConfig? repeatConfig,
    String? planId,
  }) async {
    final auth = _naverAuth;
    final api = _naverApi;
    if (auth == null || api == null) return _naverNotReady;
    CalendarPushResult fail(String message, {bool reauth = false}) =>
        CalendarPushResult(isSuccess: false, targetService: 'naver', requiresReauth: reauth, message: message);
    try {
      if (planId != null && (_naverSent?.contains(planId) ?? false)) {
        return fail('이미 네이버에 추가한 일정이에요. 네이버는 수정을 지원하지 않아 네이버 캘린더에서 직접 고쳐주세요.');
      }
      final token = await auth.accessToken(interactive: false);
      if (token == null) {
        isNaverConnected = false;
        return fail('네이버 캘린더가 연결되어 있지 않아요. 설정에서 연결해주세요. 일정은 하루칩에 저장됐어요.', reauth: true);
      }
      final uid = await api.createSchedule(
        token,
        buildNaverIcal(
          uid: planId ?? 'plan-${DateTime.now().microsecondsSinceEpoch}',
          title: title,
          start: startDate,
          end: endDate,
          isAllDay: isAllDay,
          description: description ?? '하루칩에서 추가한 일정',
          rrule: repeatConfig != null ? buildRRule(repeatConfig) : null,
        ),
      );
      if (planId != null) await _naverSent?.add(planId);
      isNaverConnected = true;
      return CalendarPushResult(
        isSuccess: true,
        targetService: 'naver',
        pushedEventId: uid,
        message: '네이버 캘린더에 일정을 추가했어요.',
      );
    } on NaverCalendarAuthExpired {
      isNaverConnected = false;
      return fail('네이버 캘린더 연결이 만료됐어요. 설정에서 다시 연결해주세요. 일정은 하루칩에 저장됐어요.', reauth: true);
    } on NaverCalendarForbidden {
      return fail('네이버 캘린더 사용 권한이 없어요. 네이버 개발자센터에서 캘린더 API를 추가해야 해요.');
    } catch (e) {
      developer.log('naver calendar push failed: ${e.runtimeType}', name: 'Haruchip.CalendarSync');
      return fail('네이버 캘린더로 보내지 못했어요. 일정은 하루칩에 저장됐어요.');
    }
  }

  /// 하루칩 PlanItem을 한 번에 구글/네이버로 일괄 Push
  Future<List<CalendarPushResult>> pushPlanItem({
    required PlanItem item,
    String? googleCalendarId,
    String? naverCalendarId,
    String? categoryColorHex,
  }) async {
    final results = <CalendarPushResult>[];

    // 시간 지정 일정(!isAllDay)은 PlanItem.deadlineTime / endDeadlineTime 을
    // DateTime 에 합성해 00:00~01:00 으로 고정 등록되는 버그를 방지한다.
    DateTime effectiveStart = item.date;
    DateTime? effectiveEnd = item.endDate;
    if (!item.isAllDay && item.deadlineTime != null) {
      effectiveStart = DateTime(
        item.date.year,
        item.date.month,
        item.date.day,
        item.deadlineTime!.hour,
        item.deadlineTime!.minute,
      );
      if (item.endDeadlineTime != null) {
        final endBase = item.endDate ?? item.date;
        final candidateEnd = DateTime(
          endBase.year,
          endBase.month,
          endBase.day,
          item.endDeadlineTime!.hour,
          item.endDeadlineTime!.minute,
        );
        effectiveEnd = candidateEnd.isAfter(effectiveStart)
            ? candidateEnd
            : effectiveStart.add(const Duration(hours: 1));
      } else if (item.endDate != null) {
        final candidateEnd = DateTime(
          item.endDate!.year,
          item.endDate!.month,
          item.endDate!.day,
          item.deadlineTime!.hour,
          item.deadlineTime!.minute,
        ).add(const Duration(hours: 1));
        effectiveEnd = candidateEnd.isAfter(effectiveStart)
            ? candidateEnd
            : effectiveStart.add(const Duration(hours: 1));
      } else {
        effectiveEnd = null;
      }
    }

    if (item.calendarSync.google) {
      final gResult = await pushToGoogleCalendar(
        planId: item.id,
        calendarId: googleCalendarId ?? selectedGoogleCalendarId,
        title: item.title,
        startDate: effectiveStart,
        endDate: effectiveEnd,
        isAllDay: item.isAllDay,
        categoryKey: item.categoryKey,
        colorHex: categoryColorHex,
        reminder: item.reminder,
        repeatConfig: item.repeatConfig,
      );
      results.add(gResult);
    }

    if (item.calendarSync.naver) {
      final nResult = await pushToNaverCalendar(
        planId: item.id,
        calendarId: naverCalendarId ?? selectedNaverCalendarId,
        title: item.title,
        startDate: effectiveStart,
        endDate: effectiveEnd,
        isAllDay: item.isAllDay,
        reminder: item.reminder,
        repeatConfig: item.repeatConfig,
      );
      results.add(nResult);
    }

    return results;
  }

  /// 로그아웃/탈퇴 시 외부 캘린더 연결 상태와 기기 매핑을 초기화한다 (계정 간 혼합 방지).
  Future<void> resetForSignOut() async {
    isGoogleConnected = false;
    isNaverConnected = false;
    await _googleEventIds?.clearAll();
    await _naverSent?.clearAll();
  }
}

/// 하루칩 일정 ID → 구글 이벤트 ID (같은 일정을 고치면 구글에서도 수정되게).
/// 이 기기에만 저장 — 구글 권한은 기기마다 따로 받으므로 계정 동기화하지 않는다.
class GoogleEventIdStore {
  GoogleEventIdStore(this._store);

  static const key = 'haruchip.device.googleEventIds.v1';
  final LocalStore _store;

  Map<String, String> _all() {
    final raw = _store.readString(key);
    if (raw == null) return {};
    try {
      final m = jsonDecode(raw);
      if (m is Map) return {for (final e in m.entries) if (e.value is String) '${e.key}': e.value as String};
    } catch (_) {}
    return {};
  }

  Future<String?> read(String planId) async => _all()[planId];

  Future<void> write(String planId, String eventId) async {
    final all = _all()..[planId] = eventId;
    await _store.writeString(key, jsonEncode(all));
  }

  Future<void> remove(String planId) async {
    final all = _all();
    if (all.remove(planId) != null) await _store.writeString(key, jsonEncode(all));
  }

  Future<void> clearAll() async {
    await _store.remove(key);
  }
}

/// 네이버에 이미 추가한 하루칩 일정 ID (중복 추가 방지). 이 기기에만 저장.
class NaverSentStore {
  NaverSentStore(this._store);

  static const key = 'haruchip.device.naverSentPlans.v1';
  final LocalStore _store;

  Set<String> _all() {
    try {
      final list = jsonDecode(_store.readString(key) ?? '[]');
      if (list is List) return list.whereType<String>().toSet();
    } catch (_) {}
    return {};
  }

  bool contains(String planId) => _all().contains(planId);

  Future<void> add(String planId) async => _store.writeString(key, jsonEncode([..._all(), planId]));

  Future<void> clearAll() async {
    await _store.remove(key);
  }
}
