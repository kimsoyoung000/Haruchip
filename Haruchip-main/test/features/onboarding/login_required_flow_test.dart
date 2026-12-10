import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haruchip/features/onboarding/screens/app_permission_screen.dart';
import 'package:haruchip/features/onboarding/providers/legal_consent_provider.dart';
import 'package:haruchip/features/onboarding/screens/category_selection_screen.dart';
import 'package:haruchip/features/onboarding/screens/legal_consent_screen.dart';
import 'package:haruchip/features/onboarding/screens/login_screen.dart';
import 'package:haruchip/features/onboarding/screens/splash_screen.dart';
import 'package:haruchip/services/api/haruchip_api.dart';
import 'package:haruchip/services/api/token_store.dart';
import 'package:haruchip/services/auth/auth_service.dart';

class _LoginServer implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(RequestOptions request, Stream<Uint8List>? stream,
      Future<void>? cancel) async {
    return ResponseBody.fromString(
        jsonEncode({
          'accessToken': 'test-access',
          'refreshToken': 'test-refresh',
          'isNewUser': true,
          'user': {
            'id': 'test-user',
            'email': 'test@example.com',
            'nickname': '테스트',
            'provider': 'local',
            'tag': 'TEST',
            'createdAt': '2026-12-01T00:00:00Z'
          },
        }),
        200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType]
        });
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  Future<void> resetSession() async {
    AuthService.instance.configure(
        HaruchipApi(tokens: InMemoryTokenStore(), baseUrl: 'http://test'));
    await AuthService.instance.restoreSession();
  }

  setUp(resetSession);
  tearDown(resetSession);

  Future<void> show(WidgetTester tester, Widget screen) => tester.pumpWidget(
        ProviderScope(child: MaterialApp(home: screen)),
      );

  testWidgets('미인증 앱 시작은 약관이나 카테고리가 아닌 로그인 화면으로 간다', (tester) async {
    await show(tester, const SplashScreen(isLoggedIn: false));
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.byType(LegalConsentScreen), findsNothing);
    expect(find.byType(CategorySelectionScreen), findsNothing);
  });

  testWidgets('권한 화면을 직접 열어도 로그인 전 카테고리로 넘어갈 수 없다', (tester) async {
    await show(tester, const AppPermissionScreen());
    await tester.tap(find.text('동의하고 계속하기'));
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.byType(CategorySelectionScreen), findsNothing);
  });

  testWidgets('가입 약관을 취소하면 로그인 화면에 머물며 성공 콜백을 호출하지 않는다', (tester) async {
    var advanced = false;
    await show(tester, LoginScreen(onNext: () => advanced = true));
    await tester.tap(find.byKey(const Key('login_kakao')));
    await tester.pumpAndSettle();
    expect(find.byType(LegalConsentScreen), findsOneWidget);
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();
    expect(advanced, isFalse);
    expect(AuthService.instance.isLoggedIn, isFalse);
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.byType(CategorySelectionScreen), findsNothing);
  });

  testWidgets('약관에 동의했어도 소셜 인증이 실패하면 다음 단계로 진행하지 않는다', (tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(legalConsentProvider.notifier).toggleServiceTerms();
    container.read(legalConsentProvider.notifier).togglePrivacyPolicy();
    var advanced = false;
    await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: MaterialApp(home: LoginScreen(onNext: () => advanced = true))));
    await tester.tap(find.byKey(const Key('login_kakao')));
    await tester.pumpAndSettle();
    expect(advanced, isFalse);
    expect(AuthService.instance.isLoggedIn, isFalse);
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.byType(CategorySelectionScreen), findsNothing);
  });

  testWidgets('서버 로그인 성공 세션이 있으면 권한 화면 다음에 카테고리 선택이 열린다', (tester) async {
    final dio = Dio(BaseOptions(baseUrl: 'http://test'))
      ..httpClientAdapter = _LoginServer();
    AuthService.instance
        .configure(HaruchipApi(tokens: InMemoryTokenStore(), dio: dio));
    await tester.runAsync(() => AuthService.instance
        .signInWithEmail('test@example.com', 'test-password'));
    await show(tester, const AppPermissionScreen());
    await tester.tap(find.text('동의하고 계속하기'));
    await tester.pumpAndSettle();
    expect(find.byType(CategorySelectionScreen), findsOneWidget);
    expect(find.byType(LoginScreen), findsNothing);
  });
}
