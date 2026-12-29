import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../services/calendar/external_calendar_push_service.dart';
import '../../onboarding/providers/calendar_integration_provider.dart';

/// 구글/네이버 캘린더 "연결" 토글의 실제 동작 (soyung.md §30).
/// 예전엔 브라우저가 열리기만 하면(또는 토글만 눌러도) "연동됨"으로 표시했다 — 실제 권한을 받았을 때만 켠다.
abstract class ExternalCalendarConnector {
  Future<CalendarPushResult> connect(String providerKey);
  void disconnect(String providerKey);
}

class ServiceExternalCalendarConnector implements ExternalCalendarConnector {
  const ServiceExternalCalendarConnector();

  @override
  Future<CalendarPushResult> connect(String providerKey) async {
    if (providerKey == 'google') return ExternalCalendarPushService.instance.connectGoogle();
    return ExternalCalendarPushService.instance.connectNaver();
  }

  @override
  void disconnect(String providerKey) {
    if (providerKey == 'google') {
      ExternalCalendarPushService.instance.disconnectGoogle();
    } else {
      ExternalCalendarPushService.instance.disconnectNaver();
    }
  }
}

final externalCalendarConnectorProvider =
    Provider<ExternalCalendarConnector>((ref) => const ServiceExternalCalendarConnector());

/// 설정·연동 화면 공통 토글: 켜기 = 실제 권한 요청 성공 시에만, 끄기 = 즉시.
Future<void> toggleExternalCalendar(BuildContext context, WidgetRef ref, String providerKey) async {
  final notifier = ref.read(calendarIntegrationProvider.notifier);
  final connector = ref.read(externalCalendarConnectorProvider);
  if (ref.read(calendarIntegrationProvider).contains(providerKey)) {
    connector.disconnect(providerKey);
    notifier.toggle(providerKey);
    return;
  }
  final result = await connector.connect(providerKey);
  if (result.isSuccess && !ref.read(calendarIntegrationProvider).contains(providerKey)) {
    notifier.toggle(providerKey);
  }
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(result.message), behavior: SnackBarBehavior.floating));
}
