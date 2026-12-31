import 'dart:async';
import 'dart:developer' as developer;
import 'dart:io' show Platform;
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/foundation.dart' show kDebugMode, kIsWeb;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_widget/home_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/services/home_widget_sync_service.dart';
import 'core/services/widget_deep_link_coordinator.dart';
import 'core/theme/app_font_settings_provider.dart';
import 'design_system/colors.dart';
import 'features/calendar/data/room_remote.dart';
import 'features/calendar/providers/calendar_provider.dart';
import 'features/calendar/providers/schedule_room_provider.dart';
import 'features/home/providers/dashboard_filter_provider.dart';
import 'features/home/providers/main_tab_provider.dart';
import 'features/onboarding/providers/legal_consent_provider.dart';
import 'features/onboarding/screens/splash_screen.dart';
import 'features/onboarding/screens/login_screen.dart';
import 'features/widgets/providers/home_widget_provider.dart';
import 'services/notification/local_push_notification_service.dart';
import 'services/notification/push_service.dart';
import 'services/api/haruchip_api.dart';
import 'services/api/token_store.dart';
import 'services/auth/auth_service.dart';
import 'services/auth/kakao_auth_service.dart';
import 'services/calendar/external_calendar_push_service.dart';
import 'services/calendar/google_calendar_client.dart';
import 'services/calendar/naver_calendar_client.dart';
import 'services/storage/item_sync_remote.dart';
import 'services/storage/local_store.dart';
import 'services/storage/user_data_remote.dart';
import 'services/storage/user_scoped_local_store.dart';
import 'services/storage/user_session.dart';
import 'services/session_restore_gate.dart';

final _appNavigatorKey = GlobalKey<NavigatorState>();

/// 전역 스크롤바 비노출 및 마우스/터치 드래그 제스처 인에이블러
class HaruAppScrollBehavior extends MaterialScrollBehavior {
  const HaruAppScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.trackpad,
        PointerDeviceKind.stylus,
      };

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) {
    return const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics());
  }

  @override
  Widget buildScrollbar(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    return child;
  }
}

/// 하루칩 백엔드(Spring Boot + MariaDB)에 연결해 앱을 시작한다. (2026-12-01 Firebase 완전 제거)
///
/// 1. 보안 저장소의 토큰으로 API 클라이언트를 만들고 [AuthService] 에 연결
/// 2. 카카오 SDK 초기화 (키가 주입된 경우에만)
/// 3. 저장된 토큰이 있으면 로그인 상태 복원 (`GET /api/users/me`, 최대 5초 — 서버가 꺼져 있어도 앱은 뜬다)
/// 4. 카테고리/일정/휴지통은 계정별 로컬 캐시 + 서버(`/api/users/me/app-data`) 동기화,
///    모임방은 서버(`/api/rooms`) 주기 동기화
///
/// 서버 주소: `--dart-define=HARUCHIP_API_BASE_URL=...` (없으면 로컬 개발 서버, api_config.dart 참고)
void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // 미처리 Flutter/비동기 예외로 인한 에뮬레이터·실기기 즉시 종료 방어 및 원인 로깅
  FlutterError.onError = (FlutterErrorDetails details) {
    developer.log(
      'FlutterError: ${details.exceptionAsString()}',
      name: 'Haruchip.Error',
      error: details.exception,
      stackTrace: details.stack,
    );
    if (kDebugMode) {
      FlutterError.presentError(details);
    }
  };
  PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
    developer.log(
      'Unhandled platform error: $error',
      name: 'Haruchip.Error',
      error: error,
      stackTrace: stack,
    );
    return true;
  };
  // 카테고리/일정/휴지통 로컬 저장소 — Notifier.build()가 동기로 읽을 수
  // 있도록 runApp 전에 미리 로드하되, 지연/오류 시 메모리 저장소로 폴백해 부팅을 막지 않는다.
  SharedPreferences? prefs;
  try {
    prefs = await SharedPreferences.getInstance().timeout(const Duration(seconds: 2));
  } catch (e) {
    developer.log('SharedPreferences init failed, using in-memory fallback: $e', name: 'Haruchip.Boot');
  }
  final LocalStore baseStore =
      prefs != null ? SharedPrefsLocalStore(prefs) : InMemoryLocalStore();

  final api = HaruchipApi(tokens: SecureTokenStore());
  ProviderContainer? appContainer;

  Future<void> clearAccountLocalFootprint(String? uid) async {
    WidgetDeepLinkCoordinator.instance.resetOnSignOut();
    LocalPushNotificationService.instance.clearAll();
    try {
      await ExternalCalendarPushService.instance.resetForSignOut();
    } catch (_) {}
    try {
      await appContainer?.read(homeWidgetSettingsProvider.notifier).resetAll();
    } catch (_) {}
    try {
      await HomeWidgetSyncService.shared.clearAllNativeData();
    } catch (_) {}
    try {
      appContainer?.read(pendingRoomInvitationsProvider.notifier).state =
          const [];
      appContainer?.read(calendarViewModeProvider.notifier).state =
          CalendarViewMode.month;
      appContainer?.read(calendarCategoryFilterProvider.notifier).state = null;
      appContainer?.read(calendarSelectedCategoriesProvider.notifier).state =
          const <String>{};
      appContainer?.read(dashboardCategoryFilterProvider.notifier).state =
          const <String>{};
      appContainer?.read(mainTabIndexProvider.notifier).select(0);
    } catch (_) {}
    try {
      await appContainer?.read(legalConsentProvider.notifier).resetOnSignOut();
    } catch (_) {}
    if (prefs != null) {
      await prefs.remove(LegalConsentNotifier.storageKey);
      if (uid != null && uid.isNotEmpty) {
        final keys =
            prefs.getKeys().where((key) => key.startsWith('u.$uid.')).toList();
        for (final key in keys) {
          await prefs.remove(key);
        }
      }
    }
  }

  AuthService.instance.configure(
    api,
    onSessionExpired: () {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (AuthService.instance.isLoggedIn) return;
        _appNavigatorKey.currentState?.pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const LoginScreen()),
          (_) => false,
        );
      });
      WidgetsBinding.instance.ensureVisualUpdate();
    },
    onSignedOut: clearAccountLocalFootprint,
    onAccountDeleted: clearAccountLocalFootprint,
  );
  // 구글 캘린더 실제 전송 (soyung.md §30) — Android·iOS 에서만. 구글 이벤트 ID 매핑은 이 기기에만 저장.
  if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
    ExternalCalendarPushService.instance.configureGoogle(
      auth: const SdkGoogleCalendarAuth(),
      api: GoogleCalendarApi(),
      eventIds: GoogleEventIdStore(baseStore),
    );
    ExternalCalendarPushService.instance.configureNaver(
      auth: const SdkNaverCalendarAuth(),
      api: NaverCalendarApi(),
      sent: NaverSentStore(baseStore),
    );
  }
  final container = ProviderContainer(
    overrides: [
      baseLocalStoreProvider.overrideWithValue(baseStore),
      // 카테고리·일정·휴지통은 항목별 API(`/api/users/me/{categories,schedules,trash}`),
      // 나머지 설정은 `/api/users/me/app-data` 덩어리 저장 (soyung.md §25)
      userDataRemoteProvider.overrideWithValue(ItemSyncUserDataRemote(
        legacy: ApiUserDataRemote(api),
        transport: ApiItemSyncTransport(api),
      )),
      // 카테고리/일정/휴지통은 로그인한 계정별로 분리 저장하고 서버에
      // 동기화한다. 계정이 바뀌면 이 Provider가 새로
      // 만들어져 저장된 데이터로 다시 그려진다.
      localStoreProvider.overrideWith(
        (ref) => UserScopedLocalStore(
          base: ref.watch(baseLocalStoreProvider),
          uid: ref.watch(userSessionProvider.select((s) => s.uid)),
          remote: ref.watch(userDataRemoteProvider),
        ),
      ),
      // 모임방 서버 동기화 (로그인 시, 주기적 새로고침)
      roomRemoteProvider.overrideWithValue(
        ApiRoomRemote(api, authChanges: backendRoomUserChanges()),
      ),
    ],
  );
  appContainer = container;
  // 로그인/로그아웃·앱 시작 시 복원된 세션 모두 같은 경로로 서버 데이터를 불러온다.
  container.read(userSessionProvider.notifier).start(
        AuthService.instance.authStateChanges
            .map((u) => u == null ? null : AuthIdentity.fromAppUser(u)),
      );

  // 네트워크·SDK 초기화가 첫 프레임(runApp)을 블로킹하지 않도록 즉시 앱을 띄우고,
  // 스플래시 애니메이션(1.9초)과 병렬로 세션 복원 및 카카오 SDK 초기화를 진행한다.
  runApp(UncontrolledProviderScope(container: container, child: const HaruChipApp()));
  unawaited(PushService.instance.initialize());
  sessionRestore = AuthService.instance.restoreSession().catchError((Object e) {
    developer.log('session restore failed: $e', name: 'Haruchip.Boot');
  });
  unawaited(_initKakaoSafely());
  WidgetsBinding.instance.addPostFrameCallback((_) {
    _startHomeWidgetSync(container);
    _startWidgetStudioDeepLinkListener();
  });
}

const MethodChannel _kWidgetNavChannel =
    MethodChannel('com.haruchip.app/widget_nav');

/// 위젯 설정 화면(`앱에서 더 꾸미기`) 또는 `haruchip://widget-studio` 딥링크 수신 시
/// [WidgetDeepLinkCoordinator]를 통해 모바일 위젯 시뮬레이터 화면으로 안전하게 이동한다.
///
/// 스플래시 전환과 경합해 프로필/메인 화면으로 튕기는 문제를 막기 위해
/// 임의 지연(2.1초) 없이 스플래시 완료 시점과 동기화하고, 중복 인텐트를 1회로 병합한다.
void _startWidgetStudioDeepLinkListener() {
  WidgetDeepLinkCoordinator.instance.attachNavigator(_appNavigatorKey);
  if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) return;

  bool isWidgetStudioUri(Uri? uri) =>
      uri != null && uri.scheme == 'haruchip' && uri.host == 'widget-studio';

  bool isWidgetStudioPayload(Object? args) {
    if (args == 'widget_studio') return true;
    if (args is Map && args['route'] == 'widget_studio') return true;
    return false;
  }

  try {
    HomeWidget.widgetClicked.listen((uri) {
      if (isWidgetStudioUri(uri)) {
        WidgetDeepLinkCoordinator.instance.requestOpenWidgetStudio(
          WidgetStudioLaunchRequest.fromUri(uri!),
        );
      }
    });
    unawaited(
      HomeWidget.initiallyLaunchedFromHomeWidget().then((uri) {
        if (isWidgetStudioUri(uri)) {
          WidgetDeepLinkCoordinator.instance.requestOpenWidgetStudio(
            WidgetStudioLaunchRequest.fromUri(uri!),
          );
        }
      }).catchError((_) {}),
    );
  } catch (_) {}

  if (Platform.isAndroid) {
    _kWidgetNavChannel.setMethodCallHandler((call) async {
      if (call.method == 'openRoute' && isWidgetStudioPayload(call.arguments)) {
        WidgetDeepLinkCoordinator.instance.requestOpenWidgetStudio(
          WidgetStudioLaunchRequest.fromChannelArgs(call.arguments),
        );
      }
    });
    unawaited(
      _kWidgetNavChannel
          .invokeMethod<dynamic>('consumePendingRoute')
          .then((payload) {
        if (isWidgetStudioPayload(payload)) {
          WidgetDeepLinkCoordinator.instance.requestOpenWidgetStudio(
            WidgetStudioLaunchRequest.fromChannelArgs(payload),
          );
        }
      }).catchError((_) {}),
    );
  }
}

Future<void> _initKakaoSafely() async {
  try {
    await KakaoAuthService.instance.init().timeout(const Duration(seconds: 2));
  } catch (e) {
    // 카카오 키 오류·타임아웃이어도 앱은 정상 부팅 — 카카오 버튼에서 안내
    developer.log('Kakao SDK init skipped: $e', name: 'Haruchip.Boot');
  }
}

/// 일정·카테고리·사진·위젯 설정이 바뀔 때마다 Android/iOS 네이티브 홈·잠금화면 위젯을
/// 안전하게 동기화한다. 부팅 직후 첫 프레임과 경합하지 않도록 초기 동기화를 짧게 지연하고,
/// 연속 변경(슬라이더·입력 등)은 디바운스·병합해 최신 페이로드 1건만 순서대로 반영한다.
void _startHomeWidgetSync(ProviderContainer container) {
  if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) return;
  final service = HomeWidgetSyncService.shared;
  Timer? debounceTimer;
  HomeWidgetSyncPayload? pending;
  String? lastScheduledFingerprint;
  var running = false;

  Future<void> flush() async {
    if (running) return;
    running = true;
    try {
      while (pending != null) {
        final next = pending!;
        pending = null;
        try {
          await service.syncAll(next);
        } catch (e) {
          developer.log(
            'home widget sync failed: $e',
            name: 'Haruchip.HomeWidget',
          );
        }
      }
    } finally {
      running = false;
    }
  }

  void schedule(HomeWidgetSyncPayload payload, Duration delay) {
    final fp = payload.fingerprint;
    if (fp == lastScheduledFingerprint) return;
    lastScheduledFingerprint = fp;
    pending = payload;
    debounceTimer?.cancel();
    debounceTimer = Timer(delay, () {
      unawaited(flush());
    });
  }

  container.listen<HomeWidgetSyncPayload>(
    homeWidgetSyncPayloadProvider,
    (previous, next) {
      final delay = previous == null
          ? const Duration(milliseconds: 2500)
          : const Duration(milliseconds: 750);
      schedule(next, delay);
    },
    fireImmediately: true,
  );
}

class HaruChipApp extends ConsumerWidget {
  const HaruChipApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fontSettings = ref.watch(appFontSettingsProvider);
    final baseTheme = ThemeData(
      useMaterial3: true,
      fontFamily: fontSettings.fontFamily.fontFamily,
      fontFamilyFallback: fontSettings.fontFamily.fontFamilyFallback.isNotEmpty
          ? fontSettings.fontFamily.fontFamilyFallback
          : null,
      scaffoldBackgroundColor: AppColors.cleanCanvasBg,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.chipGoldOutline,
        primary: AppColors.chipYellowText,
        surface: AppColors.cleanWhiteBg,
      ),
    );
    final resolvedTheme = fontSettings.fontFamily.applyToTheme(baseTheme);

    return MaterialApp(
      title: '하루칩',
      navigatorKey: _appNavigatorKey,
      debugShowCheckedModeBanner: false,
      scrollBehavior: const HaruAppScrollBehavior(),
      // 폰 글씨 크기 설정 + 앱 내 글자 크기 설정을 합산하되 0.82~1.30배로 제한해 레이아웃 깨짐 방지.
      // (반응형 점검 테스트도 1.3배 기준: test/responsive/)
      builder: (context, child) {
        final mq = MediaQuery.of(context);
        final combinedScale =
            (mq.textScaler.scale(1.0) * fontSettings.fontSize.scale)
                .clamp(0.82, 1.3);
        return MediaQuery(
          data: mq.copyWith(textScaler: TextScaler.linear(combinedScale)),
          child: DefaultTextStyle.merge(
            style: fontSettings.fontFamily.applyToTextStyle(const TextStyle()),
            child: child!,
          ),
        );
      },
      theme: resolvedTheme,
      home: const AuthGate(),
    );
  }
}

/// 앱 시작 지점에서 하루칩 로그인 세션을 확인해 스플래시 완료 후 어디로
/// 전환할지 결정한다.
///
/// 모든 유저는 앱 진입 시 브랜드 경험(로고 및 "하루의 소중한 조각들을 담아봐요")
/// 스플래시를 경험하며, 스플래시 종료 시:
/// - 기존 로그인 세션이 유지된 유저 → 즉시 [MainShellScreen]으로 진입
/// - 최초 진입 또는 미인증 유저 → 로그인 화면으로 연결, 인증 성공 전 다음 단계 차단
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    // SplashScreen이 1.9초 애니메이션 뒤 진행 중인 세션 복원 결과를 확인해 라우팅한다.
    return const SplashScreen();
  }
}
