import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haruchip/features/onboarding/screens/category_selection_screen.dart';
import 'package:haruchip/features/onboarding/screens/login_screen.dart';

void main() {
  Future<void> pumpScreen(WidgetTester tester, {VoidCallback? onNext}) {
    return tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(home: LoginScreen(onNext: onNext)),
      ),
    );
  }

  testWidgets('Android는 카카오/네이버/구글 로그인 버튼만 노출한다', (tester) async {
    await pumpScreen(tester);

    expect(find.text('카카오로 시작하기'), findsOneWidget);
    expect(find.text('네이버로 시작하기'), findsOneWidget);
    expect(find.text('구글로 시작하기'), findsOneWidget);
    expect(find.text('애플로 시작하기'), findsNothing);
    // 순서: 카카오 → 네이버 → 구글
    final kakaoY = tester.getTopLeft(find.byKey(const Key('login_kakao'))).dy;
    final naverY = tester.getTopLeft(find.byKey(const Key('login_naver'))).dy;
    final googleY = tester.getTopLeft(find.byKey(const Key('login_google'))).dy;
    expect(kakaoY < naverY && naverY < googleY, isTrue);
  });

  testWidgets('iOS는 Apple 로그인 버튼도 노출한다', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await pumpScreen(tester);
    expect(find.byKey(const Key('login_apple')), findsOneWidget);
    expect(find.byKey(const Key('login_google')), findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('서버 미연결이면 네이버 버튼을 눌러도 다음 단계로 진행하지 않는다', (tester) async {
    var nextCalled = false;
    await pumpScreen(tester, onNext: () => nextCalled = true);

    await tester.tap(find.text('네이버로 시작하기'));
    await tester.pump();

    expect(nextCalled, isFalse);
  });

  testWidgets('서버 미연결이면 카카오 버튼도 다음 단계로 진행하지 않는다', (tester) async {
    var nextCalled = false;
    await pumpScreen(tester, onNext: () => nextCalled = true);

    await tester.tap(find.text('카카오로 시작하기'));
    await tester.pump();

    expect(nextCalled, isFalse);
  });

  testWidgets('콜백이 없어도 미인증 상태로 카테고리 화면에 진입할 수 없다', (tester) async {
    await pumpScreen(tester);

    await tester.tap(find.text('카카오로 시작하기'));
    await tester.pumpAndSettle();

    expect(find.byType(CategorySelectionScreen), findsNothing);
    expect(find.byType(LoginScreen), findsOneWidget);
  });
}
