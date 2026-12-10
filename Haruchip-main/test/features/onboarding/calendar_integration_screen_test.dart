import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haruchip/features/calendar/services/external_calendar_connector.dart';
import 'package:haruchip/features/onboarding/providers/calendar_integration_provider.dart';
import 'package:haruchip/features/onboarding/screens/calendar_integration_screen.dart';

import '../../support/fake_calendar_connector.dart';

/// (2부 갱신) 이 화면은 더 이상 온보딩 스텝이 아니라 캘린더 탭의
/// "연동 설정" 버튼으로 열리는 설정 화면이다 — `onNext` 콜백이 사라지고
/// 뒤로가기 가능한 화면(하단 CTA는 그냥 닫는 "확인")이 됐다.
void main() {
  // (2026-12-09 §30) 구글 연결은 실제 권한 동의가 성공해야 켜진다 — 테스트는 동의 결과를 가짜로 정한다
  Future<void> pumpScreen(WidgetTester tester, {ProviderContainer? container}) {
    final c = container ??
        ProviderContainer(overrides: [
          externalCalendarConnectorProvider.overrideWithValue(FakeCalendarConnector()),
        ]);
    if (container == null) addTearDown(c.dispose);
    return tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: const MaterialApp(home: CalendarIntegrationScreen()),
      ),
    );
  }

  testWidgets('구글 권한 동의가 실패하면(취소 등) 연결로 표시하지 않는다', (tester) async {
    final connector = FakeCalendarConnector(succeed: false);
    final container = ProviderContainer(overrides: [externalCalendarConnectorProvider.overrideWithValue(connector)]);
    addTearDown(container.dispose);
    await pumpScreen(tester, container: container);

    await tester.tap(find.text('구글 캘린더'));
    await tester.pump();

    expect(connector.connected, ['google']);
    expect(container.read(calendarIntegrationProvider).contains('google'), isFalse);
    expect(find.text('권한을 받지 못했어요'), findsOneWidget);
  });

  testWidgets('구글/네이버 카드를 하나도 선택하지 않아도 확인 버튼으로 닫을 수 있다', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const CalendarIntegrationScreen(),
                    ),
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('확인'), findsOneWidget);
    await tester.tap(find.text('확인'));
    await tester.pumpAndSettle();

    expect(find.byType(CalendarIntegrationScreen), findsNothing);
  });

  testWidgets('카드를 탭하면 선택 상태(체크 아이콘)로 바뀐다', (tester) async {
    await pumpScreen(tester);

    // "하루칩 캘린더는 항상 켜져 있어요" 안내에도 같은 아이콘이 쓰이므로
    // findsNothing이 아니라 탭 전후 개수 차이(+1)로 확인한다.
    final before = find.byIcon(Icons.check_circle_rounded).evaluate().length;

    await tester.tap(find.text('구글 캘린더'));
    await tester.pump();

    expect(find.byIcon(Icons.check_circle_rounded).evaluate().length, before + 1);
  });

  testWidgets('하루칩 자체 캘린더는 항상 켜져 있다는 안내가 노출된다', (tester) async {
    await pumpScreen(tester);

    expect(find.text('하루칩 캘린더는 항상 켜져 있어요'), findsOneWidget);
  });
}
