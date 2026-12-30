import 'dart:io';

import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haruchip/core/permissions/native_permission_service.dart';
import 'package:haruchip/features/calendar/services/calendar_oauth_sync_service.dart';
import 'package:haruchip/features/calendar/services/external_calendar_connector.dart';
import 'package:haruchip/features/onboarding/providers/calendar_integration_provider.dart';
import 'package:haruchip/services/calendar/external_calendar_push_service.dart';
import 'package:haruchip/features/onboarding/models/app_permissions.dart';
import 'package:haruchip/features/onboarding/models/legal_consent.dart';
import 'package:haruchip/features/onboarding/providers/legal_consent_provider.dart';
import 'package:haruchip/features/onboarding/screens/app_permission_screen.dart';
import 'package:haruchip/features/onboarding/screens/calendar_integration_screen.dart';
import 'package:haruchip/features/onboarding/screens/legal_consent_screen.dart';
import 'package:haruchip/services/api/haruchip_api.dart';
import 'package:haruchip/services/api/token_store.dart';

class _FakePermissionAdapter implements NativePermissionAdapter {
  _FakePermissionAdapter(this.outcomes);

  final Map<String, NativePermissionOutcome> outcomes;
  final List<String> requestedKeys = [];
  bool openedSettings = false;

  @override
  Future<NativePermissionOutcome> request(String permissionKey) async {
    requestedKeys.add(permissionKey);
    return outcomes[permissionKey] ?? NativePermissionOutcome.granted;
  }

  @override
  Future<NativePermissionOutcome> check(String permissionKey) async {
    return outcomes[permissionKey] ?? NativePermissionOutcome.denied;
  }

  @override
  Future<bool> openSettings() async {
    openedSettings = true;
    return true;
  }
}

/// 서버(`PUT /api/users/me/consent`)로 나간 요청을 기록하는 가짜 HTTP 어댑터
class _RecordingAdapter implements HttpClientAdapter {
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    requests.add(o);
    return ResponseBody.fromString(jsonEncode({'id': '1', 'requiredTermsAgreed': true}), 200, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  group('Legal Compliance, Native OS Permissions & OAuth 2.0 Calendar Tests', () {
    testWidgets(
      '1. 법적 약관 동의 화면: 필수 2종 미동의 시 버튼 비활성화, 전문 모달, 마케팅 동의 토스트 & 서버 동의 기록',
      (tester) async {
        final adapter = _RecordingAdapter();
        final tokens = InMemoryTokenStore();
        await tokens.save(access: 'access-legal-1', refresh: 'refresh-legal-1');
        final api = HaruchipApi(
          tokens: tokens,
          dio: Dio(BaseOptions(baseUrl: 'http://fake', contentType: Headers.jsonContentType))
            ..httpClientAdapter = adapter,
        );
        final container = ProviderContainer();
        addTearDown(container.dispose);

        var proceeded = false;

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              home: LegalConsentScreen(
                onNext: () => proceeded = true,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 초기 상태: [동의하고 시작하기] 비활성화
        final submitBtnFinder =
            find.byKey(const Key('legal_consent_submit_btn'));
        expect(
          tester.widget<ElevatedButton>(submitBtnFinder).onPressed,
          isNull,
        );

        // [필수 2] 개인정보 수집 및 이용 동의 전문 보기 모달 확인
        await tester.tap(find.byKey(const Key('legal_consent_privacy_view')));
        await tester.pumpAndSettle();
        expect(find.textContaining('1. 수집 항목'), findsOneWidget);
        expect(find.textContaining('3. 보유 및 이용 기간'), findsOneWidget);
        await tester.tap(find.text('확인'));
        await tester.pumpAndSettle();

        // 필수 1만 체크해도 여전히 비활성화
        await tester.tap(find.byKey(const Key('legal_consent_terms')));
        await tester.pumpAndSettle();
        expect(
          tester.widget<ElevatedButton>(submitBtnFinder).onPressed,
          isNull,
        );

        // 필수 2까지 체크하면 활성화
        await tester.tap(find.byKey(const Key('legal_consent_privacy')));
        await tester.pumpAndSettle();
        expect(
          tester.widget<ElevatedButton>(submitBtnFinder).onPressed,
          isNotNull,
        );

        // [선택 1] 마케팅 동의 체크 -> 아직 가입 전이라 '완료' 안내를 띄우지 않는다
        // (안내가 [동의하고 시작하기] 버튼을 가리던 문제도 함께 막음)
        await tester.tap(find.byKey(const Key('legal_consent_marketing')));
        await tester.pumpAndSettle();
        final expectedToast =
            LegalConsentState.formatMarketingConsentToast(DateTime.now());
        expect(find.text(expectedToast), findsNothing);
        expect(container.read(legalConsentProvider).marketingAgreed, isTrue);

        // 서버 동의 기록 검증 — 동의 시각은 서버가 남기고, 클라이언트는 동의 항목만 보낸다
        final marketingAt = await tester.runAsync(() => container
            .read(legalConsentProvider.notifier)
            .commitConsentToDatabase(apiOverride: api));
        expect(marketingAt, isNotNull);
        final sent = adapter.requests.single;
        expect(sent.method, 'PUT');
        expect(sent.path, '/api/users/me/consent');
        expect(sent.headers['Authorization'], 'Bearer access-legal-1');
        expect(sent.data, {
          'serviceTermsAgreed': true,
          'privacyPolicyAgreed': true,
          'marketingAgreed': true,
        });

        // 스낵바가 사라진 뒤 제출 버튼 탭 -> 다음 단계 진행
        await tester.pump(const Duration(seconds: 3));
        await tester.pumpAndSettle();
        await tester.tap(submitBtnFinder);
        await tester.pumpAndSettle();
        expect(proceeded, isTrue);
      },
    );

    testWidgets(
      '2. 네이티브 OS 권한 엔진: iOS 제한된 사진 접근 대응 & 영구 거부 시 설정 앱 이동(openAppSettings) 유도',
      (tester) async {
        // 마케팅 동의 항목이 OS 권한 화면에서 완전히 분리되었는지 확인
        expect(
          kAppPermissionItems.any((e) => e.key == 'marketing'),
          isFalse,
        );

        final fakeAdapter = _FakePermissionAdapter({
          'photos': NativePermissionOutcome.limited,
          'camera': NativePermissionOutcome.permanentlyDenied,
        });

        final container = ProviderContainer(
          overrides: [
            nativePermissionAdapterProvider.overrideWithValue(fakeAdapter),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(home: AppPermissionScreen()),
          ),
        );
        await tester.pumpAndSettle();

        // 1) 사진 권한 탭 -> iOS 14+ 제한된 접근(limited) 허용 & '제한된 접근' 뱃지 노출
        await tester.tap(find.byKey(const Key('app_permission_row_photos')));
        await tester.pumpAndSettle();
        expect(fakeAdapter.requestedKeys, contains('photos'));
        expect(find.text('제한된 접근'), findsOneWidget);

        // 2) 카메라 권한 탭 -> 영구 거부 -> 설정 이동 다이얼로그 & openAppSettings() 호출
        await tester.tap(find.byKey(const Key('app_permission_row_camera')));
        await tester.pumpAndSettle();
        expect(find.textContaining('설정 > 하루칩에서 카메라 권한을 허용해 주세요'), findsOneWidget);

        await tester.tap(find.byKey(const Key('permission_open_settings_btn')));
        await tester.pumpAndSettle();
        expect(fakeAdapter.openedSettings, isTrue);
      },
    );

    testWidgets(
      '3. 캘린더 연동 아키텍처 분리: 기기 로컬 캘린더 권한 vs 구글/네이버 OAuth 2.0 로그인 브라우저 실행',
      (tester) async {
        final fakeAdapter = _FakePermissionAdapter({
          'calendar': NativePermissionOutcome.granted,
        });
        final launchedUris = <Uri>[];
        final connector = _GoogleOkNaverRealConnector();

        final container = ProviderContainer(
          overrides: [
            nativePermissionAdapterProvider.overrideWithValue(fakeAdapter),
            externalCalendarConnectorProvider.overrideWithValue(connector),
            calendarOAuthSyncServiceProvider.overrideWithValue(
              CalendarOAuthSyncService(
                permissionAdapter: fakeAdapter,
                browserLauncher: (uri) async {
                  launchedUris.add(uri);
                  return true;
                },
              ),
            ),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(home: CalendarIntegrationScreen()),
          ),
        );
        await tester.pumpAndSettle();

        // 1) 기기 로컬 캘린더 토글 -> OS 캘린더 권한 요청
        await tester.tap(find.byKey(const Key('calendar_device_local_toggle')));
        await tester.pumpAndSettle();
        expect(fakeAdapter.requestedKeys, contains('calendar'));

        // (2026-12-09 §30) 예전엔 임시 클라이언트 ID로 브라우저를 열고 "열리기만 하면" 연동됨으로 표시했다.
        // 이제 구글은 구글 SDK 권한 동의(커넥터)를 거쳐 성공해야 켜지고, 네이버는 "준비 중" — 가짜 브라우저를 열지 않는다.

        // 2) 구글 캘린더 카드 탭 -> 실제 권한 동의 요청 → 성공 시에만 연결
        await tester.ensureVisible(
          find.byKey(const Key('calendar_oauth_card_google')),
        );
        await tester.tap(find.byKey(const Key('calendar_oauth_card_google')));
        await tester.pumpAndSettle();
        expect(connector.connected, contains('google'));
        expect(container.read(calendarIntegrationProvider).contains('google'), isTrue);

        // 3) 네이버 캘린더 카드 탭 -> "준비 중" 안내, 연결로 표시하지 않음
        await tester.ensureVisible(
          find.byKey(const Key('calendar_oauth_card_naver')),
        );
        await tester.tap(find.byKey(const Key('calendar_oauth_card_naver')));
        await tester.pumpAndSettle();
        expect(container.read(calendarIntegrationProvider).contains('naver'), isFalse);
        expect(find.textContaining('네이버 캘린더 연동은 아직 준비 중'), findsOneWidget);
        expect(launchedUris, isEmpty, reason: '임시 클라이언트 ID로 브라우저를 여는 가짜 흐름은 없어졌다');
      },
    );

    test(
      '4. AndroidManifest.xml 및 iOS Info.plist 필수 OS 권한 선언 검증',
      () {
        final infoPlist = File('ios/Runner/Info.plist').readAsStringSync();
        expect(infoPlist, contains('NSPhotoLibraryUsageDescription'));
        expect(infoPlist, contains('NSCameraUsageDescription'));
        expect(infoPlist, contains('NSCalendarsUsageDescription'));

        final manifest = File('android/app/src/main/AndroidManifest.xml')
            .readAsStringSync();
        // 사진은 시스템 사진 선택기를 써서 전체 사진 접근 권한을 넣지 않는다 (Play 사진 권한 정책)
        expect(manifest, isNot(contains('android.permission.READ_MEDIA_IMAGES')));
        expect(manifest, contains('android.permission.POST_NOTIFICATIONS'));
        expect(manifest, contains('android.permission.READ_CALENDAR'));
        expect(manifest, contains('android.permission.WRITE_CALENDAR'));
        expect(manifest, contains('android.permission.CAMERA'));
      },
    );
  });
}

/// 구글은 권한 동의 성공으로 가정, 네이버는 실제 앱 동작("준비 중") 그대로 (§30)
class _GoogleOkNaverRealConnector implements ExternalCalendarConnector {
  final List<String> connected = [];

  @override
  Future<CalendarPushResult> connect(String providerKey) async {
    connected.add(providerKey);
    if (providerKey == 'google') {
      return const CalendarPushResult(isSuccess: true, targetService: 'google', message: '구글 캘린더가 연결됐어요.');
    }
    return const ServiceExternalCalendarConnector().connect(providerKey);
  }

  @override
  void disconnect(String providerKey) {}
}
