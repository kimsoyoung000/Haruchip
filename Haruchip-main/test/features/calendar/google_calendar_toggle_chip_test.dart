import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haruchip/features/calendar/screens/calendar_screen.dart';
import 'package:haruchip/features/calendar/services/external_calendar_connector.dart';
import 'package:haruchip/features/calendar/widgets/month_grid.dart';
import 'package:haruchip/features/onboarding/providers/calendar_integration_provider.dart';

import '../../support/fake_calendar_connector.dart';

/// 캘린더 달력 왼쪽 아래 "구글" 토글 (soyung.md §31)
void main() {
  Future<ProviderContainer> pump(WidgetTester tester, FakeCalendarConnector connector, {Size size = const Size(390, 844)}) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final container = ProviderContainer(overrides: [externalCalendarConnectorProvider.overrideWithValue(connector)]);
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: CalendarScreen()),
    ));
    await tester.pumpAndSettle();
    return container;
  }

  final chip = find.byKey(const Key('calendar_google_toggle_chip'));

  testWidgets('달력 바로 아래 왼쪽에 있고, 권한 동의 성공 시 켜지고 다시 누르면 바로 꺼진다', (tester) async {
    final connector = FakeCalendarConnector();
    final container = await pump(tester, connector);

    expect(chip, findsOneWidget);
    final grid = tester.getRect(find.byType(MonthGrid));
    final chipRect = tester.getRect(chip);
    expect(chipRect.top, greaterThanOrEqualTo(grid.bottom), reason: '달력 아래');
    expect(chipRect.left, lessThan(grid.left + grid.width / 3), reason: '왼쪽');
    expect(find.text('구글'), findsOneWidget);

    await tester.tap(chip);
    await tester.pumpAndSettle();
    expect(connector.connected, ['google']);
    expect(container.read(calendarIntegrationProvider).contains('google'), isTrue);

    await tester.tap(chip);
    await tester.pumpAndSettle();
    expect(connector.disconnected, ['google']);
    expect(container.read(calendarIntegrationProvider).contains('google'), isFalse);
  });

  testWidgets('권한 동의가 실패하면 꺼진 채 안내만', (tester) async {
    final connector = FakeCalendarConnector(succeed: false);
    final container = await pump(tester, connector);

    await tester.tap(chip);
    await tester.pumpAndSettle();
    expect(container.read(calendarIntegrationProvider).contains('google'), isFalse);
    expect(find.text('권한을 받지 못했어요'), findsOneWidget);
  });

  testWidgets('좁은 화면(320)·큰 글씨에서도 넘침 없음', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pump(tester, FakeCalendarConnector(), size: const Size(320, 640));
    expect(tester.takeException(), isNull);
    expect(chip, findsOneWidget);
  });
}
