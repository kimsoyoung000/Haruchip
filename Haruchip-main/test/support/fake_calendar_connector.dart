import 'package:haruchip/features/calendar/services/external_calendar_connector.dart';
import 'package:haruchip/services/calendar/external_calendar_push_service.dart';

/// 화면 테스트용 — 구글/네이버 권한 동의 결과를 정해 둔다 (soyung.md §30).
class FakeCalendarConnector implements ExternalCalendarConnector {
  FakeCalendarConnector({this.succeed = true});
  final bool succeed;
  final List<String> connected = [];
  final List<String> disconnected = [];

  @override
  Future<CalendarPushResult> connect(String providerKey) async {
    connected.add(providerKey);
    return CalendarPushResult(
      isSuccess: succeed,
      targetService: providerKey,
      message: succeed ? '연결됐어요' : '권한을 받지 못했어요',
    );
  }

  @override
  void disconnect(String providerKey) => disconnected.add(providerKey);
}
